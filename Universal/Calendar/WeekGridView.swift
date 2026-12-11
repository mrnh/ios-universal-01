import SwiftUI

/// A timetable of one week: seven narrow day columns side by side and an hour scale on the left.
/// Everything fits on one screen: the hour range shrinks to the screen height instead of scrolling.
struct WeekGridView: View {
    let layout: WeekLayout
    var selectedEventID: String?
    var onSelect: (CalendarEvent) -> Void = { _ in }
    /// A tap on empty space in the grid.
    var onDeselect: () -> Void = {}
    var onNextWeek: () -> Void = {}
    var onPreviousWeek: () -> Void = {}

    private let formatter = CalendarEventFormatter()
    private let calendar = Calendar.current

    // Sizes tuned for a 375–440 pt wide iPhone screen.
    private let gutterWidth: CGFloat = 24
    private let headerHeight: CGFloat = 38
    private let allDayRowHeight: CGFloat = 17
    private let maxAllDayRows = 3

    var body: some View {
        TimelineView(.everyMinute) { context in
            GeometryReader { proxy in
                let columnWidth = (proxy.size.width - gutterWidth) / CGFloat(max(layout.days.count, 1))
                VStack(spacing: 0) {
                    header(columnWidth: columnWidth, now: context.date)
                    if layout.allDayRowCount > 0 {
                        allDayRow(columnWidth: columnWidth)
                        Divider()
                    }
                    timeline(columnWidth: columnWidth, now: context.date)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onDeselect() }
        .simultaneousGesture(
            DragGesture(minimumDistance: 24).onEnded { value in
                let dx = value.translation.width
                guard abs(dx) > 60, abs(dx) > abs(value.translation.height) * 1.5 else { return }
                if dx < 0 { onNextWeek() } else { onPreviousWeek() }
            }
        )
    }

    // MARK: Header

    private func header(columnWidth: CGFloat, now: Date) -> some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: gutterWidth, height: headerHeight)
            ForEach(Array(layout.days.enumerated()), id: \.offset) { _, day in
                let isToday = calendar.isDate(day, inSameDayAs: now)
                VStack(spacing: 2) {
                    Text(formatter.weekdayLabel(for: day))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(isToday ? Color.accentColor : .secondary)
                    Text(day.formatted(.dateTime.day()))
                        .font(.system(size: 14, weight: isToday ? .bold : .medium))
                        .foregroundStyle(isToday ? Color.white : .primary)
                        .frame(width: 24, height: 24)
                        .background {
                            if isToday { Circle().fill(Color.accentColor) }
                        }
                }
                .frame(width: columnWidth, height: headerHeight)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
                .accessibilityAddTraits(isToday ? .isSelected : [])
            }
        }
    }

    // MARK: All-day row

    private func allDayRow(columnWidth: CGFloat) -> some View {
        let needed = layout.allDayRowCount
        // With more rows than fit, the last visible row holds "+n" counts instead.
        let barRows = needed > maxAllDayRows ? maxAllDayRows - 1 : needed
        let rows = min(needed, maxAllDayRows)
        return ZStack(alignment: .topLeading) {
            Image(systemName: "sun.max")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .frame(width: gutterWidth, height: allDayRowHeight)
                .accessibilityHidden(true)
            ForEach(layout.allDayBars.filter { $0.row < barRows }) { bar in
                Button { onSelect(bar.event) } label: {
                    AllDayChip(bar: bar, isSelected: bar.event.id == selectedEventID)
                }
                .buttonStyle(.plain)
                .frame(width: CGFloat(bar.lastDay - bar.firstDay + 1) * columnWidth - 2, height: allDayRowHeight - 2)
                .offset(x: gutterWidth + CGFloat(bar.firstDay) * columnWidth + 1, y: CGFloat(bar.row) * allDayRowHeight + 1)
                .accessibilityIdentifier("week.allDay.\(bar.event.id)")
                .accessibilityAddTraits(bar.event.id == selectedEventID ? .isSelected : [])
            }
            if needed > maxAllDayRows {
                ForEach(0..<layout.days.count, id: \.self) { day in
                    let hidden = layout.hiddenAllDayCount(day: day, rowLimit: barRows)
                    if hidden > 0 {
                        Text("+\(hidden)")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: columnWidth, height: allDayRowHeight)
                            .offset(x: gutterWidth + CGFloat(day) * columnWidth, y: CGFloat(barRows) * allDayRowHeight)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: CGFloat(rows) * allDayRowHeight, alignment: .topLeading)
        .padding(.vertical, 2)
    }

    // MARK: Timeline

    private func timeline(columnWidth: CGFloat, now: Date) -> some View {
        let hours = layout.visibleHours
        return GeometryReader { proxy in
            let hourHeight = proxy.size.height / CGFloat(max(hours.count, 1))
            let firstMinute = Double(hours.lowerBound * 60)
            ZStack(alignment: .topLeading) {
                // Weekend shading and day separators.
                ForEach(Array(layout.days.enumerated()), id: \.offset) { index, day in
                    Rectangle()
                        .fill(calendar.isDateInWeekend(day) ? Color.secondary.opacity(0.07) : Color.clear)
                        .overlay(alignment: .leading) {
                            Rectangle().fill(Color.secondary.opacity(0.2)).frame(width: 0.5)
                        }
                        .frame(width: columnWidth, height: proxy.size.height)
                        .offset(x: gutterWidth + CGFloat(index) * columnWidth)
                }

                // Hour lines and labels (every second label when hours get tight).
                let labelStep = hourHeight < 18 ? 2 : 1
                ForEach(Array(hours), id: \.self) { hour in
                    let y = CGFloat(hour - hours.lowerBound) * hourHeight
                    Rectangle()
                        .fill(Color.secondary.opacity(0.2))
                        .frame(width: proxy.size.width - gutterWidth, height: 0.5)
                        .offset(x: gutterWidth, y: y)
                    Text(hour % labelStep == 0 ? String(hour) : "")
                        .font(.system(size: 9, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: gutterWidth - 4, alignment: .trailing)
                        .offset(y: max(y - 5, 0))
                        .accessibilityHidden(true)
                }

                // Events.
                ForEach(layout.timedBlocks) { block in
                    let laneWidth = columnWidth / CGFloat(block.laneCount)
                    let top = CGFloat((block.startMinute - firstMinute) / 60) * hourHeight
                    let height = CGFloat((block.endMinute - block.startMinute) / 60) * hourHeight
                    let isSelected = block.event.id == selectedEventID
                    Button { onSelect(block.event) } label: {
                        TimedEventBlock(block: block, height: height, width: laneWidth, isSelected: isSelected)
                    }
                    .buttonStyle(.plain)
                    .frame(width: max(laneWidth - 1.5, 4), height: max(height - 1, 6))
                    .offset(x: gutterWidth + CGFloat(block.dayIndex) * columnWidth + CGFloat(block.lane) * laneWidth + 1,
                            y: top + 0.5)
                    .zIndex(isSelected ? 1 : 0)
                    .accessibilityIdentifier("week.event.\(block.id)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }

                // Current time.
                if let today = layout.dayIndex(of: now) {
                    let minutes = now.timeIntervalSince(layout.days[today]) / 60
                    if minutes >= firstMinute && minutes <= Double(hours.upperBound * 60) {
                        let y = CGFloat((minutes - firstMinute) / 60) * hourHeight
                        HStack(spacing: 0) {
                            Circle().fill(.red).frame(width: 6, height: 6)
                            Rectangle().fill(.red).frame(height: 1.5)
                        }
                        .frame(width: columnWidth + 3)
                        .offset(x: gutterWidth + CGFloat(today) * columnWidth - 3, y: y - 3)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 4)
    }
}

/// One timed event in a day column: a tinted block with a coloured edge, the title and, if room, the time.
private struct TimedEventBlock: View {
    let block: WeekLayout.TimedBlock
    let height: CGFloat
    let width: CGFloat
    var isSelected = false

    var body: some View {
        let color = block.event.calendarColor
        VStack(alignment: .leading, spacing: 0) {
            if height >= 28 && width >= 34 && !block.continuesFromPreviousDay {
                Text(block.event.start.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 8, weight: .medium).monospacedDigit())
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
            }
            Text(block.event.displayTitle)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .lineLimit(nil)
                .minimumScaleFactor(0.7)
        }
        .padding(.leading, 3.5)
        .padding(.trailing, 1)
        .padding(.top, 1.5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(isSelected ? color : color.opacity(0.22), in: RoundedRectangle(cornerRadius: 3))
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3)
                .fill(color)
                .frame(width: 2)
        }
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 3).strokeBorder(.background, lineWidth: 1)
            }
        }
        .shadow(color: isSelected ? color.opacity(0.6) : .clear, radius: 4, y: 1)
        .scaleEffect(isSelected ? 1.04 : 1)
        .animation(.snappy(duration: 0.2), value: isSelected)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(block.event.displayTitle), \(CalendarEventFormatter().whenLabel(for: block.event, now: .now)), \(block.event.calendarName)")
    }
}

/// One all-day event as a bar across the days it covers. A square end means it goes on in the next or previous week.
private struct AllDayChip: View {
    let bar: WeekLayout.AllDayBar
    var isSelected = false

    var body: some View {
        let start: CGFloat = bar.continuesFromPreviousWeek ? 0 : 3
        let end: CGFloat = bar.continuesToNextWeek ? 0 : 3
        Text(bar.event.displayTitle)
            .font(.system(size: 9, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(.white)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                UnevenRoundedRectangle(topLeadingRadius: start, bottomLeadingRadius: start,
                                       bottomTrailingRadius: end, topTrailingRadius: end)
                    .fill(bar.event.calendarColor.opacity(isSelected ? 1 : 0.85))
            )
            .overlay {
                if isSelected {
                    UnevenRoundedRectangle(topLeadingRadius: start, bottomLeadingRadius: start,
                                           bottomTrailingRadius: end, topTrailingRadius: end)
                        .strokeBorder(.primary.opacity(0.7), lineWidth: 1.5)
                }
            }
            .shadow(color: isSelected ? bar.event.calendarColor.opacity(0.6) : .clear, radius: 4, y: 1)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(bar.event.displayTitle), \(String(localized: "All day")), \(bar.event.calendarName)")
    }
}

#Preview {
    NavigationStack {
        WeekGridView(layout: WeekLayout(weekStart: Calendar.current.startOfWeek(for: .now),
                                        events: SampleCalendarProvider.sampleWeek()))
            .navigationDestination(for: CalendarEvent.self) { CalendarEventDetailView(event: $0) }
    }
}
