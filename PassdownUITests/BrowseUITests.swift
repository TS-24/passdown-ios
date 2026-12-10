import XCTest

final class BrowseUITests: DummyDataUITestCase {
    @MainActor
    func testFilterAndOpenDetail() throws {
        let app = launchApp()
        XCTAssertTrue(element(app, containing: "is passing down").waitForExistence(timeout: 10))
        snapshot("discover")

        app.buttons["Category"].tap()
        app.buttons["Furniture"].tap()
        XCTAssertTrue(element(app, containing: "Rolling desk chair").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, containing: "Mini fridge").exists, "Furniture filter still shows appliances")
        snapshot("discover-furniture")

        app.buttons["Clear Category filter"].tap()
        XCTAssertTrue(element(app, containing: "Mini fridge").waitForExistence(timeout: 5), "Clearing the filter didn't bring everything back")
        app.buttons["Category"].tap()
        app.buttons["Furniture"].tap()
        let chair = element(app, containing: "Rolling desk chair")
        XCTAssertTrue(chair.waitForExistence(timeout: 5))

        chair.tap()
        XCTAssertTrue(app.buttons["Request to buy for $15"].waitForExistence(timeout: 5))
        snapshot("detail-sell-only")

        element(app, containing: "Ella W.").tap()
        XCTAssertTrue(app.navigationBars["Ella W."].waitForExistence(timeout: 5))
        snapshot("public-profile")
    }

    /// Every photo shows on the listing: swipe through them, then tap one to see it full screen.
    @MainActor
    func testSwipeThroughListingPhotos() throws {
        let app = launchApp()
        app.buttons["Category"].tap()
        app.buttons["Furniture"].tap()
        let chair = element(app, containing: "Rolling desk chair")
        XCTAssertTrue(chair.waitForExistence(timeout: 5))
        chair.tap()

        let first = app.buttons["Photo 1 of 2"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.swipeLeft()
        let second = app.buttons["Photo 2 of 2"]
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        second.tap()
        XCTAssertTrue(app.navigationBars["2 of 2"].waitForExistence(timeout: 5))
        snapshot("photo-gallery")
        app.buttons["Close"].tap()
        XCTAssertTrue(second.waitForExistence(timeout: 5))
    }

    @MainActor
    func testKeywordSearchAndActionsPerOption() throws {
        let app = launchApp()
        XCTAssertTrue(element(app, containing: "is passing down").waitForExistence(timeout: 10))

        search(app, for: "fridge")
        let fridge = element(app, containing: "Mini fridge, 3.1 cu ft")
        XCTAssertTrue(fridge.waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, containing: "Rolling desk chair").exists, "Search didn't narrow the feed")

        fridge.tap()
        XCTAssertTrue(button(app, startingWith: "View offers").waitForExistence(timeout: 5), "Jordan's own fridge should offer View offers")
        snapshot("detail-own")
        app.navigationBars.buttons.firstMatch.tap()

        app.searchFields.firstMatch.buttons["Clear text"].tap()
        app.searchFields.firstMatch.typeText("bins")
        element(app, containing: "Set of 3 storage bins").tap()
        XCTAssertTrue(app.buttons["Claim for free"].waitForExistence(timeout: 5))
        snapshot("detail-free")
    }

    /// On iPhone the search field can start collapsed into a toolbar button.
    @MainActor
    private func search(_ app: XCUIApplication, for text: String) {
        let field = app.searchFields.firstMatch
        if !field.waitForExistence(timeout: 2) {
            snapshot("search-collapsed")
            app.buttons["Search"].firstMatch.tap()
        }
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text)
    }
}
