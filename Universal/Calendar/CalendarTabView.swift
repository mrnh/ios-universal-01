import SwiftUI

/// The Calendar tab: asks for calendar access and shows a week of events from all calendars as a timetable.
struct CalendarTabView: View {
    @State private var model: WeekModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var isShowingCalendarList = false

    private let formatter = CalendarEventFormatter()

    init(provider: any CalendarProvider, defaults: UserDefaults = .standard) {
        _model = State(initialValue: WeekModel(provider: provider, defaults: defaults))
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(model.authorization == .fullAccess
                                 ? formatter.weekTitle(weekStart: model.weekStart)
                                 : String(localized: "Calendar"))
                .navigationSubtitle(model.authorization == .fullAccess ? formatter.weekNumberLabel(weekStart: model.weekStart) : "")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if model.authorization == .fullAccess { weekToolbar }
                }
                .navigationDestination(for: CalendarEvent.self) { event in
                    CalendarEventDetailView(event: event)
                }
                .sheet(isPresented: $isShowingCalendarList) {
                    CalendarFilterView(model: model)
                        .presentationDetents([.medium, .large])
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
                Label("See Your Week", systemImage: "calendar")
            } description: {
                Text("Allow access to your calendars to see your week here. Nothing leaves your device.")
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
                Text("To see your week, allow full access to your calendars in Settings.")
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
            VStack(spacing: 6) {
                WeekGridView(layout: model.layout,
                             selectedEventID: model.selectedEventID,
                             onSelect: { event in withAnimation(.snappy(duration: 0.2)) { model.toggleSelection(of: event) } },
                             onDeselect: { withAnimation(.snappy(duration: 0.2)) { model.clearSelection() } },
                             onNextWeek: { withAnimation(.snappy) { model.showNextWeek() } },
                             onPreviousWeek: { withAnimation(.snappy) { model.showPreviousWeek() } })
                    .padding(.trailing, 4)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("week.grid")
                EventPreviewBar(event: model.selectedEvent)
            }
        }
    }

    @ToolbarContentBuilder
    private var weekToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            Button {
                withAnimation(.snappy) { model.showPreviousWeek() }
            } label: {
                Label("Previous Week", systemImage: "chevron.left")
            }
            .accessibilityIdentifier("week.previous")
            Button {
                isShowingCalendarList = true
            } label: {
                Label("Calendars", systemImage: model.isFiltering
                      ? "line.3.horizontal.decrease.circle.fill"
                      : "line.3.horizontal.decrease.circle")
            }
            .accessibilityIdentifier("week.calendars")
            .accessibilityValue(model.isFiltering ? String(localized: "Some calendars hidden") : "")
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if !model.isShowingCurrentWeek {
                Button("Today") {
                    withAnimation(.snappy) { model.showCurrentWeek() }
                }
                .accessibilityIdentifier("week.today")
            }
            Button {
                withAnimation(.snappy) { model.showNextWeek() }
            } label: {
                Label("Next Week", systemImage: "chevron.right")
            }
            .accessibilityIdentifier("week.next")
        }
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

#Preview("Empty week") {
    CalendarTabView(provider: SampleCalendarProvider(events: []))
}
