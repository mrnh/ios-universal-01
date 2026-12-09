import SwiftUI

/// The app's top level: a tab bar with the notes, the calendar and a placeholder tab for upcoming features.
struct RootTabView: View {
    enum AppTab: Hashable {
        case notes
        case calendar
        case test
    }

    @State private var selection: AppTab = .notes
    @State private var calendarProvider: any CalendarProvider = RootTabView.makeCalendarProvider()

    var body: some View {
        TabView(selection: $selection) {
            Tab("Notes", systemImage: "note.text", value: AppTab.notes) {
                NoteListView()
            }
            Tab("Calendar", systemImage: "calendar", value: AppTab.calendar) {
                CalendarTabView(provider: calendarProvider)
            }
            Tab("Test", systemImage: "flask", value: AppTab.test) {
                TestTabView()
            }
        }
    }

    /// The real calendars, or fake ones when UI tests start the app with
    /// `-calendar-sample <notDetermined|denied|restricted|fullAccess|empty>`.
    private static func makeCalendarProvider() -> any CalendarProvider {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-calendar-sample"), arguments.indices.contains(index + 1) {
            switch arguments[index + 1] {
            case "notDetermined": return SampleCalendarProvider(authorization: .notDetermined)
            case "notDeterminedRefuse": return SampleCalendarProvider(authorization: .notDetermined, grantsAccess: false)
            case "denied": return SampleCalendarProvider(authorization: .denied)
            case "restricted": return SampleCalendarProvider(authorization: .restricted)
            case "empty": return SampleCalendarProvider(events: [])
            default: return SampleCalendarProvider()
            }
        }
        #endif
        return EventKitCalendarProvider()
    }
}

#Preview {
    RootTabView()
        .modelContainer(PreviewData.container())
}
