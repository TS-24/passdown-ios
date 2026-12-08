import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ImageProcessingError: Error, Equatable {
    case unreadableImage, encodingFailed
}

protocol ImageProcessingServiceProtocol: Sendable {
    func prepareForUpload(_ imageData: Data) async throws -> Data
}

/// Downsizes photos off the main actor before upload.
actor ImageProcessingService: ImageProcessingServiceProtocol {
    static let maxLongEdgePixels = 2048
    static let jpegQuality = 0.8

    /// Downsizes to at most 2048 px on the long edge (never upscales), applies the photo's
    /// orientation, and re-encodes as JPEG, which also converts HEIC.
    func prepareForUpload(_ imageData: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              CGImageSourceGetCount(source) > 0 else {
            throw ImageProcessingError.unreadableImage
        }
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.maxLongEdgePixels,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            throw ImageProcessingError.unreadableImage
        }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ImageProcessingError.encodingFailed
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: Self.jpegQuality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw ImageProcessingError.encodingFailed
        }
        return output as Data
    }
}
