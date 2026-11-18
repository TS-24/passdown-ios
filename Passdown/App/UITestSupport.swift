#if DEBUG
import OSLog
import Supabase
import SwiftData
import UIKit

/// Launch arguments that let UI tests start from a known session against the local stack.
/// Debug builds only; seeded users have this password only in supabase/seed.sql.
enum UITestSupport {
    static let seededUserPassword = "passdown-dev-password"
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
        if let flagIndex = arguments.firstIndex(of: "-uiTestSignInAs"), arguments.indices.contains(flagIndex + 1) {
            await session.signOut()
            do {
                try await SupabaseClientProvider.shared.auth.signIn(email: arguments[flagIndex + 1], password: seededUserPassword)
            } catch {
                Logger.auth.error("UI test sign-in failed: \(error.localizedDescription, privacy: .public)")
            }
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
