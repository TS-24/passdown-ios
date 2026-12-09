import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ImageProcessingError: Error, Equatable {
    case unreadableImage, encodingFailed, tooLarge
}

protocol ImageProcessingServiceProtocol: Sendable {
    func prepareForUpload(_ imageData: Data) async throws -> Data
}

/// Downsizes photos off the main actor before upload.
actor ImageProcessingService: ImageProcessingServiceProtocol {
    static let maxLongEdgePixels = 1600
    /// Photos are stored as Firestore document bytes, which the rules cap here.
    static let maxOutputBytes = 1_000_000
    static let jpegQuality = 0.8
    /// Tried in order until the JPEG fits. Typical photos fit at the first; only very detailed ones step down.
    static let jpegQualities = [jpegQuality, 0.6, 0.4, 0.2]

    /// Downsizes to at most 1600 px on the long edge (never upscales), applies the photo's
    /// orientation, and re-encodes as JPEG under `maxOutputBytes`, which also converts HEIC.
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
        for quality in Self.jpegQualities {
            let jpeg = try jpegData(from: image, quality: quality)
            if jpeg.count <= Self.maxOutputBytes { return jpeg }
        }
        throw ImageProcessingError.tooLarge
    }

    private func jpegData(from image: CGImage, quality: Double) throws -> Data {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ImageProcessingError.encodingFailed
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw ImageProcessingError.encodingFailed
        }
        return output as Data
    }
}
