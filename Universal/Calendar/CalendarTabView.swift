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
                // The week view shows month and week number in the bar below the grid instead.
                .navigationTitle(model.authorization == .fullAccess ? "" : String(localized: "Calendar"))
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
                             onNextWeek: { changeWeek { model.showNextWeek() } },
                             onPreviousWeek: { changeWeek { model.showPreviousWeek() } })
                    .padding(.trailing, 4)
                    // A new identity per week lets the old week slide out and the new one slide in.
                    .id(model.weekStart)
                    .transition(.push(from: model.weekMoveDirection > 0 ? .trailing : .leading))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("week.grid")
                    .frame(maxHeight: .infinity)
                    .clipped()
                EventPreviewBar(event: model.selectedEvent,
                                weekTitle: formatter.weekTitle(weekStart: model.weekStart),
                                weekNumber: formatter.weekNumberLabel(weekStart: model.weekStart))
            }
        }
    }

    /// Runs a week change with the slide animation.
    private func changeWeek(_ change: () -> Void) {
        withAnimation(.smooth(duration: 0.35)) { change() }
    }

    @ToolbarContentBuilder
    private var weekToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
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
        // "Today" stands on its own in the middle, apart from the arrows.
        ToolbarItem(placement: .principal) {
            if !model.isShowingCurrentWeek {
                Button {
                    changeWeek { model.showCurrentWeek() }
                } label: {
                    Label("Today", systemImage: "arrow.uturn.backward")
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .accessibilityIdentifier("week.today")
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                changeWeek { model.showPreviousWeek() }
            } label: {
                Label("Previous Week", systemImage: "chevron.left")
            }
            .accessibilityIdentifier("week.previous")
            Button {
                changeWeek { model.showNextWeek() }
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
