import Foundation
import Observation
import OSLog

/// State of the Calendar tab: the permission, the week on screen and its events.
@MainActor
@Observable
final class WeekModel {
    private(set) var authorization: CalendarAuthorization
    /// The first day of the week on screen.
    private(set) var weekStart: Date
    private(set) var layout: WeekLayout
    private(set) var isRequestingAccess = false
    /// Set when the permission request itself failed (not when the user said no).
    private(set) var errorMessage: String?
    /// All of the user's calendars, for the show/hide list.
    private(set) var calendars: [CalendarInfo] = []
    /// Calendars the user chose to hide. Stored, so new calendars show up by default.
    private(set) var hiddenCalendarIDs: Set<String>

    /// Direction of the last week change: 1 = forward in time, -1 = back. Drives the slide animation.
    private(set) var weekMoveDirection = 1

    /// The event the user tapped in the grid, shown in the bar below it.
    private(set) var selectedEventID: String?

    /// UserDefaults key for `hiddenCalendarIDs`.
    static let hiddenCalendarsKey = "calendar.hiddenCalendarIDs"

    @ObservationIgnored private let provider: any CalendarProvider
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let defaults: UserDefaults

    init(provider: any CalendarProvider, calendar: Calendar = .current, defaults: UserDefaults = .standard,
         now: @escaping () -> Date = Date.init) {
        self.provider = provider
        self.calendar = calendar
        self.defaults = defaults
        self.now = now
        hiddenCalendarIDs = Set(defaults.stringArray(forKey: Self.hiddenCalendarsKey) ?? [])
        let start = calendar.startOfWeek(for: now())
        weekStart = start
        layout = WeekLayout(weekStart: start, events: [], calendar: calendar)
        authorization = provider.authorization
        provider.observeChanges { [weak self] in self?.refresh() }
    }

    /// Whether the week on screen contains today.
    var isShowingCurrentWeek: Bool {
        calendar.isDate(weekStart, inSameDayAs: calendar.startOfWeek(for: now()))
    }

    /// Where today lies from the week on screen: 1 = later, -1 = earlier, 0 = this week.
    var directionToToday: Int {
        let current = calendar.startOfWeek(for: now())
        if calendar.isDate(weekStart, inSameDayAs: current) { return 0 }
        return current > weekStart ? 1 : -1
    }

    /// Sets the slide direction ahead of a week change. The view applies it in its own update
    /// first, so the week that slides out already uses the new direction.
    func prepareWeekChange(direction: Int) {
        weekMoveDirection = direction >= 0 ? 1 : -1
    }

    /// Re-reads the permission and the week's events, for example when the app comes back from Settings.
    func refresh() {
        authorization = provider.authorization
        calendars = authorization == .fullAccess ? provider.calendars() : []
        let end = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart
        let events = authorization == .fullAccess ? provider.events(from: weekStart, to: end) : []
        let hidden = hiddenCalendarIDs
        layout = WeekLayout(weekStart: weekStart, events: events.filter { !hidden.contains($0.calendarID) }, calendar: calendar)
    }

    // MARK: Showing and hiding calendars

    /// Whether some of the user's calendars are hidden right now.
    var isFiltering: Bool {
        calendars.contains { hiddenCalendarIDs.contains($0.id) }
    }

    func isVisible(_ calendarInfo: CalendarInfo) -> Bool {
        !hiddenCalendarIDs.contains(calendarInfo.id)
    }

    func setVisible(_ visible: Bool, for calendarInfo: CalendarInfo) {
        if visible {
            hiddenCalendarIDs.remove(calendarInfo.id)
        } else {
            hiddenCalendarIDs.insert(calendarInfo.id)
        }
        saveHiddenCalendars()
    }

    func showAllCalendars() {
        hiddenCalendarIDs.subtract(calendars.map(\.id))
        saveHiddenCalendars()
    }

    func hideAllCalendars() {
        hiddenCalendarIDs.formUnion(calendars.map(\.id))
        saveHiddenCalendars()
    }

    private func saveHiddenCalendars() {
        defaults.set(hiddenCalendarIDs.sorted(), forKey: Self.hiddenCalendarsKey)
        refresh()
    }

    // MARK: Selection

    /// The selected event, as long as it is still on screen (not hidden or deleted meanwhile).
    var selectedEvent: CalendarEvent? {
        guard let id = selectedEventID else { return nil }
        return layout.timedBlocks.first { $0.event.id == id }?.event
            ?? layout.allDayBars.first { $0.event.id == id }?.event
    }

    /// Selects `event`, or clears the selection when it is already selected.
    func toggleSelection(of event: CalendarEvent) {
        selectedEventID = selectedEventID == event.id ? nil : event.id
    }

    func clearSelection() {
        selectedEventID = nil
    }

    func showNextWeek() { moveWeek(by: 1) }
    func showPreviousWeek() { moveWeek(by: -1) }

    func showCurrentWeek() {
        selectedEventID = nil
        let current = calendar.startOfWeek(for: now())
        weekMoveDirection = current >= weekStart ? 1 : -1
        weekStart = current
        refresh()
    }

    private func moveWeek(by weeks: Int) {
        guard let start = calendar.date(byAdding: .weekOfYear, value: weeks, to: weekStart) else { return }
        selectedEventID = nil
        weekMoveDirection = weeks >= 0 ? 1 : -1
        weekStart = calendar.startOfWeek(for: start)
        refresh()
    }

    /// Asks for full access, then loads the events if the user allowed it.
    func requestAccess() async {
        guard !isRequestingAccess else { return }
        isRequestingAccess = true
        errorMessage = nil
        defer { isRequestingAccess = false }
        do {
            _ = try await provider.requestFullAccess()
        } catch {
            Logger.calendar.error("Calendar access request failed: \(error.localizedDescription, privacy: .public)")
            errorMessage = error.localizedDescription
        }
        refresh()
    }
}
