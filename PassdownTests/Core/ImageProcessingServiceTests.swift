import ImageIO
import Testing
import UIKit
@testable import Passdown

struct ImageProcessingServiceTests {
    private func pngData(width: Int, height: Int) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).pngData { context in
            UIColor.systemGreen.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    /// Random pixels, which JPEG compresses worst, saved as a full-quality JPEG like a camera's.
    private func noisyJPEGData(width: Int, height: Int) throws -> Data {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        arc4random_buf(&pixels, pixels.count)
        let context = try #require(CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        let image = try #require(context.makeImage())
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(output, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 1.0] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return output as Data
    }

    private func pixelSize(of data: Data) throws -> (width: Int, height: Int, isJPEG: Bool) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        return (width, height, CGImageSourceGetType(source) as String? == "public.jpeg")
    }

    @Test func downscalesLongEdgeTo1600() async throws {
        let output = try await ImageProcessingService().prepareForUpload(pngData(width: 4000, height: 3000))

        let size = try pixelSize(of: output)
        #expect(size.width == 1600)
        #expect(size.height == 1200)
        #expect(size.isJPEG)
    }

    /// Photos are stored as Firestore document bytes, which the rules cap at 1,000,000.
    @Test func fitsInAFirestoreDocumentEvenForTheHardestPhoto() async throws {
        let output = try await ImageProcessingService().prepareForUpload(noisyJPEGData(width: 4000, height: 3000))

        #expect(output.count <= 1_000_000)
        #expect(try pixelSize(of: output).isJPEG)
    }

    @Test func keepsSmallImagesAtTheirSize() async throws {
        let output = try await ImageProcessingService().prepareForUpload(pngData(width: 800, height: 600))

        let size = try pixelSize(of: output)
        #expect(size.width == 800)
        #expect(size.height == 600)
        #expect(size.isJPEG)
    }

    @Test func rejectsDataThatIsNotAnImage() async {
        await #expect(throws: ImageProcessingError.unreadableImage) {
            try await ImageProcessingService().prepareForUpload(Data("not an image".utf8))
        }
    }
}
