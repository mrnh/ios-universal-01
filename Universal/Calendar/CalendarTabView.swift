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
                .navigationTitle("Calendar")
                .navigationBarTitleDisplayMode(.inline)
                // The week view has no bar on top: its controls live in the row below the grid.
                .toolbar(model.authorization == .fullAccess ? .hidden : .automatic, for: .navigationBar)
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
                             onNextWeek: { changeWeek(direction: 1) { model.showNextWeek() } },
                             onPreviousWeek: { changeWeek(direction: -1) { model.showPreviousWeek() } })
                    .padding(.trailing, 4)
                    // A new identity per week lets the old week slide out and the new one slide in.
                    .id(model.weekStart)
                    .transition(.push(from: model.weekMoveDirection > 0 ? .trailing : .leading))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("week.grid")
                    .frame(maxHeight: .infinity)
                    .clipped()
                bottomRow
            }
        }
    }

    /// The full-width bar under the grid: the selected event, or the month and week number with
    /// "Today" (when away from this week) and the calendar filter at its right end.
    private var bottomRow: some View {
        EventPreviewBar(event: model.selectedEvent,
                        weekTitle: formatter.weekTitle(weekStart: model.weekStart),
                        weekNumber: formatter.weekNumberLabel(weekStart: model.weekStart)) {
            HStack(spacing: 8) {
                if model.directionToToday != 0 {
                    todayButton
                        .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .trailing)))
                }
                Button {
                    isShowingCalendarList = true
                } label: {
                    Image(systemName: model.isFiltering
                          ? "line.3.horizontal.decrease.circle.fill"
                          : "line.3.horizontal.decrease.circle")
                        .font(.system(size: 26))
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .accessibilityLabel("Calendars")
                .accessibilityIdentifier("week.calendars")
                .accessibilityValue(model.isFiltering ? String(localized: "Some calendars hidden") : "")
            }
            .animation(.smooth(duration: 0.3), value: model.directionToToday != 0)
        }
    }

    /// Jumps back to this week. The arrow points the way to today: left with the text after it when
    /// today is in the past, right after the text when today is still ahead.
    private var todayButton: some View {
        let todayIsAhead = model.directionToToday > 0
        return Button {
            changeWeek(direction: model.directionToToday) { model.showCurrentWeek() }
        } label: {
            HStack(spacing: 4) {
                if !todayIsAhead { Image(systemName: "arrow.uturn.backward") }
                Text("Today")
                if todayIsAhead { Image(systemName: "arrow.uturn.forward") }
            }
            .font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .accessibilityIdentifier("week.today")
        .accessibilityValue(todayIsAhead ? String(localized: "Later") : String(localized: "Earlier"))
    }

    /// Runs a week change with the slide animation. The direction is set in an update of its own
    /// first: SwiftUI removes a view with the transition it had in its last update, so without this
    /// the outgoing week would still slide the old way after a change of direction.
    private func changeWeek(direction: Int, _ change: @escaping () -> Void) {
        model.prepareWeekChange(direction: direction)
        Task { @MainActor in
            withAnimation(.smooth(duration: 0.35)) { change() }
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
