import Foundation

/// Where each event goes in a seven-day week grid. Pure value logic, so it can be tested without UI.
struct WeekLayout: Equatable {
    /// An event (or the part of it on one day) placed in a day column of the timeline.
    struct TimedBlock: Identifiable, Equatable {
        var event: CalendarEvent
        /// 0 = first day of the week.
        var dayIndex: Int
        /// Minutes after midnight, 0...1440.
        var startMinute: Double
        var endMinute: Double
        /// Overlapping events share a column side by side: this block's slot and the number of slots.
        var lane: Int
        var laneCount: Int
        /// Whether the event started on an earlier day or goes on to a later one.
        var continuesFromPreviousDay: Bool
        var continuesToNextDay: Bool

        var id: String { "\(event.id)-\(dayIndex)" }
    }

    /// The first moment of each of the seven days.
    let days: [Date]
    /// An all-day event (or a timed one covering whole days) as a bar across the days it covers.
    struct AllDayBar: Identifiable, Equatable {
        var event: CalendarEvent
        var firstDay: Int
        var lastDay: Int
        /// Row in the all-day area; bars never share a row on the same day.
        var row: Int
        /// Whether the event goes on before or after this week.
        var continuesFromPreviousWeek: Bool
        var continuesToNextWeek: Bool

        var id: String { event.id }
    }

    /// All-day events (and timed ones lasting a full day or more) for each day, in display order.
    let allDayEvents: [[CalendarEvent]]
    let allDayBars: [AllDayBar]
    /// Blocks already cut to `visibleHours`.
    let timedBlocks: [TimedBlock]
    /// The hours the timeline shows, so the whole week fits on one screen without scrolling:
    /// the default working hours, widened to whole hours around every timed event.
    /// The night parts of events crossing midnight do not widen it; they are cut at the edge.
    let visibleHours: Range<Int>

    /// Blocks shorter than this still get this much height, so they stay tappable and readable.
    static let minimumBlockMinutes: Double = 20

    init(weekStart: Date, events: [CalendarEvent], calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: weekStart)
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        self.days = days

        var allDay = Array(repeating: [CalendarEvent](), count: days.count)
        var segmentsPerDay = Array(repeating: [TimedBlock](), count: days.count)

        for event in events.sorted(by: Self.displayOrder) {
            for (index, dayStart) in days.enumerated() {
                guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { continue }
                // Overlap test; a zero-length event at a day's start still belongs to that day.
                let overlaps = event.start < dayEnd && (event.end > dayStart || (event.start == event.end && event.start >= dayStart))
                guard overlaps else { continue }

                if event.isAllDay || (event.start <= dayStart && event.end >= dayEnd) {
                    allDay[index].append(event)
                    continue
                }
                let segmentStart = max(event.start, dayStart)
                let segmentEnd = min(event.end, dayEnd)
                let startMinute = segmentStart.timeIntervalSince(dayStart) / 60
                let dayLength = dayEnd.timeIntervalSince(dayStart) / 60
                var endMinute = segmentEnd.timeIntervalSince(dayStart) / 60
                endMinute = min(max(endMinute, startMinute + Self.minimumBlockMinutes), dayLength)
                segmentsPerDay[index].append(TimedBlock(
                    event: event, dayIndex: index,
                    startMinute: min(startMinute, dayLength - Self.minimumBlockMinutes), endMinute: endMinute,
                    lane: 0, laneCount: 1,
                    continuesFromPreviousDay: event.start < dayStart,
                    continuesToNextDay: event.end > dayEnd
                ))
            }
        }

        allDayEvents = allDay
        let weekEnd = days.last.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) } ?? start
        allDayBars = Self.packAllDayBars(allDay, weekStart: start, weekEnd: weekEnd)
        // Fit the hours first, then cut blocks to them, so lanes reflect what is actually drawn.
        let hours = Self.visibleHours(for: segmentsPerDay.flatMap { $0 })
        visibleHours = hours
        let first = Double(hours.lowerBound * 60)
        let last = Double(hours.upperBound * 60)
        timedBlocks = segmentsPerDay
            .map { blocks in
                blocks.map { block in
                    var block = block
                    let range = Self.clamp(block, from: first, to: last)
                    block.startMinute = range.lowerBound
                    block.endMinute = range.upperBound
                    return block
                }
            }
            .flatMap(Self.assignLanes)
    }

    /// The hours shown when the week has no earlier or later events.
    static let defaultHours = 8..<20

    private static func visibleHours(for blocks: [TimedBlock]) -> Range<Int> {
        var first = Self.defaultHours.lowerBound
        var last = Self.defaultHours.upperBound
        for block in blocks {
            let start = block.continuesFromPreviousDay ? nil : block.startMinute
            let end = block.continuesToNextDay ? (start.map { $0 + 60 }) : block.endMinute
            if let start { first = min(first, Int((start / 60).rounded(.down))) }
            if let end { last = max(last, Int((end / 60).rounded(.up))) }
        }
        return max(first, 0)..<min(last, 24)
    }

    /// The part of `block` (in minutes after midnight) to draw inside `first...last`,
    /// keeping at least the minimum height at the nearest edge when it lies outside.
    static func clamp(_ block: TimedBlock, from first: Double, to last: Double) -> ClosedRange<Double> {
        var start = max(block.startMinute, first)
        var end = min(block.endMinute, last)
        if end - start < minimumBlockMinutes {
            if block.startMinute >= last || start + minimumBlockMinutes > last {
                end = last
                start = max(first, last - minimumBlockMinutes)
            } else {
                end = min(last, start + minimumBlockMinutes)
            }
        }
        return start...end
    }

    /// Index of the day that contains `date`, if it is in this week.
    func dayIndex(of date: Date, calendar: Calendar = .current) -> Int? {
        days.firstIndex { calendar.isDate($0, inSameDayAs: date) }
    }

    /// Number of all-day rows needed so no bars overlap.
    var allDayRowCount: Int { (allDayBars.map(\.row).max() ?? -1) + 1 }

    /// Bars in rows at or past `rowLimit` that cover `day`; shown as "+n" there.
    func hiddenAllDayCount(day: Int, rowLimit: Int) -> Int {
        allDayBars.filter { $0.row >= rowLimit && $0.firstDay <= day && day <= $0.lastDay }.count
    }

    /// Turns each day's all-day events into bars spanning consecutive days, longest first,
    /// each in the lowest row that is free on all of its days.
    private static func packAllDayBars(_ perDay: [[CalendarEvent]], weekStart: Date, weekEnd: Date) -> [AllDayBar] {
        var spans: [String: (event: CalendarEvent, first: Int, last: Int)] = [:]
        var order: [String] = []
        for (day, events) in perDay.enumerated() {
            for event in events {
                if let span = spans[event.id] {
                    spans[event.id] = (span.event, span.first, day)
                } else {
                    spans[event.id] = (event, day, day)
                    order.append(event.id)
                }
            }
        }
        let sorted = order.compactMap { spans[$0] }.sorted { lhs, rhs in
            if lhs.first != rhs.first { return lhs.first < rhs.first }
            if (lhs.last - lhs.first) != (rhs.last - rhs.first) { return (lhs.last - lhs.first) > (rhs.last - rhs.first) }
            return lhs.event.id < rhs.event.id
        }
        var occupied: [[Bool]] = []  // [row][day]
        var bars: [AllDayBar] = []
        for span in sorted {
            var row = 0
            while row < occupied.count && (span.first...span.last).contains(where: { occupied[row][$0] }) {
                row += 1
            }
            if row == occupied.count { occupied.append(Array(repeating: false, count: perDay.count)) }
            for day in span.first...span.last { occupied[row][day] = true }
            bars.append(AllDayBar(
                event: span.event, firstDay: span.first, lastDay: span.last, row: row,
                continuesFromPreviousWeek: span.event.start < weekStart,
                continuesToNextWeek: span.event.end > weekEnd
            ))
        }
        return bars
    }

    private static func displayOrder(_ lhs: CalendarEvent, _ rhs: CalendarEvent) -> Bool {
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        if lhs.end != rhs.end { return lhs.end > rhs.end }  // longer first
        return lhs.id < rhs.id
    }

    /// Puts overlapping blocks of one day side by side. Each group of blocks that overlap
    /// one another (directly or through a chain) shares the same number of lanes.
    private static func assignLanes(_ blocks: [TimedBlock]) -> [TimedBlock] {
        let sorted = blocks.sorted {
            $0.startMinute != $1.startMinute ? $0.startMinute < $1.startMinute : $0.endMinute > $1.endMinute
        }
        var result: [TimedBlock] = []
        var group: [TimedBlock] = []
        var laneEnds: [Double] = []
        var groupEnd = -Double.infinity

        func closeGroup() {
            let count = max(laneEnds.count, 1)
            result += group.map { block in
                var block = block
                block.laneCount = count
                return block
            }
            group = []
            laneEnds = []
        }

        for var block in sorted {
            if block.startMinute >= groupEnd { closeGroup() }
            if let free = laneEnds.firstIndex(where: { $0 <= block.startMinute }) {
                block.lane = free
                laneEnds[free] = block.endMinute
            } else {
                block.lane = laneEnds.count
                laneEnds.append(block.endMinute)
            }
            group.append(block)
            groupEnd = max(groupEnd, block.endMinute)
        }
        closeGroup()
        return result
    }
}

extension Calendar {
    /// The first day of the week containing `date`, following the user's region (Monday in Germany).
    func startOfWeek(for date: Date) -> Date {
        dateInterval(of: .weekOfYear, for: date)?.start ?? startOfDay(for: date)
    }
}
