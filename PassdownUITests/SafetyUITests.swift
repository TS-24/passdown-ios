import XCTest

final class SafetyUITests: DummyDataUITestCase {
    /// Reporting with block hides that person's chat and listings everywhere.
    @MainActor
    func testReportAndBlockFromChat() throws {
        let app = launchApp()
        openChat(app, with: "Marcus T.")

        app.navigationBars.buttons["Report Marcus"].tap()
        XCTAssertTrue(app.staticTexts["What happened?"].waitForExistence(timeout: 5))
        button(app, startingWith: "Suspected scam").tap()
        snapshot("report")
        app.buttons["Send report and block"].tap()
        XCTAssertTrue(app.staticTexts["Report received"].waitForExistence(timeout: 5))
        snapshot("report-received")
        app.buttons["Done"].tap()

        XCTAssertTrue(app.navigationBars["Activity"].waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, containing: "Marcus T.").waitForExistence(timeout: 2), "Blocked person's chat still listed")
        app.tabBars.buttons["Discover"].tap()
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("lamp")
        XCTAssertFalse(element(app, containing: "Adjustable desk lamp").waitForExistence(timeout: 3), "Blocked person's listing still in the feed")
    }

    /// The chat reminds both people of the pickup spot from the listing, either can hide it, and there's no meetup planner.
    @MainActor
    func testChatRemindsOfListedPickupSpot() throws {
        // An empty list as a launch argument outranks a reminder hidden on an earlier run.
        let app = launchApp(["-hiddenPickupReminderChatIDs", "()"])
        openChat(app, with: "Chris P.")

        XCTAssertTrue(element(app, containing: "Pickup at").waitForExistence(timeout: 5), "No pickup reminder in the chat")
        XCTAssertTrue(element(app, containing: "Pick up by").exists, "The reminder doesn't show the listed pickup time")
        XCTAssertFalse(element(app, containing: "Plan a public meetup").exists, "The old meetup card is still there")
        snapshot("chat-pickup-reminder")

        app.buttons["Hide pickup reminder"].tap()
        XCTAssertTrue(element(app, containing: "Pickup at").waitForNonExistence(timeout: 5), "The reminder didn't hide")
        XCTAssertTrue(element(app, containing: "West Dorms").exists, "The header lost the pickup spot")
        snapshot("chat-pickup-reminder-hidden")

        app.buttons["More actions"].tap()
        XCTAssertTrue(app.buttons["Report"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Plan a meetup"].exists, "The meetup planner is still in the menu")
    }

    /// Jordan rates Noah for the textbook they already passed down.
    @MainActor
    func testRateExchange() throws {
        let app = launchApp()
        app.tabBars.buttons["Profile"].tap()
        let rate = app.scrollTo(element(app, containing: "Rate Noah K."))
        XCTAssertTrue(rate.exists)
        rate.tap()

        XCTAssertTrue(element(app, containing: "How was your exchange with Noah").waitForExistence(timeout: 5))
        app.buttons.matching(identifier: "star").element(boundBy: 4).tap()
        snapshot("rating")
        app.buttons["Publish rating"].tap()
        XCTAssertTrue(app.staticTexts["Thanks for sharing."].waitForExistence(timeout: 5))
        snapshot("rating-done")
        app.buttons["Done"].tap()
        XCTAssertFalse(element(app, containing: "Rate Noah K.").waitForExistence(timeout: 2), "A rated exchange is still asking to be rated")
    }

    @MainActor
    private func openChat(_ app: XCUIApplication, with name: String) {
        app.openFromProfile("Activity")
        // Accepted exchanges sit under "Ready for pickup", named by first name in plain sentences.
        let firstName = String(name.prefix { $0 != " " })
        let row = app.scrollTo(app.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "\(firstName)'s", "\(firstName) accepted")).firstMatch)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
    }
}
