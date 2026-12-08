import Foundation
import SwiftData

/// The note that the rest of the app works with. It always points at the latest schema version.
typealias Note = NotesSchemaV1.Note

/// Version 1 of the persisted data.
///
/// Models are nested in a versioned schema from the start, so that later changes
/// (new fields, renamed fields) can ship with a proper migration instead of breaking
/// existing installs. Every stored property has a default value, which keeps the
/// model compatible with lightweight migration and, should it ever be wanted, CloudKit.
enum NotesSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Note.self]
    }

    @Model
    final class Note {
        #Index<Note>([\.modifiedAt])

        /// Stable identifier, for example to link to a note from a widget later on.
        var id: UUID = UUID()
        var title: String = ""
        /// The note text as raw markdown.
        var body: String = ""
        /// The attached image, downscaled and encoded as JPEG. Stored outside the database file.
        @Attribute(.externalStorage) var imageData: Data?
        /// A small JPEG version of the image for lists (and widgets later on).
        var thumbnailData: Data?
        var createdAt: Date = Date.distantPast
        var modifiedAt: Date = Date.distantPast

        init(title: String = "", body: String = "", now: Date = .now) {
            self.id = UUID()
            self.title = title
            self.body = body
            self.createdAt = now
            self.modifiedAt = now
        }
    }
}

/// Migrations between schema versions. Empty until there is a second version.
enum NotesMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [NotesSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}
