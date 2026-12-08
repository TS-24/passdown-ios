import XCTest

/// Base for UI tests that run on in-memory dummy data, so they need no Supabase stack.
/// Each launch starts from the same seeded story, signed in as Jordan.
class DummyDataUITestCase: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func launchApp(_ extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-dummyData", "-disableNotificationPrompt"] + extraArguments
        app.launch()
        return app
    }

    /// Keeps a screenshot in the test results, for checking screens against the design. When
    /// `TEST_RUNNER_PASSDOWN_SNAPSHOT_DIR` is set for xcodebuild, it is also saved there as a PNG.
    @MainActor
    func snapshot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let directory = ProcessInfo.processInfo.environment["PASSDOWN_SNAPSHOT_DIR"] else { return }
        do {
            try screenshot.pngRepresentation.write(to: URL(filePath: directory).appending(path: "\(name).png"))
        } catch {
            XCTFail("Saving snapshot \(name) failed: \(error)")
        }
    }

    /// Cards and rows combine their children, so their text lives in one label.
    @MainActor
    func element(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor
    func button(_ app: XCUIApplication, startingWith title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }
}
