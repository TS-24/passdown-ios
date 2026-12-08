import XCTest

final class SavedSearchesUITests: DummyDataUITestCase {
    @MainActor
    func testSavedSearchShowsNewMatchesAndReruns() throws {
        let app = launchApp()
        openSavedSearches(app)

        let furniture = element(app, containing: "Free or cheap furniture")
        XCTAssertTrue(furniture.waitForExistence(timeout: 5))
        XCTAssertTrue(furniture.label.contains("3 new matches"))
        snapshot("saved-searches")
        furniture.tap()

        XCTAssertTrue(element(app, containing: "Rolling desk chair").waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(element(app, containing: "Free or cheap furniture").label.contains("No new matches"), "Re-running should clear the count")
    }

    @MainActor
    func testSaveSearchFromResults() throws {
        let app = launchApp()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("desk lamp\n")
        let save = app.buttons["Save search"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(app.buttons["Saved"].waitForExistence(timeout: 5))

        openSavedSearches(app)
        XCTAssertTrue(element(app, containing: "Desk lamp").waitForExistence(timeout: 5))
    }

    @MainActor
    func testDeleteAccountSignsOut() throws {
        let app = launchApp()
        XCTAssertTrue(app.tabBars.buttons["Profile"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Profile"].tap()
        app.swipeUp()
        app.buttons["Delete account"].tap()
        snapshot("delete-account-confirm")
        app.sheets.buttons["Delete account"].firstMatch.tap()

        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func openSavedSearches(_ app: XCUIApplication) {
        XCTAssertTrue(app.tabBars.buttons["Profile"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Profile"].tap()
        app.swipeUp()
        element(app, containing: "Saved searches").tap()
        XCTAssertTrue(app.navigationBars["Saved searches"].waitForExistence(timeout: 5))
    }
}
