import SwiftUI
import WidgetKit

struct GitHubStreakWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GitHubStreakEntry

    var body: some View {
        switch entry.state {
        case let .loaded(calendar, fetchedAt):
            switch family {
            case .systemMedium: MediumStreakView(entry: entry, calendar: calendar)
            case .systemLarge: LargeStreakView(entry: entry, calendar: calendar, fetchedAt: fetchedAt)
            case .accessoryCircular: CircularStreakView(calendar: calendar)
            case .accessoryRectangular: RectangularStreakView(entry: entry, calendar: calendar)
            case .accessoryInline: InlineStreakView(calendar: calendar)
            default: SmallStreakView(entry: entry, calendar: calendar)
            }
        case let .failed(message):
            if Self.lockScreenFamilies.contains(family) {
                Label("GitHub", systemImage: "wifi.exclamationmark")
                    .accessibilityLabel(message)
            } else {
                failedView(message)
            }
        }
    }

    private static let lockScreenFamilies: [WidgetFamily] = [.accessoryCircular, .accessoryRectangular, .accessoryInline]

    private func failedView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            StreakHeader(login: entry.login, isStale: false)
            Spacer(minLength: 0)
            Image(systemName: "wifi.exclamationmark")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// The login with a small mark, and a hint when the numbers are from an earlier load.
private struct StreakHeader: View {
    let login: String
    let isStale: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .foregroundStyle(.orange)
                .widgetAccentable()
            Text(login)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if isStale {
                Image(systemName: "clock.arrow.circlepath")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Not updated recently")
            }
        }
        .font(.caption.weight(.semibold))
    }
}

/// The current streak as a large number with its unit.
private struct CurrentStreakLabel: View {
    let days: Int
    var size: CGFloat = 44

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(days, format: .number)
                .font(.system(size: size, weight: .bold, design: .rounded))
                .contentTransition(.numericText())
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            Text("day streak")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Current streak: \(days) \(days == 1 ? "day" : "days")")
    }
}

/// A small label and value, such as "Today 5".
private struct StatLine: View {
    let title: LocalizedStringKey
    let value: Int

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer(minLength: 2)
            Text(value, format: .number)
                .fontWeight(.semibold)
                .monospacedDigit()
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
    }
}

private struct SmallStreakView: View {
    let entry: GitHubStreakEntry
    let calendar: ContributionCalendar

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            StreakHeader(login: entry.login, isStale: entry.isStale)
            Spacer(minLength: 0)
            CurrentStreakLabel(days: calendar.currentStreak)
            Spacer(minLength: 4)
            StatLine(title: "Today", value: calendar.todayCount)
            StatLine(title: "Longest", value: calendar.longestStreak)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct MediumStreakView: View {
    let entry: GitHubStreakEntry
    let calendar: ContributionCalendar

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                StreakHeader(login: entry.login, isStale: entry.isStale)
                Spacer(minLength: 0)
                CurrentStreakLabel(days: calendar.currentStreak, size: 40)
                Spacer(minLength: 4)
                StatLine(title: "Today", value: calendar.todayCount)
                StatLine(title: "Longest", value: calendar.longestStreak)
            }
            .frame(width: 104)
            ContributionGrid(weeks: calendar.weeks(), minimumCell: 9, spacing: 2.5)
        }
    }
}

/// Lock Screen, round: the streak in the middle, the flame on top.
private struct CircularStreakView: View {
    let calendar: ContributionCalendar

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: -1) {
                Image(systemName: "flame.fill")
                    .font(.caption)
                    .widgetAccentable()
                Text(calendar.currentStreak, format: .number)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text("days")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Current streak: \(calendar.currentStreak) days")
    }
}

/// Lock Screen, wide: streak on the first line, today and longest below.
private struct RectangularStreakView: View {
    let entry: GitHubStreakEntry
    let calendar: ContributionCalendar

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .widgetAccentable()
                Text("\(calendar.currentStreak) day streak")
                    .fontWeight(.semibold)
            }
            .font(.headline)
            Text("Today \(calendar.todayCount) · Longest \(calendar.longestStreak)")
                .font(.caption)
            Text(entry.login)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Lock Screen, one line above the clock.
private struct InlineStreakView: View {
    let calendar: ContributionCalendar

    var body: some View {
        Label("\(calendar.currentStreak) day streak · \(calendar.todayCount) today", systemImage: "flame.fill")
    }
}

private struct LargeStreakView: View {
    let entry: GitHubStreakEntry
    let calendar: ContributionCalendar
    let fetchedAt: Date

    var body: some View {
        // The year as two strips of half a year, older one on top, so the cells stay readable.
        let weeks = Array(calendar.weeks().suffix(52))
        let half = weeks.count / 2
        VStack(alignment: .leading, spacing: 10) {
            StreakHeader(login: entry.login, isStale: entry.isStale)
            HStack(alignment: .bottom, spacing: 20) {
                CurrentStreakLabel(days: calendar.currentStreak, size: 52)
                VStack(spacing: 3) {
                    StatLine(title: "Today", value: calendar.todayCount)
                    StatLine(title: "Longest streak", value: calendar.longestStreak)
                    StatLine(title: "Last year", value: calendar.total)
                }
                .padding(.bottom, 2)
            }
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                ContributionGrid(weeks: Array(weeks.prefix(half)), minimumCell: 3, spacing: 2)
                ContributionGrid(weeks: Array(weeks.suffix(from: half)), minimumCell: 3, spacing: 2)
            }
            .frame(height: 182)
            HStack(spacing: 3) {
                Text("Less")
                ForEach(0..<5, id: \.self) { level in
                    ContributionCell(level: level)
                        .frame(width: 9, height: 9)
                }
                Text("More")
                Spacer(minLength: 8)
                Text("Updated \(fetchedAt, style: .relative) ago")
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// GitHub's grid: one column per week, Sunday at the top, newest week on the right.
/// It shows as many of the latest weeks as fit with cells of at least `minimumCell` points.
struct ContributionGrid: View {
    let weeks: [[ContributionDay?]]
    let minimumCell: CGFloat
    let spacing: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let fitting = max(1, Int((size.width + spacing) / (minimumCell + spacing)))
            let shown = Array(weeks.suffix(fitting))
            let columns = CGFloat(max(shown.count, 1))
            let cell = max(1, min(
                (size.width - spacing * (columns - 1)) / columns,
                (size.height - spacing * 6) / 7
            ))
            HStack(alignment: .top, spacing: spacing) {
                ForEach(shown.indices, id: \.self) { column in
                    VStack(spacing: spacing) {
                        ForEach(0..<7, id: \.self) { row in
                            if let day = shown[column][row] {
                                ContributionCell(level: day.level)
                                    .frame(width: cell, height: cell)
                            } else {
                                Color.clear.frame(width: cell, height: cell)
                            }
                        }
                    }
                }
            }
            .frame(width: size.width, height: size.height, alignment: .trailing)
        }
        .accessibilityHidden(true)
    }
}

/// One day in the grid, shaded like GitHub's calendar.
struct ContributionCell: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetRenderingMode) private var renderingMode
    let level: Int

    var body: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(fill)
    }

    private var fill: Color {
        let level = min(max(level, 0), 4)
        // Tinted and clear home screens recolor everything, so use brightness steps instead.
        guard renderingMode == .fullColor else {
            return Color.primary.opacity([0.12, 0.35, 0.55, 0.78, 1][level])
        }
        let light = [0xEBEDF0, 0x9BE9A8, 0x40C463, 0x30A14E, 0x216E39]
        let dark = [0x2D333B, 0x0E4429, 0x006D32, 0x26A641, 0x39D353]
        return Color(hex: colorScheme == .dark ? dark[level] : light[level])
    }
}

private extension Color {
    init(hex: Int) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
