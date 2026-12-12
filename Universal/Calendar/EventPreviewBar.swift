import SwiftUI

/// A small bar under the week grid with the selected event's key facts.
/// Tapping it opens the full details; without a selection it shows the month and week number.
struct EventPreviewBar<Controls: View>: View {
    let event: CalendarEvent?
    var weekTitle: String = ""
    var weekNumber: String = ""
    /// Small buttons at the right end of the bar, shown only while no event is selected.
    @ViewBuilder var controls: () -> Controls

    private let formatter = CalendarEventFormatter()

    var body: some View {
        Group {
            if let event {
                NavigationLink(value: event) {
                    content(for: event)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("week.preview")
                .accessibilityHint(String(localized: "Shows all details"))
            } else {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(weekTitle)
                            .font(.headline)
                            .accessibilityIdentifier("week.preview.month")
                        Text(weekNumber)
                            .font(.subheadline)
                            .accessibilityIdentifier("week.preview.weekNumber")
                    }
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .contentTransition(.numericText())
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("week.preview.empty")
                    Spacer(minLength: 0)
                    controls()
                }
                .padding(.leading, 16)
                .padding(.trailing, 12)
                .frame(maxWidth: .infinity)
                .frame(height: Self.height)
            }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16).strokeBorder(.separator, lineWidth: 0.5)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
        .animation(.snappy(duration: 0.2), value: event?.id)
    }

    /// Fixed height, so the grid above does not jump when an event is selected.
    static var height: CGFloat { 80 }

    private func content(for event: CalendarEvent) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(event.calendarColor)
                .frame(width: 4)
                .padding(.vertical, 10)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.displayTitle)
                    .font(.headline)
                    .lineLimit(1)
                    .accessibilityIdentifier("week.preview.title")
                Text(formatter.whenLabel(for: event, now: .now))
                    .font(.subheadline)
                    .monospacedDigit()
                    .lineLimit(1)
                    .accessibilityIdentifier("week.preview.time")
                if let location = event.location {
                    Label(location, systemImage: "mappin.and.ellipse")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .accessibilityIdentifier("week.preview.location")
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.leading, 10)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.height)
        .contentShape(Rectangle())
    }
}

extension EventPreviewBar where Controls == EmptyView {
    init(event: CalendarEvent?, weekTitle: String = "", weekNumber: String = "") {
        self.init(event: event, weekTitle: weekTitle, weekNumber: weekNumber) { EmptyView() }
    }
}

#Preview {
    NavigationStack {
        VStack {
            Spacer()
            EventPreviewBar(event: SampleCalendarProvider.sampleWeek()[5])
            EventPreviewBar(event: nil, weekTitle: "December 2026", weekNumber: "Week 51")
        }
    }
}
