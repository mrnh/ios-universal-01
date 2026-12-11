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
    /// The calendar's identifier, used to show or hide whole calendars.
    var calendarID: String = ""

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

extension CalendarEvent: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

/// One of the user's calendars, for choosing which ones the week shows.
struct CalendarInfo: Identifiable, Equatable, Sendable {
    let id: String
    var title: String
    var color: Color
    /// The account it belongs to, such as "iCloud" or a Google address.
    var account: String
}
