import Foundation
import Testing
@testable import Universal

@MainActor
struct NoteTests {
    private let created = Date(timeIntervalSince1970: 1_000_000)
    private let later = Date(timeIntervalSince1970: 2_000_000)
    private let image = NoteImage(data: Data([1, 2, 3]), thumbnailData: Data([4]))

    @Test func newNoteHasMatchingTimestamps() {
        let note = Note(title: "A", body: "B", now: created)

        #expect(note.createdAt == created)
        #expect(note.modifiedAt == created)
        #expect(note.imageData == nil)
    }

    @Test func blankTitleShowsPlaceholder() {
        #expect(Note(title: "  \n").displayTitle == "Untitled")
        #expect(Note(title: " Groceries ").displayTitle == "Groceries")
    }

    @Test func noteWithoutContentIsEmpty() {
        #expect(Note(title: " ", body: "\n").isEmpty)
        #expect(!Note(title: "A").isEmpty)
        #expect(!Note(body: "B").isEmpty)

        let withImage = Note()
        withImage.setImage(image)
        #expect(!withImage.isEmpty)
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
        note.setImage(nil, at: later)

        #expect(note.modifiedAt == created)
    }

    @Test func changingBodyUpdatesModificationDate() {
        let note = Note(now: created)

        note.setBody("**Hello**", at: later)

        #expect(note.body == "**Hello**")
        #expect(note.modifiedAt == later)
    }

    @Test func settingAndRemovingImage() {
        let note = Note(now: created)

        note.setImage(image, at: later)
        #expect(note.imageData == image.data)
        #expect(note.thumbnailData == image.thumbnailData)
        #expect(note.modifiedAt == later)

        let evenLater = later.addingTimeInterval(60)
        note.setImage(nil, at: evenLater)
        #expect(note.imageData == nil)
        #expect(note.thumbnailData == nil)
        #expect(note.modifiedAt == evenLater)
    }
}
