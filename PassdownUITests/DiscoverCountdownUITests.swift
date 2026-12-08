import XCTest

/// Timer: listings closing within a day show a live countdown on Discover.
final class DiscoverCountdownUITests: DummyDataUITestCase {
    @MainActor
    func testClosingSoonListingCountsDown() throws {
        let app = launchApp()
        XCTAssertTrue(app.navigationBars["Discover"].waitForExistence(timeout: 15))

        let countdown = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Closes in")).firstMatch
        XCTAssertTrue(app.scrollTo(countdown).exists, "No listing shows a countdown")
        snapshot("discover-countdown")
    }
}
