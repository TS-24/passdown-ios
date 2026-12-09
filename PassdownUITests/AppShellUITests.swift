import XCTest

final class AppShellUITests: DummyDataUITestCase {
    @MainActor
    func testAllTabsReachable() throws {
        let app = launchApp()
        XCTAssertTrue(app.navigationBars["Discover"].waitForExistence(timeout: 15))

        for title in ["Profile", "Discover"] {
            app.tabBars.buttons[title].tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 2), "\(title) tab did not show its title")
        }

        app.openFromProfile("My listings")
        app.openFromProfile("Activity")

        app.tabBars.buttons["Add"].tap()
        XCTAssertTrue(app.navigationBars["New listing"].waitForExistence(timeout: 2))
        app.navigationBars["New listing"].buttons["Close"].tap()
        // Closing without publishing returns to the tab you were on; only publishing goes to Discover.
        XCTAssertTrue(app.navigationBars["Activity"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.tabBars.buttons["Profile"].isSelected)
    }
}
