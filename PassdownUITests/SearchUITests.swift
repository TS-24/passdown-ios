import XCTest

final class SearchUITests: DummyDataUITestCase {
    /// Pressing Search in Discover's field runs the plain-language search with reasons and local chips.
    @MainActor
    func testSearchShowsReasonsAndChips() throws {
        let app = launchApp()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("cheap mini fridge near North Campus\n")

        XCTAssertTrue(app.navigationBars["Search results"].waitForExistence(timeout: 5))
        let fridge = element(app, containing: "Mini fridge, 1.7 cu ft")
        XCTAssertTrue(fridge.waitForExistence(timeout: 5))
        XCTAssertTrue(fridge.label.contains("Why it matched"))
        snapshot("search-results")

        app.buttons["Will trade"].tap()
        XCTAssertTrue(element(app, containing: "Mini fridge, 1.7 cu ft").exists, "The fridge accepts trades and should stay")
        snapshot("search-will-trade")
    }

    @MainActor
    func testSuggestionStartsSearch() throws {
        let app = launchApp()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
        app.buttons["Describe what you need"].tap()
        XCTAssertTrue(element(app, containing: "Try describing").waitForExistence(timeout: 5))
        snapshot("search-composer")

        element(app, containing: "free or cheap furniture").tap()
        XCTAssertTrue(element(app, containing: "Rolling desk chair").waitForExistence(timeout: 5))
    }

    /// Jordan's fridge fits Marcus's lamp listing, and the offer opens with the fridge already picked.
    @MainActor
    func testTradeMatchOpensOfferWithItemSelected() throws {
        let app = launchApp()
        app.tabBars.buttons["My listings"].tap()
        let fridge = element(app, containing: "Mini fridge, 3.1 cu ft")
        XCTAssertTrue(fridge.waitForExistence(timeout: 5))
        fridge.tap()
        app.buttons["Listing options"].tap()
        app.buttons["What can I trade this for?"].tap()

        let lamp = element(app, containing: "Adjustable desk lamp")
        XCTAssertTrue(lamp.waitForExistence(timeout: 5))
        XCTAssertTrue(lamp.label.contains("Seller accepts a mini fridge or small furniture"))
        snapshot("trade-matches")
        lamp.tap()

        let selectedFridge = button(app, startingWith: "Mini fridge, 3.1 cu ft")
        XCTAssertTrue(selectedFridge.waitForExistence(timeout: 5))
        XCTAssertTrue(selectedFridge.isSelected, "The fridge should already be selected in the offer")
        snapshot("trade-offer-preselected")
    }
}
