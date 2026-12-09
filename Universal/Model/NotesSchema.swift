import Foundation
import SwiftData

/// The models the rest of the app works with. They always point at the latest schema version.
typealias Note = NotesSchemaV2.Note
typealias NotePhoto = NotesSchemaV2.NotePhoto

/// Version 1 of the persisted data: one optional image per note.
///
/// Frozen: never change this type, it describes stores that already exist on devices.
enum NotesSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Note.self]
    }

    @Model
    final class Note {
        #Index<Note>([\.modifiedAt])

        var id: UUID = UUID()
        var title: String = ""
        var body: String = ""
        @Attribute(.externalStorage) var imageData: Data?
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

/// Version 2: any number of photos per note, one of them the title photo.
///
/// Every stored property has a default value and relationships are optional, which keeps
/// the models compatible with lightweight migration and, should it ever be wanted, CloudKit.
enum NotesSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Note.self, NotePhoto.self]
    }

    @Model
    final class Note {
        #Index<Note>([\.modifiedAt])

        /// Stable identifier, for example to link to a note from a widget later on.
        var id: UUID = UUID()
        var title: String = ""
        /// The note text as raw markdown.
        var body: String = ""
        /// The single image of version 1. Moved into `photos` by the migration and always
        /// `nil` afterwards. Kept only so the migration can read it.
        @Attribute(.externalStorage, originalName: "imageData") var legacyImageData: Data?
        /// Thumbnail of the title photo, for lists (and widgets later on).
        var thumbnailData: Data?
        var createdAt: Date = Date.distantPast
        var modifiedAt: Date = Date.distantPast

        @Relationship(deleteRule: .cascade, inverse: \NotePhoto.note)
        var photos: [NotePhoto]? = []
        /// The photo shown first and in the list. `nil` means the first photo.
        var titlePhotoID: UUID?

        init(title: String = "", body: String = "", now: Date = .now) {
            self.id = UUID()
            self.title = title
            self.body = body
            self.createdAt = now
            self.modifiedAt = now
        }
    }

    @Model
    final class NotePhoto {
        var id: UUID = UUID()
        /// The image, downscaled and encoded as JPEG. Stored outside the database file.
        @Attribute(.externalStorage) var imageData: Data = Data()
        /// A small JPEG version of the image.
        var thumbnailData: Data = Data()
        /// Order in which the photos were added, starting at 0.
        var position: Int = 0
        var addedAt: Date = Date.distantPast
        var note: Note?

        init(imageData: Data, thumbnailData: Data, position: Int, addedAt: Date = .now) {
            self.id = UUID()
            self.imageData = imageData
            self.thumbnailData = thumbnailData
            self.position = position
            self.addedAt = addedAt
        }
    }
}

/// Migrations between schema versions.
enum NotesMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [NotesSchemaV1.self, NotesSchemaV2.self]
    }

    static var stages: [MigrationStage] {
        [migrateV1toV2]
    }

    /// Adds the photo table, then turns each note's single image into its first photo,
    /// which also becomes the title photo.
    static var migrateV1toV2: MigrationStage {
        .custom(
            fromVersion: NotesSchemaV1.self,
            toVersion: NotesSchemaV2.self,
            willMigrate: nil,
            didMigrate: { context in
                try NoteStore.moveLegacyImagesToPhotos(in: context)
            }
        )
    }
}
