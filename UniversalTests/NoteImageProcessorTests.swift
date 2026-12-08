import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Universal

struct NoteImageProcessorTests {
    @Test func downscalesLargeImagesAndCreatesThumbnail() throws {
        let png = try Self.makePNG(width: 4000, height: 3000)

        let result = try NoteImageProcessor.process(png)

        let image = try Self.size(of: result.data)
        #expect(max(image.width, image.height) == NoteImageProcessor.maxPixelSize)
        #expect(image.width > image.height, "keeps the aspect ratio")

        let thumbnail = try Self.size(of: result.thumbnailData)
        #expect(max(thumbnail.width, thumbnail.height) == NoteImageProcessor.thumbnailPixelSize)
    }

    @Test func doesNotUpscaleSmallImages() throws {
        let png = try Self.makePNG(width: 100, height: 50)

        let result = try NoteImageProcessor.process(png)

        let image = try Self.size(of: result.data)
        #expect(image.width == 100)
        #expect(image.height == 50)
    }

    @Test func outputIsJPEG() throws {
        let result = try NoteImageProcessor.process(try Self.makePNG(width: 10, height: 10))

        let source = try #require(CGImageSourceCreateWithData(result.data as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == UTType.jpeg.identifier)
    }

    @Test func rejectsDataThatIsNoImage() {
        #expect(throws: NoteImageProcessor.ProcessingError.unreadableImage) {
            try NoteImageProcessor.process(Data("not an image".utf8))
        }
    }

    // MARK: Helpers

    private static func makePNG(width: Int, height: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())

        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(
            data as CFMutableData, UTType.png.identifier as CFString, 1, nil
        ))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private static func size(of data: Data) throws -> (width: Int, height: Int) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        return (image.width, image.height)
    }
}
