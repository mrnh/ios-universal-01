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

/// An empty UserDefaults store of its own for each test.
private func freshDefaults() -> UserDefaults {
    let name = "tests.calendar.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

private func event(_ id: String, start: Date, end: Date, allDay: Bool = false, title: String = "Event") -> CalendarEvent {
    CalendarEvent(id: id, title: title, start: start, end: end, isAllDay: allDay, calendarName: "Work", calendarColor: .blue)
}

struct CalendarEventTests {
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
    @Test func weekTitles() {
        #expect(formatter.weekTitle(weekStart: date(7)) == "December 2026")
        #expect(formatter.weekTitle(weekStart: date(30, month: 11)) == "Nov – Dec 2026")
        #expect(formatter.weekTitle(weekStart: date(28)) == "Dec 2026 – Jan 2027")
    }

    @Test func weekNumber() {
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = makeCalendar().timeZone
        let isoFormatter = CalendarEventFormatter(calendar: iso, locale: Locale(identifier: "en_GB"))
        #expect(isoFormatter.weekNumberLabel(weekStart: date(7)) == "Week 50")
    }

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

struct WeekLayoutTests {
    // Monday 7 December 2026.
    private let monday = date(7)
    private let calendar = makeCalendar()

    private func layout(_ events: [CalendarEvent]) -> WeekLayout {
        WeekLayout(weekStart: monday, events: events, calendar: calendar)
    }

    @Test func hasSevenDaysFromTheWeekStart() {
        let days = layout([]).days
        #expect(days.count == 7)
        #expect(days.first == date(7))
        #expect(days.last == date(13))
    }

    @Test func startOfWeekIsMondayInGermany() {
        var german = makeCalendar()
        german.locale = Locale(identifier: "de_DE")
        german.firstWeekday = 2
        #expect(german.startOfWeek(for: date(10, 15)) == date(7))
        #expect(german.startOfWeek(for: date(13, 23)) == date(7))
    }

    @Test func placesTimedEventInItsDayAndMinutes() {
        let blocks = layout([event("a", start: date(9, 14), end: date(9, 15, 30))]).timedBlocks

        #expect(blocks.count == 1)
        #expect(blocks[0].dayIndex == 2)
        #expect(blocks[0].startMinute == 14 * 60)
        #expect(blocks[0].endMinute == 15.5 * 60)
        #expect(blocks[0].lane == 0 && blocks[0].laneCount == 1)
    }

    @Test func overlappingEventsShareTheColumn() {
        let blocks = layout([
            event("a", start: date(7, 10), end: date(7, 11, 30)),
            event("b", start: date(7, 11), end: date(7, 12, 30)),
            event("c", start: date(7, 11, 15), end: date(7, 11, 45)),
            event("d", start: date(7, 13), end: date(7, 14)),
        ]).timedBlocks
        let byID = Dictionary(uniqueKeysWithValues: blocks.map { ($0.event.id, $0) })

        #expect(byID["a"]?.lane == 0)
        #expect(byID["b"]?.lane == 1)
        #expect(byID["c"]?.lane == 2)
        #expect([byID["a"], byID["b"], byID["c"]].allSatisfy { $0?.laneCount == 3 })
        #expect(byID["d"]?.lane == 0 && byID["d"]?.laneCount == 1, "a later event gets the full width again")
    }

    @Test func freedLaneIsReused() {
        let blocks = layout([
            event("long", start: date(7, 9), end: date(7, 12)),
            event("first", start: date(7, 9), end: date(7, 10)),
            event("second", start: date(7, 10), end: date(7, 11)),
        ]).timedBlocks
        let byID = Dictionary(uniqueKeysWithValues: blocks.map { ($0.event.id, $0) })

        #expect(byID["second"]?.lane == byID["first"]?.lane)
        #expect(blocks.allSatisfy { $0.laneCount == 2 })
    }

    @Test func eventOverMidnightIsSplitIntoTwoDays() {
        let blocks = layout([event("party", start: date(11, 20), end: date(12, 1))]).timedBlocks
            .sorted { $0.dayIndex < $1.dayIndex }

        #expect(blocks.map(\.dayIndex) == [4, 5])
        #expect(blocks[0].continuesToNextDay && !blocks[0].continuesFromPreviousDay)
        #expect(blocks[1].continuesFromPreviousDay)
        // The visible hours are 8–21, so both parts are cut to them.
        #expect(blocks[0].startMinute == 20 * 60 && blocks[0].endMinute == 21 * 60)
        #expect(blocks[1].startMinute == 8 * 60 && blocks[1].endMinute == 8 * 60 + WeekLayout.minimumBlockMinutes)
    }

    @Test func shortEventsGetAMinimumHeight() {
        let block = layout([event("a", start: date(7, 9), end: date(7, 9, 5))]).timedBlocks[0]

        #expect(block.endMinute - block.startMinute == WeekLayout.minimumBlockMinutes)
    }

    @Test func allDayEventsBecomeBarsAcrossTheirDays() {
        let result = layout([
            event("trip", start: date(9), end: date(12), allDay: true),
            event("single", start: date(10), end: date(11), allDay: true),
            event("before", start: date(1), end: date(8), allDay: true),
        ])
        let bars = Dictionary(uniqueKeysWithValues: result.allDayBars.map { ($0.event.id, $0) })

        #expect(result.timedBlocks.isEmpty)
        #expect(bars["trip"]?.firstDay == 2 && bars["trip"]?.lastDay == 4)
        #expect(bars["single"]?.firstDay == 3 && bars["single"]?.lastDay == 3)
        #expect(bars["trip"]?.row != bars["single"]?.row, "overlapping bars get separate rows")
        #expect(bars["before"]?.firstDay == 0 && bars["before"]?.lastDay == 0)
        #expect(bars["before"]?.continuesFromPreviousWeek == true)
        #expect(bars["before"]?.row == 0, "a free row is reused")
        #expect(result.allDayRowCount == 2)
    }

    @Test func timedEventCoveringWholeDaysCountsAsAllDay() {
        let result = layout([event("conf", start: date(7, 9), end: date(9, 18))])
        let bar = result.allDayBars.first

        #expect(bar?.firstDay == 1 && bar?.lastDay == 1, "the fully covered day is a bar")
        #expect(result.timedBlocks.map(\.dayIndex).sorted() == [0, 2], "the partial days stay in the timeline")
    }

    @Test func hiddenAllDayCountsPerDay() {
        let result = layout((0..<4).map { event("e\($0)", start: date(8), end: date(9), allDay: true) })

        #expect(result.allDayRowCount == 4)
        #expect(result.hiddenAllDayCount(day: 1, rowLimit: 2) == 2)
        #expect(result.hiddenAllDayCount(day: 0, rowLimit: 2) == 0)
    }

    @Test func visibleHoursWidenAroundEvents() {
        #expect(layout([]).visibleHours == 8..<20)
        #expect(layout([event("a", start: date(8, 6, 30), end: date(8, 7))]).visibleHours == 6..<20)
        #expect(layout([event("a", start: date(8, 21), end: date(8, 22, 15))]).visibleHours == 8..<23)
        #expect(layout([event("a", start: date(11, 20), end: date(12, 1))]).visibleHours == 8..<21,
                "the night part of an event over midnight does not stretch the range")
        #expect(layout([event("a", start: date(11, 23), end: date(12, 7))]).visibleHours == 8..<24)
    }

    @Test func cutNightPartGetsItsOwnLaneNextToAnEarlyEvent() {
        let blocks = layout([
            event("party", start: date(11, 20), end: date(12, 1)),
            event("flight", start: date(12, 7), end: date(12, 10)),
        ]).timedBlocks.filter { $0.dayIndex == 5 }

        #expect(blocks.count == 2)
        #expect(blocks.allSatisfy { $0.laneCount == 2 }, "the cut part is drawn at 7:00, next to the flight")
    }

    @Test func eventsOutsideTheWeekAreIgnored() {
        let result = layout([
            event("before", start: date(6, 10), end: date(6, 11)),
            event("after", start: date(14, 10), end: date(14, 11)),
        ])
        #expect(result.timedBlocks.isEmpty && result.allDayBars.isEmpty)
    }
}

@MainActor
struct WeekModelTests {
    private let calendar = makeCalendar()

    private func makeModel(_ provider: SampleCalendarProvider, defaults: UserDefaults = freshDefaults()) -> WeekModel {
        var german = makeCalendar()
        german.firstWeekday = 2
        return WeekModel(provider: provider, calendar: german, defaults: defaults, now: { date(9, 12) })
    }

    private var sample: [CalendarEvent] {
        var german = makeCalendar()
        german.firstWeekday = 2
        return SampleCalendarProvider.sampleWeek(now: date(9, 12), calendar: german)
    }

    @Test func startsOnTheCurrentWeek() {
        let model = makeModel(SampleCalendarProvider(events: sample))
        model.refresh()

        #expect(model.weekStart == date(7))
        #expect(model.isShowingCurrentWeek)
        #expect(!model.layout.timedBlocks.isEmpty)
        #expect(!model.layout.allDayBars.isEmpty)
    }

    @Test func movesBetweenWeeks() {
        let model = makeModel(SampleCalendarProvider(events: sample))
        model.refresh()

        model.showNextWeek()
        #expect(model.weekStart == date(14))
        #expect(!model.isShowingCurrentWeek)
        #expect(model.layout.timedBlocks.isEmpty, "the sample events are all in the current week")

        model.showPreviousWeek()
        model.showPreviousWeek()
        #expect(model.weekStart == date(30, month: 11))

        model.showCurrentWeek()
        #expect(model.weekStart == date(7))
    }

    @Test func remembersTheDirectionOfTheLastWeekChange() {
        let model = makeModel(SampleCalendarProvider(events: sample))
        model.refresh()

        model.showNextWeek()
        #expect(model.weekMoveDirection == 1)
        model.showCurrentWeek()
        #expect(model.weekMoveDirection == -1, "back to today from a later week goes backwards")
        model.showPreviousWeek()
        #expect(model.weekMoveDirection == -1)
        model.showCurrentWeek()
        #expect(model.weekMoveDirection == 1)
    }

    @Test func loadsNothingWithoutAccess() {
        let model = makeModel(SampleCalendarProvider(authorization: .denied, events: sample))
        model.refresh()

        #expect(model.authorization == .denied)
        #expect(model.layout.timedBlocks.isEmpty)
    }

    @Test func grantingAccessLoadsEvents() async {
        let model = makeModel(SampleCalendarProvider(authorization: .notDetermined, events: sample))
        #expect(model.authorization == .notDetermined)

        await model.requestAccess()

        #expect(model.authorization == .fullAccess)
        #expect(!model.layout.timedBlocks.isEmpty)
        #expect(!model.isRequestingAccess)
    }

    @Test func refusingAccessShowsDenied() async {
        let model = makeModel(SampleCalendarProvider(authorization: .notDetermined, grantsAccess: false))

        await model.requestAccess()

        #expect(model.authorization == .denied)
    }

    @Test func calendarChangesReload() {
        let provider = SampleCalendarProvider(events: [])
        let model = makeModel(provider)
        model.refresh()
        #expect(model.layout.timedBlocks.isEmpty)

        provider.events = [event("new", start: date(10, 9), end: date(10, 10))]
        provider.simulateChange()

        #expect(model.layout.timedBlocks.map(\.event.id) == ["new"])
    }

    @Test func listsCalendarsByAccount() {
        let model = makeModel(SampleCalendarProvider(events: sample))
        model.refresh()

        #expect(model.calendars.map(\.title) == ["Work", "Friends", "Personal", "Travel"])
        #expect(model.calendars.map(\.account) == ["Google", "iCloud", "iCloud", "iCloud"])
        #expect(!model.isFiltering)
    }

    @Test func hidingACalendarRemovesItsEvents() {
        let model = makeModel(SampleCalendarProvider(events: sample))
        model.refresh()
        let friends = try! #require(model.calendars.first { $0.title == "Friends" })

        model.setVisible(false, for: friends)

        #expect(!model.isVisible(friends))
        #expect(model.isFiltering)
        #expect(!model.layout.timedBlocks.contains { $0.event.calendarID == "friends" })
        #expect(model.layout.timedBlocks.contains { $0.event.calendarID == "work" })

        model.setVisible(true, for: friends)
        #expect(model.layout.timedBlocks.contains { $0.event.calendarID == "friends" })
        #expect(!model.isFiltering)
    }

    @Test func hiddenCalendarsAreRemembered() {
        let defaults = freshDefaults()
        let first = makeModel(SampleCalendarProvider(events: sample), defaults: defaults)
        first.refresh()
        first.setVisible(false, for: try! #require(first.calendars.first { $0.id == "travel" }))

        let second = makeModel(SampleCalendarProvider(events: sample), defaults: defaults)
        second.refresh()

        #expect(second.hiddenCalendarIDs == ["travel"])
        #expect(!second.layout.allDayBars.contains { $0.event.calendarID == "travel" })
    }

    @Test func showAndHideAll() {
        let model = makeModel(SampleCalendarProvider(events: sample))
        model.refresh()

        model.hideAllCalendars()
        #expect(model.layout.timedBlocks.isEmpty && model.layout.allDayBars.isEmpty)
        #expect(model.calendars.allSatisfy { !model.isVisible($0) })

        model.showAllCalendars()
        #expect(model.hiddenCalendarIDs.isEmpty)
        #expect(!model.layout.timedBlocks.isEmpty)
    }

    @Test func selectingAnEventAndTappingItAgain() throws {
        let model = makeModel(SampleCalendarProvider(events: sample))
        model.refresh()
        let book = try #require(model.layout.timedBlocks.first { $0.event.id == "book" }?.event)
        let offsite = try #require(model.layout.allDayBars.first { $0.event.id == "offsite" }?.event)

        model.toggleSelection(of: book)
        #expect(model.selectedEvent == book)

        model.toggleSelection(of: offsite)
        #expect(model.selectedEvent == offsite, "all-day events can be selected too")

        model.toggleSelection(of: offsite)
        #expect(model.selectedEvent == nil)
    }

    @Test func changingWeekClearsTheSelection() throws {
        let model = makeModel(SampleCalendarProvider(events: sample))
        model.refresh()
        model.toggleSelection(of: try #require(model.layout.timedBlocks.first?.event))

        model.showNextWeek()
        model.showPreviousWeek()

        #expect(model.selectedEventID == nil)
    }

    @Test func hidingTheSelectedEventsCalendarHidesThePreview() throws {
        let model = makeModel(SampleCalendarProvider(events: sample))
        model.refresh()
        let book = try #require(model.layout.timedBlocks.first { $0.event.id == "book" }?.event)
        model.toggleSelection(of: book)

        model.setVisible(false, for: try #require(model.calendars.first { $0.id == "friends" }))
        #expect(model.selectedEvent == nil)

        model.showAllCalendars()
        #expect(model.selectedEvent == book, "the selection comes back with its calendar")
    }

    @Test func failingRequestKeepsStateAndShowsError() async {
        let model = WeekModel(provider: FailingProvider(), calendar: calendar, defaults: freshDefaults(), now: { date(9, 12) })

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
    func events(from start: Date, to end: Date) -> [CalendarEvent] { [] }
    func calendars() -> [CalendarInfo] { [] }
    func observeChanges(_ handler: @escaping @MainActor () -> Void) {}
}
