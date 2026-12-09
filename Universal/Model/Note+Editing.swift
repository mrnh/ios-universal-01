import Foundation
import SwiftData

/// A processed image ready to be stored as a photo.
struct ProcessedImage: Equatable, Sendable {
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

    /// Whether the note has no title, no text and no photo.
    var isEmpty: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (photos ?? []).isEmpty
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

    // MARK: - Photos

    /// The photos in the order they are stacked: the title photo first,
    /// then the others in the order they were added.
    var orderedPhotos: [NotePhoto] {
        let byPosition = (photos ?? []).sorted { ($0.position, $0.addedAt) < ($1.position, $1.addedAt) }
        guard let title = titlePhoto else { return byPosition }
        return [title] + byPosition.filter { $0.id != title.id }
    }

    /// The photo shown first and in the list: the chosen one, or else the first added.
    var titlePhoto: NotePhoto? {
        let all = photos ?? []
        if let titlePhotoID, let chosen = all.first(where: { $0.id == titlePhotoID }) {
            return chosen
        }
        return all.min { ($0.position, $0.addedAt) < ($1.position, $1.addedAt) }
    }

    /// Adds a photo. The first photo of a note becomes its title photo.
    @discardableResult
    func addPhoto(_ image: ProcessedImage, at date: Date = .now) -> NotePhoto {
        let nextPosition = ((photos ?? []).map(\.position).max() ?? -1) + 1
        let photo = NotePhoto(imageData: image.data, thumbnailData: image.thumbnailData, position: nextPosition, addedAt: date)
        modelContext?.insert(photo)
        photos = (photos ?? []) + [photo]
        if titlePhotoID == nil {
            titlePhotoID = photo.id
        }
        photosDidChange(at: date)
        return photo
    }

    /// Replaces the image of a photo, keeping its place and title status.
    func replacePhoto(_ photo: NotePhoto, with image: ProcessedImage, at date: Date = .now) {
        guard image.data != photo.imageData else { return }
        photo.imageData = image.data
        photo.thumbnailData = image.thumbnailData
        photosDidChange(at: date)
    }

    /// Removes a photo. If it was the title photo, the next one in the stack takes its place.
    func removePhoto(_ photo: NotePhoto, at date: Date = .now) {
        let wasTitle = titlePhoto?.id == photo.id
        let next = orderedPhotos.first { $0.id != photo.id }
        photos = (photos ?? []).filter { $0.id != photo.id }
        modelContext?.delete(photo)
        if wasTitle {
            titlePhotoID = next?.id
        }
        photosDidChange(at: date)
    }

    func setTitlePhoto(_ photo: NotePhoto, at date: Date = .now) {
        guard titlePhoto?.id != photo.id else { return }
        titlePhotoID = photo.id
        photosDidChange(at: date)
    }

    private func photosDidChange(at date: Date) {
        thumbnailData = titlePhoto?.thumbnailData
        modifiedAt = date
    }
}
