#if DEBUG
import OSLog
import SwiftData
import UIKit

/// Launch arguments that let UI tests start from a known state. Debug builds only.
enum UITestSupport {
    private static let samplePhotoSize = CGSize(width: 1_200, height: 900)

    @MainActor
    static func applyLaunchArguments(session: SessionViewModel) async {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uiTestDiscardDrafts") {
            discardDrafts()
        }
        if arguments.contains("-uiTestSignedOut") {
            await session.signOut()
        }
    }

    /// Stands in for the photo picker (`-uiTestPhotoFixture`), which UI tests can't drive.
    static func samplePhotoData() -> Data {
        let image = UIGraphicsImageRenderer(size: samplePhotoSize).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(origin: .zero, size: samplePhotoSize))
        }
        guard let data = image.jpegData(compressionQuality: ImageProcessingService.jpegQuality) else {
            Logger.app.fault("Encoding the UI test photo failed")
            return Data()
        }
        return data
    }

    /// A draft left by an earlier failed run would reopen the flow mid-way.
    @MainActor
    private static func discardDrafts() {
        let context = PassdownModelContainer.shared.mainContext
        do {
            try context.delete(model: ListingDraftRecord.self)
            try context.save()
        } catch {
            Logger.persistence.error("Discarding UI test drafts failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
#endif
