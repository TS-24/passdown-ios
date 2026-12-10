import XCTest

final class SavedSearchesUITests: DummyDataUITestCase {
    @MainActor
    func testSavedSearchShowsNewMatchesAndReruns() throws {
        let app = launchApp()
        openSavedSearches(app)

        let furniture = element(app, containing: "Furniture · $20 or less")
        XCTAssertTrue(furniture.waitForExistence(timeout: 5))
        XCTAssertTrue(furniture.label.contains("3 new matches"))
        snapshot("saved-searches")
        furniture.tap()

        XCTAssertTrue(element(app, containing: "Rolling desk chair").waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(element(app, containing: "Furniture · $20 or less").label.contains("No new matches"), "Re-running should clear the count")
    }

    @MainActor
    func testSaveSearchFromResults() throws {
        let app = launchApp()
        describeAndSearch(app, "desk lamp")
        let save = app.buttons["Save search"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(app.buttons["Saved"].waitForExistence(timeout: 5))

        openSavedSearches(app)
        XCTAssertTrue(element(app, containing: "Desk lamp").waitForExistence(timeout: 5))
    }

    /// Discover's search words and filters save together, and the saved list names both.
    @MainActor
    func testSaveSearchFromDiscover() throws {
        let app = launchApp()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("lamp")
        app.buttons["Category"].tap()
        app.buttons["Decor"].tap()
        let save = app.buttons["Save search"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(app.buttons["Saved"].waitForExistence(timeout: 5))

        // The keyboard hides the tab bar.
        search.typeText("\n")
        openSavedSearches(app)
        XCTAssertTrue(element(app, containing: "Lamp · Decor").waitForExistence(timeout: 5))
    }

    @MainActor
    func testDeleteAccountSignsOut() throws {
        let app = launchApp()
        XCTAssertTrue(app.tabBars.buttons["Profile"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Profile"].tap()
        app.scrollTo(app.buttons["Delete account"]).tap()
        let password = app.alerts.secureTextFields["Password"]
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        password.tap()
        password.typeText("correct horse")
        snapshot("delete-account-confirm")
        app.alerts.buttons["Delete account"].tap()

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
