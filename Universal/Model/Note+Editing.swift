import Foundation

/// A processed image ready to be stored on a note.
struct NoteImage: Equatable, Sendable {
    /// The downscaled image as JPEG.
    let data: Data
    /// A small JPEG version for lists.
    let thumbnailData: Data
}

extension Note {
    /// The title to show. Falls back to a placeholder when the title is blank.
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? String(localized: "Untitled") : trimmed
    }

    /// Whether the note has no title, no text and no image.
    var isEmpty: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && imageData == nil
    }

    // The setters below are the only way the UI changes a note. They update
    // `modifiedAt` only when a value really changes, so merely opening a note
    // does not move it to the top of the list.

    func setTitle(_ newTitle: String, at date: Date = .now) {
        guard newTitle != title else { return }
        title = newTitle
        modifiedAt = date
    }

    func setBody(_ newBody: String, at date: Date = .now) {
        guard newBody != body else { return }
        body = newBody
        modifiedAt = date
    }

    /// Sets or, with `nil`, removes the image.
    func setImage(_ image: NoteImage?, at date: Date = .now) {
        guard image?.data != imageData else { return }
        imageData = image?.data
        thumbnailData = image?.thumbnailData
        modifiedAt = date
    }
}
