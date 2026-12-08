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

    private func pixelSize(of data: Data) throws -> (width: Int, height: Int, isJPEG: Bool) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        return (width, height, CGImageSourceGetType(source) as String? == "public.jpeg")
    }

    @Test func downscalesLongEdgeTo2048() async throws {
        let output = try await ImageProcessingService().prepareForUpload(pngData(width: 4000, height: 3000))

        let size = try pixelSize(of: output)
        #expect(size.width == 2048)
        #expect(size.height == 1536)
        #expect(size.isJPEG)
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
