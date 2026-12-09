import EventKit
import OSLog
import SwiftUI

/// What the app may do with the user's calendars.
enum CalendarAuthorization: Equatable, Sendable {
    /// The app has not asked yet.
    case notDetermined
    /// The user said no, or allowed adding events only (which cannot read them).
    case denied
    /// A device policy (such as Screen Time or a profile) blocks access.
    case restricted
    /// The app may read all events.
    case fullAccess

    init(_ status: EKAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .restricted: self = .restricted
        case .fullAccess: self = .fullAccess
        case .denied, .writeOnly: self = .denied
        @unknown default: self = .denied
        }
    }
}

/// Where the Calendar tab gets permission and events from. Lets tests and previews use fake data.
@MainActor
protocol CalendarProvider: AnyObject {
    var authorization: CalendarAuthorization { get }
    /// Shows the system permission prompt (only the first time) and returns whether access was granted.
    func requestFullAccess() async throws -> Bool
    /// Events that end after `now`, soonest first, at most `limit`.
    func upcomingEvents(after now: Date, limit: Int) -> [CalendarEvent]
    /// Calls `handler` whenever the calendar database changes.
    func observeChanges(_ handler: @escaping @MainActor () -> Void)
}

/// Reads the user's calendars through EventKit.
@MainActor
final class EventKitCalendarProvider: CalendarProvider {
    private let store = EKEventStore()
    private var changeObserver: (any NSObjectProtocol)?

    /// Search windows tried in order until enough events turn up, to keep the usual search short.
    private static let searchWindowsInDays = [14, 90, 365]

    var authorization: CalendarAuthorization {
        CalendarAuthorization(EKEventStore.authorizationStatus(for: .event))
    }

    func requestFullAccess() async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            store.requestFullAccessToEvents { granted, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: granted)
                }
            }
        }
    }

    func upcomingEvents(after now: Date, limit: Int) -> [CalendarEvent] {
        guard authorization == .fullAccess else { return [] }
        var found: [CalendarEvent] = []
        for days in Self.searchWindowsInDays {
            guard let end = Calendar.current.date(byAdding: .day, value: days, to: now) else { continue }
            // nil calendars = all calendars the user has, from every account.
            let predicate = store.predicateForEvents(withStart: now, end: end, calendars: nil)
            found = store.events(matching: predicate).map(CalendarEvent.init(event:))
            if found.count(where: { $0.end > now }) >= limit { break }
        }
        return CalendarEvent.upcoming(found, after: now, limit: limit)
    }

    func observeChanges(_ handler: @escaping @MainActor () -> Void) {
        if let changeObserver {
            NotificationCenter.default.removeObserver(changeObserver)
        }
        changeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { _ in
            MainActor.assumeIsolated { handler() }
        }
    }
}

extension CalendarEvent {
    init(event: EKEvent) {
        let organizer = event.organizer.flatMap { participant in
            participant.name ?? participant.url.absoluteString.replacingOccurrences(of: "mailto:", with: "")
        }
        self.init(
            // One recurring event shares its identifier across occurrences, so add the start.
            id: "\(event.calendarItemIdentifier)-\(event.startDate.timeIntervalSinceReferenceDate)",
            title: event.title ?? "",
            start: event.startDate,
            end: event.endDate,
            isAllDay: event.isAllDay,
            calendarName: event.calendar?.title ?? "",
            calendarColor: event.calendar?.cgColor.map { Color(cgColor: $0) } ?? .accentColor,
            location: event.location?.nilIfBlank,
            notes: event.notes?.nilIfBlank,
            url: event.url,
            isRecurring: event.hasRecurrenceRules,
            organizer: organizer?.nilIfBlank,
            attendeeCount: event.attendees?.count ?? 0,
            timeZone: event.timeZone
        )
    }
}

extension String {
    /// The string without surrounding whitespace, or nil when nothing is left.
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

extension Logger {
    /// Messages about reading the user's calendars.
    static let calendar = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.mrnh.universal01", category: "Calendar")
}
