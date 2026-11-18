import XCTest

/// Runs against the local Supabase stack (`supabase start && supabase db reset`).
final class CreateListingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testPublishMultiOptionListing() throws {
        let title = "Mini fridge \(UUID().uuidString.prefix(4))"
        let app = launchSignedIn(as: "jordan@northlake.edu")
        fillThroughCondition(app, title: title, category: "Appliances", condition: "Good")

        for option in ["Sell", "Trade", "Bid"] {
            button(app, startingWith: option).tap()
        }
        let price = app.textFields["Price"]
        XCTAssertTrue(price.waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["Continue"].isEnabled, "Sell without a price must not continue")
        price.tap()
        price.typeText("30")
        app.buttons["Continue"].tap()

        XCTAssertTrue(element(app, containing: "Stop accepting bids").waitForExistence(timeout: 2))
        pickSpot(app, "North Campus")
        app.buttons["Publish"].tap()

        XCTAssertTrue(app.staticTexts["Ready for a new home"].waitForExistence(timeout: 20))
        app.buttons["Done"].tap()
        app.openFromProfile("My listings")

        let row = element(app, containing: title)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        for badge in ["Sell for $30", "Trade", "Bid"] {
            XCTAssertTrue(row.label.contains(badge), "Row is missing \(badge): \(row.label)")
        }
    }

    @MainActor
    func testFreeOnlyHidesPrice() throws {
        let title = "Storage bins \(UUID().uuidString.prefix(4))"
        let app = launchSignedIn(as: "chris@northlake.edu")
        fillThroughCondition(app, title: title, category: "Storage", condition: "Like new")

        button(app, startingWith: "Sell").tap()
        XCTAssertTrue(app.textFields["Price"].waitForExistence(timeout: 2))
        button(app, startingWith: "Sell").tap()
        button(app, startingWith: "Free").tap()
        XCTAssertFalse(app.textFields["Price"].exists)
        app.buttons["Continue"].tap()

        XCTAssertFalse(element(app, containing: "Stop accepting bids").exists)
        XCTAssertFalse(app.buttons["Publish"].isEnabled, "Publish needs a pickup spot")
        pickSpot(app, "West Dorms")
        app.buttons["Publish"].tap()
        XCTAssertTrue(app.staticTexts["Ready for a new home"].waitForExistence(timeout: 20))
        app.buttons["Done"].tap()
        app.openFromProfile("My listings")

        let row = element(app, containing: title)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.contains("Free"))
    }

    @MainActor
    private func launchSignedIn(as email: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSignInAs", email, "-uiTestPhotoFixture", "-uiTestDiscardDrafts"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Discover"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Add"].tap()
        XCTAssertTrue(app.navigationBars["New listing"].waitForExistence(timeout: 5))
        return app
    }

    /// Photo, item, and condition steps, ending on the options step.
    @MainActor
    private func fillThroughCondition(_ app: XCUIApplication, title: String, category: String, condition: String) {
        app.buttons["Use sample photo"].tap()
        app.buttons["Continue"].tap()

        let name = app.textFields["Item name"]
        XCTAssertTrue(name.waitForExistence(timeout: 2))
        name.tap()
        name.typeText(title + "\n")
        app.buttons[category].tap()
        app.buttons["Continue"].tap()

        button(app, startingWith: condition).tap()
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["How can people get it?"].waitForExistence(timeout: 2))
    }

    /// The last step asks where and when; the spots are at its top, on screen.
    @MainActor
    private func pickSpot(_ app: XCUIApplication, _ name: String) {
        let spot = button(app, startingWith: name)
        XCTAssertTrue(spot.waitForExistence(timeout: 10), "Pickup spots didn't load")
        XCTAssertTrue(spot.isHittable, "\(name) is off screen")
        spot.tap()
    }

    /// Rows combine their children, so their text lives in one label.
    private func element(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Selectable rows and option tiles read as "Title, subtitle".
    private func button(_ app: XCUIApplication, startingWith title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }
}
