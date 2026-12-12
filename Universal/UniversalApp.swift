import SwiftData
import SwiftUI

@main
struct UniversalApp: App {
    private let container: ModelContainer

    init() {
        RestTimerNotifications.shared.activate()
        do {
            container = try NoteStore.makeContainer(inMemory: Self.usesInMemoryStore)
        } catch {
            // Without its database the app cannot do anything useful. A failure here
            // means a broken store or a missing migration, which must be fixed in code.
            fatalError("Could not open the notes database: \(error)")
        }
    }

    /// UI tests start the app with `-ui-testing` to get a fresh, empty store on every launch.
    private static var usesInMemoryStore: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-ui-testing")
        #else
        false
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
        }
        .modelContainer(container)
    }
}
