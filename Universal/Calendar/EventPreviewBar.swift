import SwiftUI

/// A small bar under the week grid with the selected event's key facts.
/// Tapping it opens the full details; without a selection it shows a hint.
struct EventPreviewBar: View {
    let event: CalendarEvent?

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
                Text("Tap an event to see its details here.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.height)
                    .accessibilityIdentifier("week.preview.empty")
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
    static let height: CGFloat = 62

    private func content(for event: CalendarEvent) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(event.calendarColor)
                .frame(width: 4)
                .padding(.vertical, 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.displayTitle)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .accessibilityIdentifier("week.preview.title")
                Text(formatter.whenLabel(for: event, now: .now))
                    .font(.caption)
                    .monospacedDigit()
                    .lineLimit(1)
                    .accessibilityIdentifier("week.preview.time")
                if let location = event.location {
                    Label(location, systemImage: "mappin.and.ellipse")
                        .font(.caption)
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

#Preview {
    NavigationStack {
        VStack {
            Spacer()
            EventPreviewBar(event: SampleCalendarProvider.sampleWeek()[5])
            EventPreviewBar(event: nil)
        }
    }
}
