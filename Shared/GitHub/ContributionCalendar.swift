import Foundation

/// One day of a GitHub contribution calendar.
struct ContributionDay: Codable, Hashable, Sendable {
    /// The calendar day, as GitHub writes it: `yyyy-MM-dd`.
    let date: String
    /// How many contributions GitHub counted on this day.
    let count: Int
    /// GitHub's shade for the day, from 0 (none) to 4 (most).
    let level: Int
}

/// A user's contributions for the last year, oldest day first,
/// with the streak numbers the widget shows.
struct ContributionCalendar: Codable, Hashable, Sendable {
    let days: [ContributionDay]

    init(days: [ContributionDay]) {
        self.days = days.sorted { $0.date < $1.date }
    }

    /// Contributions on the newest day in the calendar, which is today on GitHub's clock.
    var todayCount: Int { days.last?.count ?? 0 }

    /// All contributions in the calendar.
    var total: Int { days.reduce(0) { $0 + $1.count } }

    /// Consecutive days with contributions, counting back from today.
    /// A day without contributions yet today does not break the streak,
    /// as on GitHub: it still counts from yesterday.
    var currentStreak: Int {
        var remaining = days[...]
        if remaining.last?.count == 0 { remaining = remaining.dropLast() }
        return remaining.reversed().prefix { $0.count > 0 }.count
    }

    /// The longest run of days with contributions in the calendar.
    /// It can only see the last year, because that is all GitHub's page shows.
    var longestStreak: Int {
        var longest = 0
        var run = 0
        for day in days {
            run = day.count > 0 ? run + 1 : 0
            longest = max(longest, run)
        }
        return longest
    }

    /// The days grouped into weeks, Sunday first, as GitHub draws them.
    /// The first week can start late and the last one can end early.
    func weeks() -> [[ContributionDay?]] {
        var weeks: [[ContributionDay?]] = []
        var week: [ContributionDay?] = []
        for day in days {
            let weekday = Self.weekday(of: day.date) ?? week.count
            if weekday == 0, !week.isEmpty {
                weeks.append(week)
                week = []
            }
            if week.isEmpty, weekday > 0 {
                week = Array(repeating: nil, count: weekday)
            }
            week.append(day)
        }
        if !week.isEmpty {
            week += Array(repeating: nil, count: 7 - week.count)
            weeks.append(week)
        }
        return weeks
    }

    /// 0 for Sunday up to 6 for Saturday.
    private static func weekday(of date: String) -> Int? {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let components = DateComponents(year: parts[0], month: parts[1], day: parts[2])
        guard let day = calendar.date(from: components) else { return nil }
        return calendar.component(.weekday, from: day) - 1
    }
}
