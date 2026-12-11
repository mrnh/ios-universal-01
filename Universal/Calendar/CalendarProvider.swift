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
    /// Every event that overlaps the range `start..<end`, from all calendars.
    func events(from start: Date, to end: Date) -> [CalendarEvent]
    /// All calendars that can hold events, sorted by account and title.
    func calendars() -> [CalendarInfo]
    /// Calls `handler` whenever the calendar database changes.
    func observeChanges(_ handler: @escaping @MainActor () -> Void)
}

/// Reads the user's calendars through EventKit.
@MainActor
final class EventKitCalendarProvider: CalendarProvider {
    private let store = EKEventStore()
    private var changeObserver: (any NSObjectProtocol)?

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

    func events(from start: Date, to end: Date) -> [CalendarEvent] {
        guard authorization == .fullAccess, start < end else { return [] }
        // nil calendars = all calendars the user has, from every account.
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).map(CalendarEvent.init(event:))
    }

    func calendars() -> [CalendarInfo] {
        guard authorization == .fullAccess else { return [] }
        return store.calendars(for: .event)
            .map { calendar in
                CalendarInfo(
                    id: calendar.calendarIdentifier,
                    title: calendar.title,
                    color: calendar.cgColor.map { Color(cgColor: $0) } ?? .accentColor,
                    account: calendar.source?.title ?? ""
                )
            }
            .sortedForDisplay()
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
            timeZone: event.timeZone,
            calendarID: event.calendar?.calendarIdentifier ?? ""
        )
    }
}

extension [CalendarInfo] {
    /// Sorted by account, then calendar title, the way the Calendar app lists them.
    func sortedForDisplay() -> [CalendarInfo] {
        sorted {
            let byAccount = $0.account.localizedStandardCompare($1.account)
            if byAccount != .orderedSame { return byAccount == .orderedAscending }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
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
