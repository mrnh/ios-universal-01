import Foundation
import SwiftData
import Testing
@testable import Universal

@MainActor
struct NoteStoreTests {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try NoteStore.makeContainer(inMemory: true)
    }

    @Test func savesAndFetchesNotes() throws {
        context.insert(Note(title: "First", body: "Text"))
        try context.save()

        let notes = try context.fetch(NoteStore.recentFirst)

        #expect(notes.map(\.title) == ["First"])
        #expect(notes.first?.body == "Text")
    }

    @Test func sortsMostRecentlyChangedFirst() throws {
        let base = Date(timeIntervalSince1970: 1_000_000)
        let old = Note(title: "Old", now: base)
        let middle = Note(title: "Middle", now: base.addingTimeInterval(10))
        let new = Note(title: "New", now: base.addingTimeInterval(20))
        [middle, old, new].forEach(context.insert)
        try context.save()

        #expect(try context.fetch(NoteStore.recentFirst).map(\.title) == ["New", "Middle", "Old"])

        old.setBody("Edited", at: base.addingTimeInterval(30))
        try context.save()

        #expect(try context.fetch(NoteStore.recentFirst).map(\.title) == ["Old", "New", "Middle"])
    }

    @Test func deletesNotes() throws {
        let note = Note(title: "Gone soon")
        context.insert(note)
        try context.save()

        context.delete(note)
        try context.save()

        #expect(try context.fetch(NoteStore.recentFirst).isEmpty)
    }

    @Test func deleteEmptyNotesKeepsNotesWithContent() throws {
        let withImage = Note()
        withImage.setImage(NoteImage(data: Data([1]), thumbnailData: Data([2])))
        [Note(), Note(title: "  "), Note(title: "Keep"), Note(body: "Keep too"), withImage].forEach(context.insert)
        try context.save()

        let deleted = try NoteStore.deleteEmptyNotes(in: context)

        #expect(deleted == 2)
        #expect(try context.fetch(NoteStore.recentFirst).count == 3)
    }

    @Test func storesImageData() throws {
        let bytes = Data((0..<100_000).map { UInt8($0 % 256) })
        let note = Note(title: "Photo")
        note.setImage(NoteImage(data: bytes, thumbnailData: Data([9])))
        context.insert(note)
        try context.save()

        let fetched = try #require(try ModelContext(container).fetch(NoteStore.recentFirst).first)

        #expect(fetched.imageData == bytes)
        #expect(fetched.thumbnailData == Data([9]))
    }
}
