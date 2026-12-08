import XCTest

/// Runs against the local Supabase stack (`supabase start`).
final class StudentSignUpUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testHappyPath() async throws {
        let email = "uitest-\(UUID().uuidString.prefix(8).lowercased())@northlake.edu"
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSignedOut"]
        app.launch()

        app.buttons["Get started"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "I'm a student")).firstMatch.tap()
        let emailField = app.textFields["School email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.tap()
        emailField.typeText(email)
        app.buttons["Send code"].tap()

        let code = try await MailpitClient.latestCode(for: email)
        let codeField = app.textFields["Verification code"]
        XCTAssertTrue(codeField.waitForExistence(timeout: 5))
        codeField.tap()
        codeField.typeText(code)
        app.buttons["Verify"].tap()

        let firstName = app.textFields["First name"]
        XCTAssertTrue(firstName.waitForExistence(timeout: 10))
        firstName.tap()
        firstName.typeText("Ava")
        let lastInitial = app.textFields["Last initial"]
        lastInitial.tap()
        lastInitial.typeText("L")
        app.buttons["Continue"].tap()

        XCTAssertTrue(app.staticTexts["You're campus verified"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Welcome, Ava.")).firstMatch.exists)
        app.buttons["Start exploring"].tap()
        XCTAssertTrue(app.navigationBars["Discover"].waitForExistence(timeout: 5))

        // A relaunch restores the session straight to Discover.
        app.terminate()
        app.launchArguments = ["-uiTestRelaunch"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Discover"].waitForExistence(timeout: 15))
    }

    @MainActor
    func testNonCampusEmailIsRejected() async throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSignedOut"]
        app.launch()

        app.buttons["Get started"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "I'm a student")).firstMatch.tap()
        let emailField = app.textFields["School email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.tap()
        emailField.typeText("ava@gmail.com")
        app.buttons["Send code"].tap()

        let error = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "school email")).firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        XCTAssertFalse(app.textFields["Verification code"].exists)
    }

    @MainActor
    func testWrongCodeShowsInvalidState() async throws {
        let email = "uitest-\(UUID().uuidString.prefix(8).lowercased())@northlake.edu"
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSignedOut"]
        app.launch()

        app.buttons["Get started"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "I'm a student")).firstMatch.tap()
        let emailField = app.textFields["School email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.tap()
        emailField.typeText(email)
        app.buttons["Send code"].tap()

        let realCode = try await MailpitClient.latestCode(for: email)
        let wrongCode = realCode == "000000" ? "111111" : "000000"
        let codeField = app.textFields["Verification code"]
        codeField.tap()
        codeField.typeText(wrongCode)
        app.buttons["Verify"].tap()

        XCTAssertTrue(app.staticTexts["Invalid code"].waitForExistence(timeout: 10))
        app.buttons["Try again"].tap()
        XCTAssertFalse(app.staticTexts["Invalid code"].exists)
    }
}
