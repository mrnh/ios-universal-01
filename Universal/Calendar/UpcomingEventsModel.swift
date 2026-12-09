import Foundation
import Observation
import OSLog

/// State of the Calendar tab: the permission and the next few events.
@MainActor
@Observable
final class UpcomingEventsModel {
    /// How many events the tab lists.
    static let eventLimit = 3

    private(set) var authorization: CalendarAuthorization
    private(set) var events: [CalendarEvent] = []
    private(set) var hasLoaded = false
    private(set) var isRequestingAccess = false
    /// Set when the permission request itself failed (not when the user said no).
    private(set) var errorMessage: String?

    @ObservationIgnored private let provider: any CalendarProvider
    @ObservationIgnored private let now: () -> Date

    init(provider: any CalendarProvider, now: @escaping () -> Date = Date.init) {
        self.provider = provider
        self.now = now
        authorization = provider.authorization
        provider.observeChanges { [weak self] in self?.refresh() }
    }

    /// Re-reads the permission and the events, for example when the app comes back from Settings.
    func refresh() {
        authorization = provider.authorization
        events = authorization == .fullAccess
            ? provider.upcomingEvents(after: now(), limit: Self.eventLimit)
            : []
        hasLoaded = true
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
