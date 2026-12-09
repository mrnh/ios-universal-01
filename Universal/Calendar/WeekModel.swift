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

    @ObservationIgnored private let provider: any CalendarProvider
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let now: () -> Date

    init(provider: any CalendarProvider, calendar: Calendar = .current, now: @escaping () -> Date = Date.init) {
        self.provider = provider
        self.calendar = calendar
        self.now = now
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

    /// Re-reads the permission and the week's events, for example when the app comes back from Settings.
    func refresh() {
        authorization = provider.authorization
        let end = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart
        let events = authorization == .fullAccess ? provider.events(from: weekStart, to: end) : []
        layout = WeekLayout(weekStart: weekStart, events: events, calendar: calendar)
    }

    func showNextWeek() { moveWeek(by: 1) }
    func showPreviousWeek() { moveWeek(by: -1) }

    func showCurrentWeek() {
        weekStart = calendar.startOfWeek(for: now())
        refresh()
    }

    private func moveWeek(by weeks: Int) {
        guard let start = calendar.date(byAdding: .weekOfYear, value: weeks, to: weekStart) else { return }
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
