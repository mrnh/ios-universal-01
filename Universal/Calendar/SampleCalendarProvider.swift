import Foundation
import SwiftUI

/// Fake calendar data for previews and UI tests, so they do not depend on the device's calendars.
@MainActor
final class SampleCalendarProvider: CalendarProvider {
    var authorization: CalendarAuthorization
    /// What the fake permission prompt answers.
    var grantsAccess: Bool
    var events: [CalendarEvent]
    private var changeHandler: (@MainActor () -> Void)?

    init(authorization: CalendarAuthorization = .fullAccess, grantsAccess: Bool = true, events: [CalendarEvent] = SampleCalendarProvider.sampleEvents()) {
        self.authorization = authorization
        self.grantsAccess = grantsAccess
        self.events = events
    }

    func requestFullAccess() async throws -> Bool {
        if authorization == .notDetermined {
            authorization = grantsAccess ? .fullAccess : .denied
        }
        return authorization == .fullAccess
    }

    func upcomingEvents(after now: Date, limit: Int) -> [CalendarEvent] {
        CalendarEvent.upcoming(events, after: now, limit: limit)
    }

    func observeChanges(_ handler: @escaping @MainActor () -> Void) {
        changeHandler = handler
    }

    /// Simulates a change in the calendar database.
    func simulateChange() {
        changeHandler?()
    }

    /// Four events around `now`: one all-day today, two timed ones, and one far enough out to be cut.
    static func sampleEvents(now: Date = .now, calendar: Calendar = .current) -> [CalendarEvent] {
        let today = calendar.startOfDay(for: now)
        func at(days: Int, hour: Int, minute: Int = 0) -> Date {
            let day = calendar.date(byAdding: .day, value: days, to: today) ?? today
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        return [
            CalendarEvent(
                id: "sample-1", title: "Team Offsite", start: today, end: tomorrow, isAllDay: true,
                calendarName: "Work", calendarColor: .blue, location: "Lakeside Lodge",
                notes: "Bring a laptop and walking shoes."
            ),
            CalendarEvent(
                id: "sample-2", title: "Dentist", start: at(days: 1, hour: 9, minute: 30), end: at(days: 1, hour: 10, minute: 15),
                isAllDay: false, calendarName: "Personal", calendarColor: .green,
                location: "Hauptstraße 12, Berlin", url: URL(string: "https://example.com/appointment")
            ),
            CalendarEvent(
                id: "sample-3", title: "Book Club", start: at(days: 3, hour: 19), end: at(days: 3, hour: 21),
                isAllDay: false, calendarName: "Friends", calendarColor: .orange,
                notes: "Chapter 4 to 7.", isRecurring: true, organizer: "Alex", attendeeCount: 5
            ),
            CalendarEvent(
                id: "sample-4", title: "Flight to Lisbon", start: at(days: 6, hour: 7), end: at(days: 6, hour: 10),
                isAllDay: false, calendarName: "Travel", calendarColor: .purple
            ),
        ]
    }
}
