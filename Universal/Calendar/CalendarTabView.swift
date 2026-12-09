import SwiftUI

/// The Calendar tab: asks for calendar access and lists the next few events from all calendars.
struct CalendarTabView: View {
    @State private var model: UpcomingEventsModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    init(provider: any CalendarProvider) {
        _model = State(initialValue: UpcomingEventsModel(provider: provider))
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Calendar")
                .navigationDestination(for: CalendarEvent.self) { event in
                    CalendarEventDetailView(event: event)
                }
        }
        .task { model.refresh() }
        .onChange(of: scenePhase) { _, phase in
            // The user may have changed the permission in Settings meanwhile.
            if phase == .active { model.refresh() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.authorization {
        case .notDetermined:
            ContentUnavailableView {
                Label("See Your Next Events", systemImage: "calendar")
            } description: {
                Text("Allow access to your calendars to see your next \(UpcomingEventsModel.eventLimit) events here. Nothing leaves your device.")
                if let message = model.errorMessage {
                    Text(message).foregroundStyle(.red)
                }
            } actions: {
                Button("Allow Access") {
                    Task { await model.requestAccess() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isRequestingAccess)
                .accessibilityIdentifier("calendar.allowAccess")
            }
        case .denied:
            ContentUnavailableView {
                Label("No Calendar Access", systemImage: "calendar.badge.exclamationmark")
            } description: {
                Text("To see your next events, allow full access to your calendars in Settings.")
            } actions: {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("calendar.openSettings")
            }
        case .restricted:
            ContentUnavailableView {
                Label("Calendar Access Restricted", systemImage: "lock")
            } description: {
                Text("A restriction on this iPhone, such as Screen Time, blocks access to calendars.")
            }
        case .fullAccess:
            eventList
        }
    }

    @ViewBuilder
    private var eventList: some View {
        if model.hasLoaded && model.events.isEmpty {
            ContentUnavailableView {
                Label("No Upcoming Events", systemImage: "calendar")
            } description: {
                Text("There are no events in your calendars for the next year.")
            }
            .refreshable { model.refresh() }
        } else {
            List {
                Section {
                    ForEach(Array(model.events.enumerated()), id: \.element.id) { index, event in
                        NavigationLink(value: event) {
                            CalendarEventRow(event: event)
                        }
                        .accessibilityIdentifier("calendar.event.\(index)")
                    }
                } header: {
                    Text("Next \(UpcomingEventsModel.eventLimit) Events")
                } footer: {
                    Text("From all your calendars.")
                }
            }
            .refreshable { model.refresh() }
        }
    }
}

extension CalendarEvent: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

#Preview("Events") {
    CalendarTabView(provider: SampleCalendarProvider())
}

#Preview("Not asked yet") {
    CalendarTabView(provider: SampleCalendarProvider(authorization: .notDetermined))
}

#Preview("Denied") {
    CalendarTabView(provider: SampleCalendarProvider(authorization: .denied))
}

#Preview("No events") {
    CalendarTabView(provider: SampleCalendarProvider(events: []))
}
