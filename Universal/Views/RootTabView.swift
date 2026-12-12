import SwiftUI

/// The app's top level: a tab bar with the notes, the calendar, a placeholder tab for upcoming features and training.
struct RootTabView: View {
    enum AppTab: Hashable {
        case notes
        case calendar
        case test
        case training
    }

    @State private var selection: AppTab = .notes
    @State private var calendarProvider: any CalendarProvider = RootTabView.makeCalendarProvider()
    @State private var trainingStore = RootTabView.makeTrainingStore()

    var body: some View {
        TabView(selection: $selection) {
            Tab("Notes", systemImage: "note.text", value: AppTab.notes) {
                NoteListView()
            }
            Tab("Calendar", systemImage: "calendar", value: AppTab.calendar) {
                CalendarTabView(provider: calendarProvider, defaults: Self.calendarDefaults)
            }
            Tab("Test", systemImage: "flask", value: AppTab.test) {
                TestTabView()
            }
            Tab("Training", systemImage: "dumbbell", value: AppTab.training) {
                TrainingTabView(store: trainingStore)
            }
        }
    }

    /// Where the Calendar tab remembers hidden calendars. UI tests get a fresh, separate store on every launch.
    private static let calendarDefaults: UserDefaults = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-testing"),
           let defaults = UserDefaults(suiteName: "ui-testing.calendar") {
            defaults.removePersistentDomain(forName: "ui-testing.calendar")
            return defaults
        }
        #endif
        return .standard
    }()

    /// The training data on the device. UI tests start with none, or with the sample cycle
    /// when started with `-training-sample`; either way only in memory.
    private static func makeTrainingStore() -> TrainingStore {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-ui-testing") {
            return TrainingStore(fileURL: nil, data: arguments.contains("-training-sample") ? .sample() : nil)
        }
        #endif
        return .live()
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
