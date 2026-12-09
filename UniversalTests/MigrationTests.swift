import Foundation
import SwiftData
import Testing
@testable import Universal

/// Opens a store written with schema version 1 using the current app code.
@MainActor
struct MigrationTests {
    /// A store written by the app as released with schema version 1 (one note with a photo,
    /// one without), copied so the test does not change the fixture.
    @Test func migratesStoreFromVersionOne() throws {
        let fixture = try #require(Bundle(for: FixtureToken.self).url(forResource: "NotesV1", withExtension: "store"))
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Notes.store")
        try FileManager.default.copyItem(at: fixture, to: url)

        let container = try NoteStore.makeContainer(url: url)
        let notes = try container.mainContext.fetch(NoteStore.recentFirst)

        #expect(notes.map(\.title) == ["Plain", "With image"])
        let migrated = notes[1]
        #expect(migrated.body == "Text")
        #expect(migrated.modifiedAt == Date(timeIntervalSince1970: 2_000))
        #expect(migrated.orderedPhotos.count == 1)
        #expect(migrated.titlePhoto?.imageData == Data((0..<20_000).map { UInt8($0 % 251) }))
        #expect(migrated.thumbnailData == Data([7, 7, 7]))
        #expect((notes[0].photos ?? []).isEmpty)
    }

    @Test func movesSingleImageIntoTitlePhoto() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Notes.store")

        // A version 1 store with one note with an image and one without.
        do {
            let schema = Schema(versionedSchema: NotesSchemaV1.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            )
            let withImage = NotesSchemaV1.Note(title: "With image", body: "Text")
            withImage.imageData = Data(repeating: 7, count: 50_000)
            withImage.thumbnailData = Data([7])
            let withoutImage = NotesSchemaV1.Note(title: "Plain")
            container.mainContext.insert(withImage)
            container.mainContext.insert(withoutImage)
            try container.mainContext.save()
        }

        let container = try NoteStore.makeContainer(url: url)
        let notes = try container.mainContext.fetch(FetchDescriptor<Note>(sortBy: [SortDescriptor(\.title)]))

        #expect(notes.map(\.title) == ["Plain", "With image"])
        let plain = notes[0]
        let migrated = notes[1]
        #expect((plain.photos ?? []).isEmpty)
        #expect(migrated.body == "Text")
        #expect(migrated.legacyImageData == nil)
        #expect(migrated.orderedPhotos.count == 1)
        #expect(migrated.titlePhoto?.imageData == Data(repeating: 7, count: 50_000))
        #expect(migrated.titlePhoto?.thumbnailData == Data([7]))
        #expect(migrated.thumbnailData == Data([7]))
    }
}

private final class FixtureToken {}
