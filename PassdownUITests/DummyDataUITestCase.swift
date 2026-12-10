import XCTest

/// Base for UI tests. `launchApp` runs on in-memory dummy data, which needs no backend; each launch
/// starts from the same seeded story, signed in as Jordan.
class DummyDataUITestCase: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func launchApp(_ extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-dummyData"] + extraArguments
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

    /// Welcome through "Continue" on the school email and password screen.
    @MainActor
    func enterSchoolEmail(_ email: String, password: String) {
        buttons["Get started"].tap()
        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "I'm a student")).firstMatch.tap()
        let emailField = textFields["School email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.tap()
        emailField.typeText(email)
        let passwordField = secureTextFields["Password"]
        passwordField.tap()
        passwordField.typeText(password)
        buttons["Continue"].tap()
    }

    /// iOS offers to save the password once the password screen is gone, and its sheet takes the next
    /// tap. It can take several seconds to slide in.
    @MainActor
    func declineSavingThePassword() {
        let notNow = buttons["Not Now"]
        guard notNow.waitForExistence(timeout: 8) else { return }
        // The sheet ignores a tap that lands while it's still sliding in.
        for _ in 0..<3 where notNow.exists {
            notNow.tap()
            _ = notNow.waitForNonExistence(timeout: 3)
        }
        XCTAssertFalse(notNow.exists)
    }

    @MainActor
    func completeProfile(firstName: String, lastInitial: String) {
        let firstNameField = textFields["First name"]
        XCTAssertTrue(firstNameField.waitForExistence(timeout: 10))
        firstNameField.tap()
        firstNameField.typeText(firstName)
        let lastInitialField = textFields["Last initial"]
        lastInitialField.tap()
        lastInitialField.typeText(lastInitial)
        buttons["Continue"].tap()
    }

    /// Photo, item, and condition steps of a new listing, ending on the options step.
    @MainActor
    func fillNewListingThroughCondition(title: String, category: String, condition: String) {
        buttons["Use sample photo"].tap()
        buttons["Continue"].tap()

        let name = textFields["Item name"]
        XCTAssertTrue(name.waitForExistence(timeout: 2))
        name.tap()
        name.typeText(title + "\n")
        buttons[category].tap()
        buttons["Continue"].tap()

        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", condition)).firstMatch.tap()
        buttons["Continue"].tap()
        XCTAssertTrue(staticTexts["How can people get it?"].waitForExistence(timeout: 2))
    }

    /// The last step asks where and when; the spots are at its top, on screen.
    @MainActor
    func pickSpot(_ name: String) {
        let spot = buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(spot.waitForExistence(timeout: 10), "Pickup spots didn't load")
        XCTAssertTrue(spot.isHittable, "\(name) is off screen")
        spot.tap()
    }

    private static let maxBackTaps = 4
    private static let maxSwipes = 6
}
