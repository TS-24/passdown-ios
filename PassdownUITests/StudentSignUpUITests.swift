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
    func testNonCampusEmailIsRejected() {
        let app = launchApp(["-uiTestSignedOut"])
        app.enterSchoolEmail("ava@gmail.com", password: "correct horse")

        let error = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "school email")).firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Check your inbox"].exists)
    }
}
