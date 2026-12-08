import XCTest

final class OfferFlowUITests: DummyDataUITestCase {
    /// Seller side: Jordan compares the fridge's four offers and accepts Sam's ottoman.
    @MainActor
    func testCompareOffersThenAccept() throws {
        let app = launchApp()
        openListing(app, search: "fridge", title: "Mini fridge, 3.1 cu ft")

        app.buttons["View offers (4)"].tap()
        XCTAssertTrue(app.navigationBars["Offer Board"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, containing: "Desk lamp").exists || element(app, containing: "Adjustable desk lamp").exists)
        snapshot("offer-board")

        element(app, containing: "Storage ottoman").tap()
        XCTAssertTrue(app.buttons["Accept offer"].waitForExistence(timeout: 5))
        snapshot("offer-detail")
        app.buttons["Accept offer"].tap()

        XCTAssertTrue(element(app, containing: "is your match").waitForExistence(timeout: 5))
        snapshot("accepted")
        app.buttons["Back to offers"].tap()
        XCTAssertTrue(element(app, containing: "You accepted Sam R.").waitForExistence(timeout: 5))
        snapshot("offer-board-accepted")
    }

    /// Bidder side: Jordan offers the monitor plus $10 for Marcus's lamp, then finds it pending in Activity.
    @MainActor
    func testSendMixedOffer() throws {
        let app = launchApp()
        openListing(app, search: "lamp", title: "Adjustable desk lamp")

        app.buttons["Make an offer"].tap()
        let monitor = button(app, startingWith: "24\" monitor")
        XCTAssertTrue(monitor.waitForExistence(timeout: 5))
        monitor.tap()
        let cash = app.textFields["Cash amount in dollars"]
        cash.tap()
        cash.typeText("10")
        snapshot("offer-builder")
        app.buttons["Review offer"].tap()

        XCTAssertTrue(app.buttons["Submit offer"].waitForExistence(timeout: 5))
        snapshot("offer-review")
        app.buttons["Submit offer"].tap()
        XCTAssertTrue(element(app, containing: "Offer sent").waitForExistence(timeout: 5))

        app.openFromProfile("Activity")
        XCTAssertTrue(app.scrollTo(element(app, containing: "You offered your 24\" monitor with HDMI cable + $10 for Marcus's adjustable desk lamp")).exists)
        XCTAssertTrue(element(app, containing: "Waiting for a reply").exists)
        snapshot("activity-sent")
    }

    @MainActor
    func testClaimFreeListing() throws {
        let app = launchApp()
        openListing(app, search: "caddy", title: "Shower caddy")

        app.buttons["Claim for free"].tap()
        XCTAssertTrue(element(app, containing: "Claim request sent").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Waiting for Chris"].exists)
        snapshot("claim-sent")
    }

    @MainActor
    private func openListing(_ app: XCUIApplication, search query: String, title: String) {
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(query)
        let card = element(app, containing: title)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
    }
}
