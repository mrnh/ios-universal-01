import Foundation
import SwiftData
import Testing
@testable import Universal

@MainActor
struct NoteTests {
    private let created = Date(timeIntervalSince1970: 1_000_000)
    private let later = Date(timeIntervalSince1970: 2_000_000)
    private let container: ModelContainer

    init() throws {
        container = try NoteStore.makeContainer(inMemory: true)
    }

    private func image(_ byte: UInt8) -> ProcessedImage {
        ProcessedImage(data: Data([byte, byte]), thumbnailData: Data([byte]))
    }

    /// A note inserted into the in-memory store, as photos need a context.
    private func makeNote(title: String = "", body: String = "") -> Note {
        let note = Note(title: title, body: body, now: created)
        container.mainContext.insert(note)
        return note
    }

    @Test func newNoteHasMatchingTimestamps() {
        let note = Note(title: "A", body: "B", now: created)

        #expect(note.createdAt == created)
        #expect(note.modifiedAt == created)
        #expect((note.photos ?? []).isEmpty)
    }

    @Test func blankTitleShowsPlaceholder() {
        #expect(Note(title: "  \n").displayTitle == "Untitled")
        #expect(Note(title: " Groceries ").displayTitle == "Groceries")
    }

    @Test func noteWithoutContentIsEmpty() {
        #expect(Note(title: " ", body: "\n").isEmpty)
        #expect(!Note(title: "A").isEmpty)
        #expect(!Note(body: "B").isEmpty)

        let withPhoto = makeNote()
        withPhoto.addPhoto(image(1))
        #expect(!withPhoto.isEmpty)
    }

    @Test func changingTitleUpdatesModificationDate() {
        let note = Note(title: "Old", now: created)

        note.setTitle("New", at: later)

        #expect(note.title == "New")
        #expect(note.modifiedAt == later)
    }

    @Test func settingSameValuesKeepsModificationDate() {
        let note = Note(title: "Same", body: "Text", now: created)

        note.setTitle("Same", at: later)
        note.setBody("Text", at: later)

        #expect(note.modifiedAt == created)
    }

    @Test func changingBodyUpdatesModificationDate() {
        let note = Note(now: created)

        note.setBody("**Hello**", at: later)

        #expect(note.body == "**Hello**")
        #expect(note.modifiedAt == later)
    }

    // MARK: Photos

    @Test func firstPhotoBecomesTitlePhoto() {
        let note = makeNote()

        let first = note.addPhoto(image(1), at: later)
        note.addPhoto(image(2), at: later)

        #expect(note.titlePhoto?.id == first.id)
        #expect(note.thumbnailData == Data([1]))
        #expect(note.modifiedAt == later)
    }

    @Test func orderedPhotosPutTitlePhotoFirst() {
        let note = makeNote()
        let first = note.addPhoto(image(1))
        let second = note.addPhoto(image(2))
        let third = note.addPhoto(image(3))

        #expect(note.orderedPhotos.map(\.id) == [first.id, second.id, third.id])

        note.setTitlePhoto(third, at: later)

        #expect(note.orderedPhotos.map(\.id) == [third.id, first.id, second.id])
        #expect(note.thumbnailData == Data([3]))
        #expect(note.modifiedAt == later)
    }

    @Test func settingSameTitlePhotoKeepsModificationDate() {
        let note = makeNote()
        let photo = note.addPhoto(image(1), at: created)

        note.setTitlePhoto(photo, at: later)

        #expect(note.modifiedAt == created)
    }

    @Test func removingTitlePhotoPromotesNextOne() throws {
        let note = makeNote()
        let first = note.addPhoto(image(1))
        let second = note.addPhoto(image(2))
        try container.mainContext.save()

        note.removePhoto(first)
        try container.mainContext.save()

        #expect(note.orderedPhotos.map(\.id) == [second.id])
        #expect(note.titlePhoto?.id == second.id)
        #expect(note.thumbnailData == Data([2]))
        #expect(try container.mainContext.fetchCount(FetchDescriptor<NotePhoto>()) == 1)
    }

    @Test func removingLastPhotoClearsThumbnail() {
        let note = makeNote()
        let photo = note.addPhoto(image(1))

        note.removePhoto(photo)

        #expect(note.titlePhoto == nil)
        #expect(note.thumbnailData == nil)
        #expect(note.isEmpty)
    }

    @Test func replacingPhotoKeepsItsPlace() {
        let note = makeNote()
        let first = note.addPhoto(image(1))
        let second = note.addPhoto(image(2))

        note.replacePhoto(first, with: image(9), at: later)

        #expect(note.orderedPhotos.map(\.id) == [first.id, second.id])
        #expect(first.imageData == Data([9, 9]))
        #expect(note.thumbnailData == Data([9]))
        #expect(note.modifiedAt == later)
    }
}
