import XCTest

/// Offers on my listings sit at the top of Profile, one tap from Accept or Decline (tester feedback: they were hard to find).
final class ProfileNeedsResponseUITests: DummyDataUITestCase {
    @MainActor
    func testWaitingOfferIsAnsweredFromProfile() throws {
        let app = launchApp()
        app.showProfile()

        XCTAssertTrue(element(app, containing: "Needs your response").waitForExistence(timeout: 5))
        snapshot("profile-needs-response")
        let ava = element(app, containing: "Ava offered $28")
        XCTAssertTrue(ava.exists)
        XCTAssertTrue(element(app, containing: "Needs your response, 5").exists)
        // Activity, right under the card, is the one way to every offer; the card doesn't repeat it.
        XCTAssertFalse(element(app, containing: "See all").exists)

        ava.tap()
        let decline = app.buttons["Decline"]
        XCTAssertTrue(decline.waitForExistence(timeout: 5))
        decline.tap()

        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, containing: "Needs your response, 4").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, containing: "Ava offered $28").exists)
    }


    /// Gesture: swipe an offer left and decline it without opening it.
    @MainActor
    func testSwipeToDeclineFromProfile() throws {
        let app = launchApp()
        app.showProfile()

        let ava = element(app, containing: "Ava offered $28")
        XCTAssertTrue(ava.waitForExistence(timeout: 5))
        ava.swipeLeft()
        let decline = app.buttons["Decline"]
        XCTAssertTrue(decline.waitForExistence(timeout: 2))
        XCTAssertTrue(app.navigationBars["Profile"].exists, "The swipe opened the offer instead of revealing Decline")
        XCTAssertFalse(app.buttons["Accept offer"].exists, "That Decline belongs to the Review screen, not the swipe")
        decline.tap()

        XCTAssertTrue(element(app, containing: "Needs your response, 4").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, containing: "Ava offered $28").exists)
        XCTAssertTrue(app.navigationBars["Profile"].exists, "Declining from the card stays on Profile")
    }

    /// Offers past the first three open in place on Profile.
    @MainActor
    func testShowMoreRevealsTheRest() throws {
        let app = launchApp()
        app.showProfile()

        XCTAssertTrue(element(app, containing: "Needs your response, 5").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, containing: "Linda offered $40").exists)
        let showMore = app.scrollTo(app.buttons["Show 2 more"])
        XCTAssertTrue(showMore.exists)
        showMore.tap()

        XCTAssertTrue(app.scrollTo(element(app, containing: "Linda offered $40")).exists)
        XCTAssertTrue(app.scrollTo(app.buttons["Show less"]).exists)
    }
}
