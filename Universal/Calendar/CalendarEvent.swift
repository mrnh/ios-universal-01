import Foundation
import SwiftUI

/// A calendar event as the app shows it, independent of EventKit so it can be tested and previewed.
struct CalendarEvent: Identifiable, Equatable, Sendable {
    let id: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var calendarName: String
    var calendarColor: Color
    var location: String?
    var notes: String?
    var url: URL?
    var isRecurring: Bool = false
    var organizer: String?
    var attendeeCount: Int = 0
    var timeZone: TimeZone?

    /// The title, or a fallback for events that have none.
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? String(localized: "No Title") : trimmed
    }

    /// Whether the event has started but not yet ended.
    func isInProgress(at now: Date) -> Bool {
        start <= now && now < end
    }
}

extension CalendarEvent {
    /// Picks the events still to come (or still running), soonest first.
    ///
    /// EventKit returns every event that overlaps the search range, unordered, so this
    /// drops finished ones, sorts by start (all-day events first on the same start),
    /// and keeps at most `limit`.
    static func upcoming(_ events: [CalendarEvent], after now: Date, limit: Int) -> [CalendarEvent] {
        let pending = events.filter { $0.end > now }
        let sorted = pending.sorted { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
            if lhs.end != rhs.end { return lhs.end < rhs.end }
            return lhs.id < rhs.id
        }
        return Array(sorted.prefix(max(limit, 0)))
    }
}
