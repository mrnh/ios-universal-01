import SwiftUI

/// Everything EventKit tells us about one event.
struct CalendarEventDetailView: View {
    let event: CalendarEvent

    private let formatter = CalendarEventFormatter()

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(event.displayTitle)
                        .font(.title2.bold())
                        .accessibilityIdentifier("calendar.detail.title")
                    Text(formatter.whenLabel(for: event, now: .now))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section("Details") {
                if event.isAllDay {
                    LabeledContent("Starts", value: event.start.formatted(date: .complete, time: .omitted))
                    LabeledContent("Ends", value: lastAllDay.formatted(date: .complete, time: .omitted))
                } else {
                    LabeledContent("Starts", value: event.start.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("Ends", value: event.end.formatted(date: .abbreviated, time: .shortened))
                }
                LabeledContent("All Day", value: event.isAllDay ? String(localized: "Yes") : String(localized: "No"))
                if let zone = event.timeZone, zone.identifier != TimeZone.current.identifier {
                    LabeledContent("Time Zone", value: zone.localizedName(for: .generic, locale: .current) ?? zone.identifier)
                }
                if event.isRecurring {
                    LabeledContent("Repeats", value: String(localized: "Yes"))
                }
                LabeledContent("Calendar") {
                    HStack(spacing: 6) {
                        Circle().fill(event.calendarColor).frame(width: 10, height: 10)
                        Text(event.calendarName)
                    }
                }
            }

            if event.location != nil || event.url != nil {
                Section("Where") {
                    if let location = event.location {
                        Label(location, systemImage: "mappin.and.ellipse")
                            .textSelection(.enabled)
                    }
                    if let url = event.url {
                        Link(destination: url) {
                            Label(url.absoluteString, systemImage: "link")
                                .lineLimit(2)
                        }
                    }
                }
            }

            if event.organizer != nil || event.attendeeCount > 0 {
                Section("People") {
                    if let organizer = event.organizer {
                        LabeledContent("Organizer", value: organizer)
                    }
                    if event.attendeeCount > 0 {
                        LabeledContent("Invitees", value: event.attendeeCount.formatted())
                    }
                }
            }

            if let notes = event.notes {
                Section("Notes") {
                    Text(notes)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("calendar.detail.notes")
                }
            }
        }
        .navigationTitle("Event")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The last day an all-day event covers (EventKit's end is the following midnight).
    private var lastAllDay: Date {
        max(event.start, Calendar.current.date(byAdding: .second, value: -1, to: event.end) ?? event.end)
    }
}

#Preview {
    NavigationStack {
        CalendarEventDetailView(event: SampleCalendarProvider.sampleEvents()[2])
    }
}
