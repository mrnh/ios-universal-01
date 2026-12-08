import Foundation
import SwiftData

/// Creates the persistent store and holds the queries shared by the app.
///
/// Kept free of UI code so that a widget extension can reuse it later.
enum NoteStore {
    /// Creates the model container.
    /// - Parameters:
    ///   - inMemory: Keeps all data in memory only. Used by tests and previews.
    ///   - url: Where to store the database. `nil` uses the app's default location.
    ///     A widget would pass a URL inside a shared App Group container here.
    static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: NotesSchemaV1.self)
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        } else if let url {
            configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        }
        return try ModelContainer(
            for: schema,
            migrationPlan: NotesMigrationPlan.self,
            configurations: configuration
        )
    }

    /// All notes, the most recently changed first.
    static var recentFirst: FetchDescriptor<Note> {
        FetchDescriptor<Note>(sortBy: [
            SortDescriptor(\.modifiedAt, order: .reverse),
            SortDescriptor(\.createdAt, order: .reverse),
        ])
    }

    /// Deletes notes that have no title, text or image, for example a new note
    /// left untouched when the app was closed.
    /// - Returns: The number of deleted notes.
    @discardableResult
    static func deleteEmptyNotes(in context: ModelContext) throws -> Int {
        let empty = try context.fetch(FetchDescriptor<Note>()).filter(\.isEmpty)
        for note in empty {
            context.delete(note)
        }
        if !empty.isEmpty {
            try context.save()
        }
        return empty.count
    }
}
