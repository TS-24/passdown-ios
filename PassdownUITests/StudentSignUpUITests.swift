import XCTest

/// Dummy data accepts any 6-digit code, so these cover the screens, not code checking
/// (`OnboardingViewModelTests` covers the invalid-code state).
final class StudentSignUpUITests: DummyDataUITestCase {
    @MainActor
    func testHappyPath() {
        let app = launchApp(["-uiTestSignedOut"])

        app.buttons["Get started"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "I'm a student")).firstMatch.tap()
        let emailField = app.textFields["School email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.tap()
        emailField.typeText("ava.new@northlake.edu")
        app.buttons["Send code"].tap()

        let codeField = app.textFields["Verification code"]
        XCTAssertTrue(codeField.waitForExistence(timeout: 5))
        codeField.tap()
        codeField.typeText("123456")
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
    }

    @MainActor
    func testNonCampusEmailIsRejected() {
        let app = launchApp(["-uiTestSignedOut"])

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
}
