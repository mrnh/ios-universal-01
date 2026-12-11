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

    init(authorization: CalendarAuthorization = .fullAccess, grantsAccess: Bool = true, events: [CalendarEvent] = SampleCalendarProvider.sampleWeek()) {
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

    func events(from start: Date, to end: Date) -> [CalendarEvent] {
        events.filter { $0.start < end && $0.end > start }
    }

    func calendars() -> [CalendarInfo] {
        var seen: [String: CalendarInfo] = [:]
        for event in events where seen[event.calendarID] == nil {
            seen[event.calendarID] = CalendarInfo(
                id: event.calendarID, title: event.calendarName, color: event.calendarColor,
                account: Self.sampleAccounts[event.calendarName] ?? "On My iPhone"
            )
        }
        return Array(seen.values).sortedForDisplay()
    }

    private static let sampleAccounts = ["Work": "Google", "Personal": "iCloud", "Friends": "iCloud", "Travel": "iCloud"]

    func observeChanges(_ handler: @escaping @MainActor () -> Void) {
        changeHandler = handler
    }

    /// Simulates a change in the calendar database.
    func simulateChange() {
        changeHandler?()
    }

    /// A busy week around `now`: all-day and multi-day events, overlaps, short and late events.
    static func sampleWeek(now: Date = .now, calendar: Calendar = .current) -> [CalendarEvent] {
        let week = calendar.startOfWeek(for: now)
        func day(_ offset: Int) -> Date {
            calendar.date(byAdding: .day, value: offset, to: week) ?? week
        }
        func at(_ offset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day(offset)) ?? day(offset)
        }
        func event(_ id: String, _ title: String, _ start: Date, _ end: Date, allDay: Bool = false,
                   calendar name: String, _ color: Color, location: String? = nil, notes: String? = nil,
                   url: URL? = nil, recurring: Bool = false, organizer: String? = nil, attendees: Int = 0) -> CalendarEvent {
            CalendarEvent(id: id, title: title, start: start, end: end, isAllDay: allDay, calendarName: name,
                          calendarColor: color, location: location, notes: notes, url: url, isRecurring: recurring,
                          organizer: organizer, attendeeCount: attendees, calendarID: name.lowercased())
        }
        return [
            event("offsite", "Team Offsite", day(0), day(2), allDay: true, calendar: "Work", .blue,
                  location: "Lakeside Lodge", notes: "Bring a laptop and walking shoes."),
            event("standup", "Stand-up", at(0, 9), at(0, 9, 15), calendar: "Work", .blue, recurring: true),
            event("review", "Design Review", at(0, 10), at(0, 11, 30), calendar: "Work", .blue, organizer: "Sam", attendees: 6),
            event("lunch", "Lunch with Kim", at(0, 11), at(0, 12, 30), calendar: "Personal", .green, location: "Café Mitte"),
            event("call", "Call", at(0, 11, 15), at(0, 11, 45), calendar: "Friends", .orange),
            event("dentist", "Dentist", at(1, 8, 30), at(1, 9, 15), calendar: "Personal", .green,
                  location: "Hauptstraße 12, Berlin", url: URL(string: "https://example.com/appointment")),
            event("gym", "Gym", at(2, 18), at(2, 19, 30), calendar: "Personal", .green, recurring: true),
            event("book", "Book Club", at(3, 19), at(3, 21), calendar: "Friends", .orange,
                  notes: "Chapter 4 to 7.", recurring: true, organizer: "Alex", attendees: 5),
            event("party", "Birthday Party", at(4, 20), at(5, 1), calendar: "Friends", .orange),
            event("flight", "Flight to Lisbon", at(5, 7), at(5, 10), calendar: "Travel", .purple),
            event("holiday", "Holiday", day(5), day(7), allDay: true, calendar: "Travel", .purple),
            event("market", "Christmas Market", at(6, 15), at(6, 18), calendar: "Personal", .green),
        ]
    }
}
