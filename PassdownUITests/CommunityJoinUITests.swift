import XCTest

final class CommunityJoinUITests: DummyDataUITestCase {
    /// A new community member verifies phone and identity, then sees only listings shared with them.
    @MainActor
    func testPhoneThenIdentityStubbed() throws {
        let app = launchApp()
        signOut(app)

        app.buttons["Get started"].tap()
        XCTAssertTrue(app.staticTexts["How will you join?"].waitForExistence(timeout: 5))
        snapshot("account-type")
        button(app, startingWith: "I'm a community member").tap()

        let phone = app.textFields["Mobile number"]
        XCTAssertTrue(phone.waitForExistence(timeout: 5))
        phone.tap()
        phone.typeText("6175550199")
        snapshot("community-phone")
        app.buttons["Continue"].tap()

        let code = app.textFields["Verification code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        code.tap()
        code.typeText("123456")
        app.buttons["Verify"].tap()

        let firstName = app.textFields["First name"]
        XCTAssertTrue(firstName.waitForExistence(timeout: 5))
        firstName.tap()
        firstName.typeText("Dana")
        let lastInitial = app.textFields["Last initial"]
        lastInitial.tap()
        lastInitial.typeText("K")
        app.buttons["Continue"].tap()

        XCTAssertTrue(app.buttons["Start identity check"].waitForExistence(timeout: 5))
        snapshot("community-identity")
        app.buttons["Start identity check"].tap()
        app.buttons["Leave pending"].tap()
        XCTAssertTrue(app.staticTexts["Verification pending"].waitForExistence(timeout: 5))
        snapshot("community-pending")
        XCTAssertTrue(app.buttons["Check status"].exists)

        app.buttons["Check status"].tap()
        XCTAssertTrue(app.staticTexts["Verification pending"].waitForExistence(timeout: 5))

        // Back to the account choice, then sign in as Linda, who is already verified.
        app.navigationBars.buttons.firstMatch.tap()
        button(app, startingWith: "I'm a community member").tap()
        XCTAssertTrue(phone.waitForExistence(timeout: 5))
        phone.tap()
        phone.typeText("5550142186")
        app.buttons["Continue"].tap()
        code.tap()
        code.typeText("123456")
        app.buttons["Verify"].tap()

        XCTAssertTrue(app.staticTexts["You're verified"].waitForExistence(timeout: 5))
        snapshot("community-verified")
        app.buttons["Explore community listings"].tap()

        XCTAssertTrue(app.staticTexts["Shared nearby"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.tabBars.buttons.count, 2, "Community members get Discover and Profile only")
        XCTAssertFalse(app.tabBars.buttons["Add"].exists, "Community members can't list")
        XCTAssertFalse(element(app, containing: "Area rug, 5x8").exists, "A Campus Only listing leaked to a community member")
        snapshot("community-feed")
    }

    /// Jordan opens a shared listing's visibility and sees the community copy.
    @MainActor
    func testVisibilityScreen() throws {
        let app = launchApp()
        app.openFromProfile("My listings")
        let monitor = element(app, containing: "24\" monitor")
        XCTAssertTrue(monitor.waitForExistence(timeout: 5))
        monitor.tap()
        app.buttons["Listing options"].tap()
        app.buttons["Visibility"].tap()
        XCTAssertTrue(element(app, containing: "Verified community members can see this listing").waitForExistence(timeout: 5))
        snapshot("visibility")
    }

    @MainActor
    private func signOut(_ app: XCUIApplication) {
        XCTAssertTrue(app.tabBars.buttons["Profile"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Profile"].tap()
        app.swipeUp()
        app.buttons["Sign out"].tap()
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 5))
    }
}
