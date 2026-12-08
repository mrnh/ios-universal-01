import Foundation
import Testing
@testable import Universal

struct NoteDateLabelTests {
    private let locale = Locale(identifier: "en_US")
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }

    /// Wednesday, 9 December 2026, 15:30 in Berlin.
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 15, minute: 30))!
    }

    private func label(daysAgo: Int, hour: Int = 9) -> String {
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: now)!
        let date = calendar.date(bySettingHour: hour, minute: 5, second: 0, of: day)!
        return NoteDateLabel.text(for: date, now: now, calendar: calendar, locale: locale)
    }

    @Test func todayShowsTime() {
        // Formatters put a narrow no-break space before "AM".
        #expect(label(daysAgo: 0).replacingOccurrences(of: "\u{202F}", with: " ") == "9:05 AM")
    }

    @Test func yesterdayShowsWord() {
        #expect(label(daysAgo: 1, hour: 23) == "Yesterday")
    }

    @Test func lastWeekShowsWeekday() {
        #expect(label(daysAgo: 2) == "Monday")
        #expect(label(daysAgo: 6) == "Thursday")
    }

    @Test func olderShowsDate() {
        #expect(label(daysAgo: 7) == "12/2/2026")
    }

    @Test func futureShowsDate() {
        #expect(label(daysAgo: -1) == "12/10/2026")
    }
}
