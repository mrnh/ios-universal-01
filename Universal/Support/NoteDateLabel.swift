import Foundation

/// Short date text for the note list, as known from Mail or Notes:
/// a time for today, "Yesterday", a weekday within the last week, a date otherwise.
enum NoteDateLabel {
    static func text(
        for date: Date,
        now: Date = .now,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String {
        var calendar = calendar
        calendar.locale = locale
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: date),
            to: calendar.startOfDay(for: now)
        ).day ?? 0

        func formatted(_ style: Date.FormatStyle) -> String {
            var style = style
            style.calendar = calendar
            style.timeZone = calendar.timeZone
            return date.formatted(style.locale(locale))
        }

        switch days {
        case ...0:
            // Today, or a date in the future (for example after a clock change).
            return days == 0
                ? formatted(Date.FormatStyle(date: .omitted, time: .shortened))
                : formatted(Date.FormatStyle(date: .numeric, time: .omitted))
        case 1:
            return String(localized: "Yesterday", locale: locale)
        case 2...6:
            return formatted(Date.FormatStyle().weekday(.wide))
        default:
            return formatted(Date.FormatStyle(date: .numeric, time: .omitted))
        }
    }
}
