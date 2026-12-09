import Foundation
import Testing
@testable import Passdown

/// The local Auth emulator's REST API, which stands in for the student's inbox.
enum AuthEmulator {
    /// `TEST_RUNNER_PASSDOWN_FIREBASE_EMULATORS=1` on the xcodebuild command line, inside `firebase emulators:exec`.
    static var isRunning: Bool {
        ProcessInfo.processInfo.environment["PASSDOWN_FIREBASE_EMULATORS"] != nil
    }

    private struct OutOfBandCodes: Decodable {
        struct Code: Decodable {
            let email: String
            let requestType: String
            let oobLink: URL
        }

        let oobCodes: [Code]
    }

    /// Opens the newest verification link the emulator "emailed" to this address, as the student would.
    static func tapVerificationLink(sentTo email: String) async throws {
        let codesURL = try #require(URL(string: "http://127.0.0.1:9099/emulator/v1/projects/\(FirebaseBackend.emulatorProjectID)/oobCodes"))
        let (data, _) = try await URLSession.shared.data(from: codesURL)
        let codes = try JSONDecoder().decode(OutOfBandCodes.self, from: data).oobCodes
        let link = try #require(codes.last { $0.email == email && $0.requestType == "VERIFY_EMAIL" }?.oobLink, "No verification email was sent to \(email)")
        let (_, response) = try await URLSession.shared.data(from: link)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
    }
}
