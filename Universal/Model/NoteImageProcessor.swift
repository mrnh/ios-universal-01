import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Turns picked image data (HEIC, JPEG, PNG, ...) into the sizes a note stores.
///
/// Photos from the camera roll can be 50 MB or more. Storing a downscaled JPEG keeps
/// the database small and the app fast. The EXIF orientation is applied, so the
/// result is always upright.
enum NoteImageProcessor {
    enum ProcessingError: Error, Equatable {
        case unreadableImage
        case encodingFailed
    }

    /// Longest side of the stored image, in pixels.
    static let maxPixelSize = 2048
    /// Longest side of the thumbnail, in pixels.
    static let thumbnailPixelSize = 240

    static func process(_ data: Data) throws -> ProcessedImage {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options),
              CGImageSourceGetCount(source) > 0
        else {
            throw ProcessingError.unreadableImage
        }
        let image = try jpeg(from: source, maxPixelSize: maxPixelSize, quality: 0.85)
        let thumbnail = try jpeg(from: source, maxPixelSize: thumbnailPixelSize, quality: 0.8)
        return ProcessedImage(data: image, thumbnailData: thumbnail)
    }

    /// Runs `process` off the main thread.
    static func processInBackground(_ data: Data) async throws -> ProcessedImage {
        try await Task.detached(priority: .userInitiated) {
            try process(data)
        }.value
    }

    private static func jpeg(from source: CGImageSource, maxPixelSize: Int, quality: Double) throws -> Data {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else {
            throw ProcessingError.unreadableImage
        }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil
        ) else {
            throw ProcessingError.encodingFailed
        }
        let properties = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(destination, image, properties)
        guard CGImageDestinationFinalize(destination) else {
            throw ProcessingError.encodingFailed
        }
        return output as Data
    }
}
