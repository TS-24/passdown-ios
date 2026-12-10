import XCTest

/// Live mode end to end against the local emulators and the real security rules: sign-up with the
/// verification link, profile setup, a listing with a photo, then signing out and back in. Skipped
/// unless run inside `firebase emulators:exec` seeded with seed/test-campus.json (see README).
final class FirebaseEmulatorUITests: DummyDataUITestCase {
    private let password = "correct horse"

    @MainActor
    func testSignUpPostAListingAndSignBackIn() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PASSDOWN_FIREBASE_EMULATORS"] != nil, "Needs the Firebase emulators")
        let email = "ava-\(UUID().uuidString.prefix(6).lowercased())@northlake.edu"
        let title = "Desk lamp \(UUID().uuidString.prefix(4))"
        let app = XCUIApplication()
        app.launchArguments = ["-firebaseEmulators", "-disableNotificationPrompt", "-uiTestSignedOut", "-uiTestDiscardDrafts", "-uiTestPhotoFixture"]
        app.launch()

        app.enterSchoolEmail(email, password: password)
        XCTAssertTrue(app.staticTexts["Check your inbox"].waitForExistence(timeout: 15))
        app.declineSavingThePassword()
        app.buttons["I've confirmed my email"].tap()
        XCTAssertTrue(element(app, containing: "haven't seen you confirm").waitForExistence(timeout: 10))

        try await Self.tapVerificationLink(sentTo: email)
        // iOS can raise its Save Password sheet seconds after the password screen goes, over this button.
        app.declineSavingThePassword()
        app.buttons["I've confirmed my email"].tap()
        app.completeProfile(firstName: "Ava", lastInitial: "L")
        XCTAssertTrue(app.staticTexts["You're campus verified"].waitForExistence(timeout: 10))
        app.buttons["Start exploring"].tap()
        XCTAssertTrue(app.navigationBars["Discover"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Describe what you need"].exists, "AI search stays hidden in live mode")

        app.tabBars.buttons["Add"].tap()
        XCTAssertTrue(app.navigationBars["New listing"].waitForExistence(timeout: 5))
        app.fillNewListingThroughCondition(title: title, category: "Decor", condition: "Good")
        button(app, startingWith: "Free").tap()
        app.buttons["Continue"].tap()
        app.pickSpot("North Campus")
        app.buttons["Publish"].tap()
        XCTAssertTrue(app.staticTexts["Ready for a new home"].waitForExistence(timeout: 20))
        app.buttons["Done"].tap()
        app.openFromProfile("My listings")
        XCTAssertTrue(element(app, containing: title).waitForExistence(timeout: 10))
        snapshot("emulator-my-listings")

        app.showProfile()
        XCTAssertTrue(element(app, containing: "passed down").waitForExistence(timeout: 10), "Profile's stats didn't load")
        XCTAssertFalse(element(app, containing: "Couldn't load your stats").exists)
        snapshot("emulator-profile")
        app.scrollTo(app.buttons["Sign out"]).tap()
        app.enterSchoolEmail(email, password: password)
        XCTAssertTrue(app.staticTexts["You're campus verified"].waitForExistence(timeout: 15), "Signing back in skips the inbox and profile steps")
    }

    private struct OutOfBandCodes: Decodable {
        struct Code: Decodable {
            let email: String
            let requestType: String
            let oobLink: URL
        }

        let oobCodes: [Code]
    }

    /// Opens the newest verification link the Auth emulator "emailed" to this address.
    private static func tapVerificationLink(sentTo email: String) async throws {
        let codesURL = try XCTUnwrap(URL(string: "http://127.0.0.1:9099/emulator/v1/projects/demo-passdown/oobCodes"))
        let (data, _) = try await URLSession.shared.data(from: codesURL)
        let codes = try JSONDecoder().decode(OutOfBandCodes.self, from: data).oobCodes
        let link = try XCTUnwrap(codes.last { $0.email == email && $0.requestType == "VERIFY_EMAIL" }?.oobLink)
        _ = try await URLSession.shared.data(from: link)
    }
}
