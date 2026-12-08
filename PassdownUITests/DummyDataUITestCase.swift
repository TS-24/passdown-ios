import XCTest

/// Base for UI tests that run on in-memory dummy data, so they need no Supabase stack.
/// Each launch starts from the same seeded story, signed in as Jordan.
class DummyDataUITestCase: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func launchApp(_ extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-dummyData", "-disableNotificationPrompt"] + extraArguments
        app.launch()
        return app
    }

    /// Keeps a screenshot in the test results, for checking screens against the design. When
    /// `TEST_RUNNER_PASSDOWN_SNAPSHOT_DIR` is set for xcodebuild, it is also saved there as a PNG.
    @MainActor
    func snapshot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let directory = ProcessInfo.processInfo.environment["PASSDOWN_SNAPSHOT_DIR"] else { return }
        do {
            try screenshot.pngRepresentation.write(to: URL(filePath: directory).appending(path: "\(name).png"))
        } catch {
            XCTFail("Saving snapshot \(name) failed: \(error)")
        }
    }

    /// Cards and rows combine their children, so their text lives in one label.
    @MainActor
    func element(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    /// Plain-language search starts from the sparkle button; Return in Discover's search field only filters the feed.
    func describeAndSearch(_ app: XCUIApplication, _ query: String) {
        let sparkle = app.buttons["Describe what you need"]
        XCTAssertTrue(sparkle.waitForExistence(timeout: 10))
        sparkle.tap()
        let field = app.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ AND (elementType == %d OR elementType == %d)", "Describe what you need",
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue
        )).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(query)
        // The keyboard's key is also identified "Search", but labeled lowercase "search".
        app.buttons.matching(NSPredicate(format: "label == %@", "Search")).firstMatch.tap()
    }

    @MainActor
    func button(_ app: XCUIApplication, startingWith title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }
}

extension XCUIApplication {
    /// My listings and Activity have no tab; they sit one tap inside Profile.
    @MainActor
    func openFromProfile(_ title: String) {
        showProfile()
        // The "Needs your response" card can push these rows below the fold.
        let row = scrollTo(buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch)
        XCTAssertTrue(row.exists, "Profile has no \(title) row")
        row.tap()
        XCTAssertTrue(navigationBars[title].waitForExistence(timeout: 5), "\(title) didn't open")
    }

    /// The Profile tab at its root, backing out of anything pushed inside it.
    @MainActor
    func showProfile() {
        let profileTab = tabBars.buttons["Profile"]
        XCTAssertTrue(profileTab.waitForExistence(timeout: 10))
        profileTab.tap()
        for _ in 0..<Self.maxBackTaps where !navigationBars["Profile"].waitForExistence(timeout: 1) {
            navigationBars.buttons.firstMatch.tap()
        }
    }

    /// Lists only build rows on screen, so swipe until the element appears.
    @MainActor
    func scrollTo(_ element: XCUIElement) -> XCUIElement {
        for _ in 0..<Self.maxSwipes where !element.waitForExistence(timeout: 1) {
            swipeUp()
        }
        return element
    }

    private static let maxBackTaps = 4
    private static let maxSwipes = 6
}
