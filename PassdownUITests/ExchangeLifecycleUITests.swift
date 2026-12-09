import XCTest

final class ExchangeLifecycleUITests: DummyDataUITestCase {
    /// Seller side: accept Sam's ottoman, chat, mark Passed Down, and see the count go up.
    @MainActor
    func testAcceptChatComplete() throws {
        let app = launchApp()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("fridge")
        element(app, containing: "Mini fridge, 3.1 cu ft").tap()
        app.buttons["View offers (4)"].tap()
        element(app, containing: "Storage ottoman").tap()
        app.buttons["Accept offer"].tap()

        app.buttons["Open chat with Sam"].tap()
        XCTAssertTrue(app.navigationBars["Sam R."].waitForExistence(timeout: 5))
        let composer = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == %@", "Message Sam")).firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        composer.tap()
        composer.typeText("Student Union lobby at 3?")
        app.buttons["Send"].tap()
        XCTAssertTrue(element(app, containing: "Sounds good, see you then!").waitForExistence(timeout: 6), "The other side's reply didn't stream in")
        snapshot("chat")
        // The keyboard stays up after Send and covers the tab bar, so leave the chat before switching tabs.
        app.navigationBars["Sam R."].buttons.firstMatch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The keyboard is still covering the tab bar")

        app.openFromProfile("My listings")
        let markPassedDown = app.buttons["Mark Passed Down"].firstMatch
        XCTAssertTrue(markPassedDown.waitForExistence(timeout: 5))
        snapshot("my-listings-completion")
        markPassedDown.tap()
        XCTAssertTrue(app.staticTexts["Passed down."].waitForExistence(timeout: 5))
        snapshot("passed-down")
        app.buttons["View completed items"].tap()
        XCTAssertTrue(element(app, containing: "useful items found another home").waitForExistence(timeout: 5))
        snapshot("my-listings-completed")

        app.showProfile()
        XCTAssertTrue(element(app, containing: "exchanges").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, containing: "2").exists)
        snapshot("profile")
    }

    /// A notification's link and a passdown:// URL use the same router.
    @MainActor
    func testLinksOpenTheRightScreen() throws {
        let app = launchApp()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))

        app.open(try XCTUnwrap(URL(string: "passdown://chat/66666666-6666-4666-8666-000000000001")))
        XCTAssertTrue(app.navigationBars["Marcus T."].waitForExistence(timeout: 5), "Chat link didn't open the fan chat")
        snapshot("link-chat")

        app.open(try XCTUnwrap(URL(string: "passdown://listing/44444444-4444-4444-8444-000000000011")))
        XCTAssertTrue(app.buttons["Request to buy for $15"].waitForExistence(timeout: 5), "Listing link didn't open the chair")
    }
}
