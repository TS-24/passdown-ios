import XCTest

final class CommunityJoinUITests: DummyDataUITestCase {
    /// A new member joins with Jordan's invite and waits for a moderator. Linda, already approved,
    /// signs in and sees only listings shared with the community.
    @MainActor
    func testInviteThenWaitThenSignIn() throws {
        let app = launchApp()
        signOut(app)

        app.buttons["Get started"].tap()
        XCTAssertTrue(app.staticTexts["How will you join?"].waitForExistence(timeout: 5))
        snapshot("account-type")
        button(app, startingWith: "I'm a community member").tap()

        let code = app.textFields["Invite code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        code.tap()
        code.typeText("passdwn234")
        snapshot("community-invite")
        app.buttons["Continue"].tap()

        XCTAssertTrue(element(app, containing: "Jordan M. invited you").waitForExistence(timeout: 5))
        // Return on the password creates the account, as the keyboard's Go key says.
        enterAccount(app, email: "dana@example.com", thenReturn: true)

        XCTAssertTrue(app.staticTexts["Check your inbox"].waitForExistence(timeout: 5))
        app.declineSavingThePassword()
        app.buttons["I've confirmed my email"].tap()

        let firstName = app.textFields["First name"]
        XCTAssertTrue(firstName.waitForExistence(timeout: 5))
        firstName.tap()
        firstName.typeText("Dana")
        let lastInitial = app.textFields["Last initial"]
        lastInitial.tap()
        lastInitial.typeText("K")
        app.buttons["Continue"].tap()

        XCTAssertTrue(app.staticTexts["Waiting for approval"].waitForExistence(timeout: 5))
        snapshot("community-pending")
        app.buttons["Check status"].tap()
        XCTAssertTrue(app.staticTexts["Waiting for approval"].waitForExistence(timeout: 5))

        // Back to the account choice, then sign in as Linda, whom a moderator approved.
        app.navigationBars.buttons.firstMatch.tap()
        button(app, startingWith: "I'm a community member").tap()
        let signIn = app.buttons["Already joined? Sign in"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 5))
        signIn.tap()
        enterAccount(app, email: "linda@example.com")
        app.buttons["Sign in"].tap()

        XCTAssertTrue(app.staticTexts["You're verified"].waitForExistence(timeout: 5))
        app.declineSavingThePassword()
        snapshot("community-verified")
        app.buttons["Explore community listings"].tap()

        XCTAssertTrue(app.staticTexts["Shared nearby"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.tabBars.buttons.count, 2, "Community members get Discover and Profile only")
        XCTAssertFalse(app.tabBars.buttons["Add"].exists, "Community members can't list")
        XCTAssertFalse(element(app, containing: "Area rug, 5x8").exists, "A Campus Only listing leaked to a community member")
        snapshot("community-feed")
    }

    /// Jordan creates an invite link from Profile, which uses one of his two this month.
    @MainActor
    func testStudentCreatesAnInvite() throws {
        let app = launchApp()
        app.openFromProfile("Invite a neighbor")
        XCTAssertTrue(element(app, containing: "2 of 2 invites left this month").waitForExistence(timeout: 5))

        app.buttons["Create invite link"].tap()

        XCTAssertTrue(element(app, containing: "1 of 2 invites left this month").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Share invite link"].exists)
        snapshot("invite-created")
    }

    /// Jordan opens a shared listing's visibility and sees the community copy.
    @MainActor
    func testVisibilityScreen() throws {
        let app = launchApp()
        app.openFromProfile("My listings")
        let monitor = element(app, containing: "24\" monitor")
        XCTAssertTrue(monitor.waitForExistence(timeout: 5))
        monitor.tap()
        app.buttons["Listing options"].tap()
        app.buttons["Visibility"].tap()
        XCTAssertTrue(element(app, containing: "Verified community members can see this listing").waitForExistence(timeout: 5))
        snapshot("visibility")
    }

    /// Next on the email moves to the password, which can sit under the button bar while the keyboard is up.
    @MainActor
    private func enterAccount(_ app: XCUIApplication, email: String, thenReturn: Bool = false) {
        let emailField = app.textFields["Email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.tap()
        emailField.typeText(email + "\n")
        app.secureTextFields["Password"].typeText("correct horse" + (thenReturn ? "\n" : ""))
    }

    @MainActor
    private func signOut(_ app: XCUIApplication) {
        XCTAssertTrue(app.tabBars.buttons["Profile"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Profile"].tap()
        app.scrollTo(app.buttons["Sign out"]).tap()
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 5))
    }
}
