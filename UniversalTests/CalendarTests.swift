import Foundation
import SwiftUI
import Testing
@testable import Universal

private func makeCalendar() -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
}

private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, month: Int = 12, year: Int = 2026) -> Date {
    makeCalendar().date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private func event(_ id: String, start: Date, end: Date, allDay: Bool = false, title: String = "Event") -> CalendarEvent {
    CalendarEvent(id: id, title: title, start: start, end: end, isAllDay: allDay, calendarName: "Work", calendarColor: .blue)
}

struct CalendarEventTests {
    @Test func upcomingDropsFinishedSortsAndLimits() {
        let now = date(9, 12)
        let events = [
            event("later", start: date(12, 9), end: date(12, 10)),
            event("finished", start: date(9, 8), end: date(9, 9)),
            event("running", start: date(9, 11), end: date(9, 13)),
            event("soon", start: date(9, 15), end: date(9, 16)),
            event("far", start: date(20, 9), end: date(20, 10)),
        ]

        let upcoming = CalendarEvent.upcoming(events, after: now, limit: 3)

        #expect(upcoming.map(\.id) == ["running", "soon", "later"])
    }

    @Test func eventEndingExactlyNowIsDropped() {
        let now = date(9, 12)
        let upcoming = CalendarEvent.upcoming([event("a", start: date(9, 11), end: now)], after: now, limit: 3)

        #expect(upcoming.isEmpty)
    }

    @Test func allDayComesFirstOnTheSameStart() {
        let now = date(9, 0)
        let timed = event("timed", start: date(10), end: date(10, 1))
        let allDay = event("allDay", start: date(10), end: date(11), allDay: true)

        #expect(CalendarEvent.upcoming([timed, allDay], after: now, limit: 3).map(\.id) == ["allDay", "timed"])
    }

    @Test func limitOfZeroOrLessGivesNothing() {
        let events = [event("a", start: date(10, 9), end: date(10, 10))]

        #expect(CalendarEvent.upcoming(events, after: date(9), limit: 0).isEmpty)
        #expect(CalendarEvent.upcoming(events, after: date(9), limit: -1).isEmpty)
    }

    @Test func blankTitleGetsFallback() {
        #expect(event("a", start: date(9), end: date(10), title: "  ").displayTitle == "No Title")
        #expect(event("a", start: date(9), end: date(10), title: " Lunch ").displayTitle == "Lunch")
    }

    @Test func inProgress() {
        let e = event("a", start: date(9, 10), end: date(9, 11))

        #expect(e.isInProgress(at: date(9, 10, 30)))
        #expect(!e.isInProgress(at: date(9, 9)))
        #expect(!e.isInProgress(at: date(9, 11)))
    }

    @Test func blankStringsBecomeNil() {
        #expect("  \n".nilIfBlank == nil)
        #expect(" Room 4 ".nilIfBlank == "Room 4")
    }

    @Test func authorizationMapsWriteOnlyToDenied() {
        #expect(CalendarAuthorization(.writeOnly) == .denied)
        #expect(CalendarAuthorization(.denied) == .denied)
        #expect(CalendarAuthorization(.fullAccess) == .fullAccess)
        #expect(CalendarAuthorization(.notDetermined) == .notDetermined)
        #expect(CalendarAuthorization(.restricted) == .restricted)
    }
}

struct CalendarEventFormatterTests {
    private let formatter = CalendarEventFormatter(calendar: makeCalendar(), locale: Locale(identifier: "en_GB"))
    private let now = date(9, 12)

    @Test func relativeDayLabels() {
        #expect(formatter.dayLabel(for: date(9, 18), now: now) == "Today")
        #expect(formatter.dayLabel(for: date(10, 8), now: now) == "Tomorrow")
        let later = formatter.dayLabel(for: date(12, 8), now: now)
        #expect(later.contains("Sat") && later.contains("12") && later.contains("Dec"))
        #expect(!later.contains("2026"), "the current year is left out")
    }

    @Test func otherYearShowsTheYear() {
        let label = formatter.dayLabel(for: date(5, 8, month: 1, year: 2027), now: now)
        #expect(label.contains("Tue") && label.contains("Jan") && label.contains("2027"))
    }

    @Test func timedEventOnOneDay() {
        let e = event("a", start: date(9, 14), end: date(9, 15, 30))

        let expected = "Today, \(formatter.timeLabel(for: e.start)) – \(formatter.timeLabel(for: e.end))"
        #expect(formatter.whenLabel(for: e, now: now) == expected)
        #expect(expected.contains("14:00") && expected.contains("15:30"))
    }

    @Test func timedEventOverMidnight() {
        let e = event("a", start: date(9, 22), end: date(10, 2))

        let expected = "Today, \(formatter.timeLabel(for: e.start)) – Tomorrow, \(formatter.timeLabel(for: e.end))"
        #expect(formatter.whenLabel(for: e, now: now) == expected)
    }

    @Test func singleAllDayEvent() {
        let e = event("a", start: date(10), end: date(11), allDay: true)

        #expect(formatter.whenLabel(for: e, now: now) == "Tomorrow, All day")
    }

    @Test func allDayEventEndingASecondBeforeMidnight() {
        let e = event("a", start: date(10), end: date(10, 23, 59).addingTimeInterval(59), allDay: true)

        #expect(formatter.whenLabel(for: e, now: now) == "Tomorrow, All day")
    }

    @Test func multiDayAllDayEvent() {
        let e = event("a", start: date(10), end: date(13), allDay: true)

        let expected = "Tomorrow – \(formatter.dayLabel(for: date(12), now: now)), All day"
        #expect(formatter.whenLabel(for: e, now: now) == expected)
    }
}

@MainActor
struct UpcomingEventsModelTests {
    private let now = date(9, 12)

    private func makeModel(_ provider: SampleCalendarProvider) -> UpcomingEventsModel {
        UpcomingEventsModel(provider: provider, now: { date(9, 12) })
    }

    @Test func loadsAtMostThreeEventsWithAccess() {
        let provider = SampleCalendarProvider(events: SampleCalendarProvider.sampleEvents(now: now, calendar: makeCalendar()))
        let model = makeModel(provider)

        model.refresh()

        #expect(model.authorization == .fullAccess)
        #expect(model.events.map(\.id) == ["sample-1", "sample-2", "sample-3"])
        #expect(model.hasLoaded)
    }

    @Test func loadsNothingWithoutAccess() {
        let model = makeModel(SampleCalendarProvider(authorization: .denied))

        model.refresh()

        #expect(model.authorization == .denied)
        #expect(model.events.isEmpty)
    }

    @Test func grantingAccessLoadsEvents() async {
        let provider = SampleCalendarProvider(authorization: .notDetermined, events: SampleCalendarProvider.sampleEvents(now: now, calendar: makeCalendar()))
        let model = makeModel(provider)
        #expect(model.authorization == .notDetermined)

        await model.requestAccess()

        #expect(model.authorization == .fullAccess)
        #expect(model.events.count == 3)
        #expect(!model.isRequestingAccess)
    }

    @Test func refusingAccessShowsDenied() async {
        let model = makeModel(SampleCalendarProvider(authorization: .notDetermined, grantsAccess: false))

        await model.requestAccess()

        #expect(model.authorization == .denied)
        #expect(model.events.isEmpty)
    }

    @Test func calendarChangesReload() {
        let provider = SampleCalendarProvider(events: [])
        let model = makeModel(provider)
        model.refresh()
        #expect(model.events.isEmpty)

        provider.events = [event("new", start: date(10, 9), end: date(10, 10))]
        provider.simulateChange()

        #expect(model.events.map(\.id) == ["new"])
    }

    @Test func failingRequestKeepsStateAndShowsError() async {
        let model = UpcomingEventsModel(provider: FailingProvider(), now: { date(9, 12) })

        await model.requestAccess()

        #expect(model.authorization == .notDetermined)
        #expect(model.errorMessage != nil)
    }
}

@MainActor
private final class FailingProvider: CalendarProvider {
    struct Failure: Error {}
    var authorization: CalendarAuthorization { .notDetermined }
    func requestFullAccess() async throws -> Bool { throw Failure() }
    func upcomingEvents(after now: Date, limit: Int) -> [CalendarEvent] { [] }
    func observeChanges(_ handler: @escaping @MainActor () -> Void) {}
}
