import XCTest

final class CreateListingUITests: DummyDataUITestCase {
    @MainActor
    func testPublishMultiOptionListing() throws {
        let title = "Mini fridge \(UUID().uuidString.prefix(4))"
        let app = launchAtNewListing()
        app.fillNewListingThroughCondition(title: title, category: "Appliances", condition: "Good")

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
        app.pickSpot("North Campus")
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
        let app = launchAtNewListing()
        app.fillNewListingThroughCondition(title: title, category: "Storage", condition: "Like new")

        button(app, startingWith: "Sell").tap()
        XCTAssertTrue(app.textFields["Price"].waitForExistence(timeout: 2))
        button(app, startingWith: "Sell").tap()
        button(app, startingWith: "Free").tap()
        XCTAssertFalse(app.textFields["Price"].exists)
        app.buttons["Continue"].tap()

        XCTAssertFalse(element(app, containing: "Stop accepting bids").exists)
        XCTAssertFalse(app.buttons["Publish"].isEnabled, "Publish needs a pickup spot")
        app.pickSpot("West Dorms")
        app.buttons["Publish"].tap()
        XCTAssertTrue(app.staticTexts["Ready for a new home"].waitForExistence(timeout: 20))
        app.buttons["Done"].tap()
        app.openFromProfile("My listings")

        let row = element(app, containing: title)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.contains("Free"))
    }

    @MainActor
    private func launchAtNewListing() -> XCUIApplication {
        let app = launchApp(["-uiTestPhotoFixture", "-uiTestDiscardDrafts"])
        XCTAssertTrue(app.navigationBars["Discover"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Add"].tap()
        XCTAssertTrue(app.navigationBars["New listing"].waitForExistence(timeout: 5))
        return app
    }
}
