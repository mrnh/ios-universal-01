import Foundation

/// Turns event times into short, readable labels such as "Today, 14:00 – 15:30".
struct CalendarEventFormatter {
    var calendar: Calendar = .current
    var locale: Locale = .current

    private var timeZone: TimeZone { calendar.timeZone }

    /// A word for the day relative to `now` ("Today", "Tomorrow") or a short date ("Fri, 12 Dec").
    func dayLabel(for date: Date, now: Date) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return String(localized: "Today", locale: locale)
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return String(localized: "Tomorrow", locale: locale)
        }
        var style = Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar, timeZone: timeZone)
            .weekday(.abbreviated)
            .day()
            .month(.abbreviated)
        if !calendar.isDate(date, equalTo: now, toGranularity: .year) {
            style = style.year()
        }
        return date.formatted(style)
    }

    /// The time of day, such as "14:00" (or "2:00 PM", depending on the locale).
    func timeLabel(for date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: timeZone))
    }

    /// When the event takes place, in one line.
    func whenLabel(for event: CalendarEvent, now: Date) -> String {
        let startDay = dayLabel(for: event.start, now: now)
        if event.isAllDay {
            // EventKit ends all-day events at midnight after the last day (or a second before it).
            let lastDay = calendar.date(byAdding: .second, value: -1, to: event.end) ?? event.end
            let allDay = String(localized: "All day", locale: locale)
            if calendar.isDate(lastDay, inSameDayAs: event.start) || lastDay < event.start {
                return "\(startDay), \(allDay)"
            }
            return "\(startDay) – \(dayLabel(for: lastDay, now: now)), \(allDay)"
        }
        if calendar.isDate(event.end, inSameDayAs: event.start) {
            return "\(startDay), \(timeLabel(for: event.start)) – \(timeLabel(for: event.end))"
        }
        return "\(startDay), \(timeLabel(for: event.start)) – \(dayLabel(for: event.end, now: now)), \(timeLabel(for: event.end))"
    }

    /// The month (or months) a week falls in, such as "December 2026" or "Dec 2026 – Jan 2027".
    func weekTitle(weekStart: Date) -> String {
        let lastDay = calendar.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        let base = Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar, timeZone: timeZone)
        if calendar.isDate(weekStart, equalTo: lastDay, toGranularity: .month) {
            return weekStart.formatted(base.month(.wide).year())
        }
        if calendar.isDate(weekStart, equalTo: lastDay, toGranularity: .year) {
            return "\(weekStart.formatted(base.month(.abbreviated))) – \(lastDay.formatted(base.month(.abbreviated).year()))"
        }
        return "\(weekStart.formatted(base.month(.abbreviated).year())) – \(lastDay.formatted(base.month(.abbreviated).year()))"
    }

    /// "Week 50", using the user's week numbering.
    func weekNumberLabel(weekStart: Date) -> String {
        let number = calendar.component(.weekOfYear, from: weekStart)
        return String(localized: "Week \(number)", locale: locale)
    }

    /// A short weekday name for a narrow column header, such as "Mon".
    func weekdayLabel(for date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar, timeZone: timeZone).weekday(.abbreviated))
    }
}
