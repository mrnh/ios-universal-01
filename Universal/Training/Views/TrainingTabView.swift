import SwiftUI
import UniformTypeIdentifiers

/// The Training tab: the setup of a first cycle, or the current cycle's overview.
struct TrainingTabView: View {
    let store: TrainingStore
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let data = store.data, let cycle = data.currentCycle {
                    TrainingOverviewView(store: store, data: data, cycle: cycle) { key in
                        path.append(TrainingRoute.session(key))
                    }
                } else {
                    CycleSetupView(store: store, mode: .first, onDone: {})
                }
            }
            .navigationDestination(for: TrainingRoute.self) { route in
                switch route {
                case .session(let key):
                    SessionView(store: store, key: key)
                case .history:
                    TrainingHistoryView(store: store)
                case .workout(let cycle, let key):
                    FinishedWorkoutView(store: store, cycleIndex: cycle, key: key)
                case .exercise(let id):
                    ExerciseHistoryView(store: store, exerciseID: id)
                case .settings:
                    TrainingSettingsView(store: store)
                case .groups:
                    GroupsEditorView(store: store)
                case .catalog:
                    ExerciseCatalogView(store: store)
                }
            }
        }
        // A fresh stack once the first cycle exists: the setup's pushed details screen
        // would otherwise stay on top of the overview that replaces the setup.
        .id(store.data?.currentCycle == nil)
        .alert("Couldn't Save", isPresented: Binding(get: { store.saveError != nil }, set: { if !$0 { store.saveError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.saveError ?? "")
        }
    }
}

/// Screens pushed inside the Training tab.
enum TrainingRoute: Hashable {
    case session(String)
    case history
    /// A finished workout of any cycle.
    case workout(cycle: Int, key: String)
    case exercise(String)
    case settings
    case groups
    case catalog
}

/// Whether a setup starts the very first cycle or a later one.
enum CycleSetupMode: Hashable {
    case first
    /// A later cycle, starting from these numbers (catalog id -> kg), e.g. the next cycle's suggestions.
    case next(numbers: [String: Double])
}

/// The training data as a document, for the backup exporter.
struct TrainingBackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    var data: TrainingData

    init(data: TrainingData) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else { throw TrainingBackupError.notABackup }
        data = try TrainingData.decodeBackup(contents)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try data.encodedBackup())
    }
}

/// Imports a backup file picked with the file importer. Returns the error to show, or nil.
@MainActor
func importTrainingBackup(_ result: Result<URL, any Error>, into store: TrainingStore) -> String? {
    do {
        let url = try result.get()
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        try store.importBackup(Data(contentsOf: url))
        return nil
    } catch let error as CocoaError where error.code == .userCancelled {
        return nil
    } catch {
        return error.localizedDescription
    }
}

#Preview("Sample cycle") {
    TrainingTabView(store: TrainingStore(fileURL: nil, data: .sample()))
}

#Preview("First start") {
    TrainingTabView(store: TrainingStore(fileURL: nil))
}
