import Foundation
import Testing
@testable import Universal

/// Covers reading GitHub's contribution calendar page and the streak numbers the widget shows.
struct GitHubContributionsTests {
    private func day(_ date: String, _ count: Int) -> ContributionDay {
        ContributionDay(date: date, count: count, level: count == 0 ? 0 : 2)
    }

    private func calendar(_ counts: [Int], startingOn start: String = "2026-11-01") -> ContributionCalendar {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        let first = formatter.date(from: start)!
        return ContributionCalendar(days: counts.enumerated().map { offset, count in
            day(formatter.string(from: first.addingTimeInterval(Double(offset) * 86_400)), count)
        })
    }

    // MARK: Parsing

    private let sampleHTML = """
    <table><tbody><tr>
    <td tabindex="0" data-ix="0" style="width: 11px" data-date="2026-12-06" id="contribution-day-component-0-0" data-level="0" role="gridcell" class="ContributionCalendar-day"></td>
    <td data-level="3" id="contribution-day-component-1-0" data-date="2026-12-07" class="ContributionCalendar-day"></td>
    <td tabindex="0" data-date="2026-12-08" id="contribution-day-component-2-0" data-level="4" class="ContributionCalendar-day"></td>
    <td class="ContributionCalendar-label">Mon</td>
    </tr></tbody></table>
    <tool-tip id="tooltip-a" for="contribution-day-component-0-0" popover="manual" class="sr-only">No contributions on December 6th.</tool-tip>
    <tool-tip id="tooltip-b" for="contribution-day-component-1-0" popover="manual" class="sr-only">1 contribution on December 7th.</tool-tip>
    <tool-tip for="contribution-day-component-2-0" id="tooltip-c" class="sr-only">1,204 contributions on December 8th.</tool-tip>
    """

    @Test func parsesDaysCountsAndLevels() throws {
        let calendar = try ContributionCalendarParser.parse(sampleHTML)
        #expect(calendar.days == [
            ContributionDay(date: "2026-12-06", count: 0, level: 0),
            ContributionDay(date: "2026-12-07", count: 1, level: 3),
            ContributionDay(date: "2026-12-08", count: 1204, level: 4),
        ])
    }

    @Test func pageWithoutCalendarFails() {
        #expect(throws: ContributionCalendarParser.ParseError.noDays) {
            try ContributionCalendarParser.parse("<html><body>Not Found</body></html>")
        }
    }

    @Test func missingTooltipFallsBackToLevel() throws {
        let html = #"<td data-date="2026-12-01" id="d1" data-level="2"></td><td data-date="2026-12-02" id="d2" data-level="0"></td>"#
        let calendar = try ContributionCalendarParser.parse(html)
        #expect(calendar.days.map(\.count) == [1, 0])
    }

    @Test(arguments: [
        ("No contributions on May 2nd.", 0),
        ("1 contribution on May 2nd.", 1),
        ("23 contributions on November 21st.", 23),
        ("1,234 contributions on May 2nd.", 1234),
    ])
    func readsTooltipCounts(text: String, expected: Int) {
        #expect(ContributionCalendarParser.count(inTooltip: text) == expected)
    }

    // MARK: Streaks

    @Test func currentStreakCountsBackFromToday() {
        #expect(calendar([3, 0, 1, 2, 5]).currentStreak == 3)
    }

    @Test func noContributionsYetTodayKeepsYesterdaysStreak() {
        #expect(calendar([0, 4, 1, 0]).currentStreak == 2)
    }

    @Test func twoEmptyDaysEndTheStreak() {
        #expect(calendar([4, 1, 0, 0]).currentStreak == 0)
    }

    @Test func longestStreakFindsTheLongestRun() {
        #expect(calendar([1, 1, 0, 1, 1, 1, 1, 0, 2]).longestStreak == 4)
        #expect(calendar([0, 0, 0]).longestStreak == 0)
    }

    @Test func todayAndTotal() {
        let calendar = calendar([2, 0, 7, 5])
        #expect(calendar.todayCount == 5)
        #expect(calendar.total == 14)
    }

    @Test func emptyCalendarHasZeroes() {
        let calendar = ContributionCalendar(days: [])
        #expect(calendar.currentStreak == 0)
        #expect(calendar.longestStreak == 0)
        #expect(calendar.todayCount == 0)
        #expect(calendar.weeks().isEmpty)
    }

    @Test func daysAreSortedOldestFirst() {
        let calendar = ContributionCalendar(days: [day("2026-12-02", 1), day("2026-12-01", 0)])
        #expect(calendar.days.map(\.date) == ["2026-12-01", "2026-12-02"])
    }

    // MARK: Weeks

    @Test func weeksStartOnSundayAndArePadded() {
        // 2026-12-02 is a Wednesday; 2026-12-06 is a Sunday.
        let calendar = calendar([1, 2, 3, 4, 5, 6], startingOn: "2026-12-02")
        let weeks = calendar.weeks()
        #expect(weeks.count == 2)
        #expect(weeks.allSatisfy { $0.count == 7 })
        #expect(weeks[0].prefix(3).allSatisfy { $0 == nil })
        #expect(weeks[0][3]?.date == "2026-12-02")
        #expect(weeks[1][0]?.date == "2026-12-06")
        #expect(weeks[1][1]?.date == "2026-12-07")
        #expect(weeks[1].suffix(5).allSatisfy { $0 == nil })
    }

    // MARK: Logins

    @Test(arguments: ["mrnh", "a", "octo-cat", "A1-b2-C3", String(repeating: "x", count: 39)])
    func acceptsValidLogins(login: String) {
        #expect(GitHubContributionsClient.isValidLogin(login))
    }

    @Test(arguments: ["", "-lead", "trail-", "dou--ble", "has space", "slash/es", "ünï", String(repeating: "x", count: 40)])
    func rejectsInvalidLogins(login: String) {
        #expect(!GitHubContributionsClient.isValidLogin(login))
        #expect(GitHubContributionsClient.contributionsURL(for: login) == nil)
    }

    @Test func buildsContributionsURL() {
        #expect(GitHubContributionsClient.contributionsURL(for: "mrnh")?.absoluteString
            == "https://github.com/users/mrnh/contributions")
    }

    @Test func normalizesTypedLogin() {
        #expect(GitHubContributionsClient.normalizedLogin("  @mrnh \n") == "mrnh")
    }
}
