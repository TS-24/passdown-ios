import XCTest

/// Dummy data takes any password and confirms the email the moment the student checks, so these
/// cover the screens. `FirebaseEmulatorUITests` and `FirebaseServicesTests` cover real sign-in.
final class StudentSignUpUITests: DummyDataUITestCase {
    @MainActor
    func testHappyPath() {
        let app = launchApp(["-uiTestSignedOut"])
        app.enterSchoolEmail("ava.new@northlake.edu", password: "correct horse")

        XCTAssertTrue(app.staticTexts["Check your inbox"].waitForExistence(timeout: 5))
        app.declineSavingThePassword()
        app.buttons["I've confirmed my email"].tap()
        app.completeProfile(firstName: "Ava", lastInitial: "L")

        XCTAssertTrue(app.staticTexts["You're campus verified"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Welcome, Ava.")).firstMatch.exists)
        app.buttons["Start exploring"].tap()
        XCTAssertTrue(app.navigationBars["Discover"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testForgotPasswordSaysALinkIsOnItsWay() {
        let app = launchApp(["-uiTestSignedOut"])
        app.buttons["Get started"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "I'm a student")).firstMatch.tap()
        let emailField = app.textFields["School email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.tap()
        emailField.typeText("ava@northlake.edu")

        // With the keyboard up, the link sits under the Continue bar until the form scrolls.
        app.staticTexts["Sign in with your school email"].swipeUp()
        app.buttons["Forgot password?"].tap()

        let confirmation = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "link to reset")).firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Check your inbox"].exists)
    }

    @MainActor
    func testNonCampusEmailIsRejected() {
        let app = launchApp(["-uiTestSignedOut"])
        app.enterSchoolEmail("ava@gmail.com", password: "correct horse")

        let error = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "school email")).firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Check your inbox"].exists)
    }
}
