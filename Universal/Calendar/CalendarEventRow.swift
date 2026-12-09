import SwiftUI

/// One event in the Calendar tab's list: colour bar, title, time, calendar and place.
struct CalendarEventRow: View {
    let event: CalendarEvent

    var body: some View {
        TimelineView(.everyMinute) { context in
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(event.calendarColor)
                    .frame(width: 4)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(event.displayTitle)
                            .font(.headline)
                        if event.isInProgress(at: context.date) && !event.isAllDay {
                            Text("Now")
                                .font(.caption.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(event.calendarColor.opacity(0.2), in: Capsule())
                        }
                    }
                    Text(CalendarEventFormatter().whenLabel(for: event, now: context.date))
                        .font(.subheadline)
                    Label(event.calendarName, systemImage: "calendar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let location = event.location {
                        Label(location, systemImage: "mappin.and.ellipse")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .combine)
        }
    }
}

#Preview {
    List {
        ForEach(SampleCalendarProvider.sampleEvents()) { event in
            CalendarEventRow(event: event)
        }
    }
}
