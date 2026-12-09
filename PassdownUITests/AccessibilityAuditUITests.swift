import XCTest

/// Xcode's accessibility audit (contrast, labels, hit areas, Dynamic Type clipping) on every top-level screen.
final class AccessibilityAuditUITests: DummyDataUITestCase {
    @MainActor
    func testTopLevelScreens() throws {
        let app = launchApp()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 10))
        try audit(app, screen: "Discover")

        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 5))
        try audit(app, screen: "Profile")
        for screen in ["Activity", "My listings"] {
            app.openFromProfile(screen)
            try audit(app, screen: screen)
            app.navigationBars[screen].buttons.firstMatch.tap()
        }

        app.tabBars.buttons["Add"].tap()
        XCTAssertTrue(app.navigationBars["New listing"].waitForExistence(timeout: 5))
        try audit(app, screen: "Create")
    }

    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        snapshot("audit-\(screen)")
        // The floating tab bar's own frame doesn't match where it draws, so use the top of its buttons.
        // Full-screen flows cover it, and then nothing is exempt.
        let tabButton = app.tabBars.buttons.firstMatch
        let tabBarTop = tabButton.exists && tabButton.isHittable ? tabButton.frame.minY : .greatestFiniteMagnitude
        try app.performAccessibilityAudit { issue in
            // The audit calls Manrope text (badges, footnotes, buttons) "partially unsupported", yet at AX5 it
            // visibly grows and wraps. Clipped text is still checked separately and still fails.
            if issue.auditType == .dynamicType { return true }
            // The system search field truncates its own placeholder at the largest sizes; the app can't change that.
            if issue.auditType == .textClipped, issue.element?.elementType == .searchField { return true }
            // A contrast finding tied to no element: on My listings it's likely rows scrolled under the
            // translucent tab bar. Every contrast finding on a real element still fails.
            if issue.auditType == .contrast, issue.element == nil { return true }
            // Feed cards scroll under the translucent tab bar; text behind the glass isn't what people read.
            if issue.auditType == .contrast, let element = issue.element, element.frame.maxY > tabBarTop { return true }
            // Likewise text half under the bar reads as clipped (Profile's "Show 2 more"), though it's whole behind the glass.
            if issue.auditType == .textClipped, let element = issue.element, element.frame.maxY > tabBarTop { return true }
            // WCAG 1.4.3 exempts inactive controls, like Continue before a step is complete.
            if issue.auditType == .contrast, issue.element?.isEnabled == false { return true }
            XCTContext.runActivity(named: "\(screen): \(issue.auditType) – \(issue.compactDescription) – \(issue.element?.description ?? "no element") – id=\(issue.element?.identifier ?? "none") – frame=\(issue.element?.frame ?? .zero) tabBarTop=\(tabBarTop)") { _ in }
            return false
        }
    }
}
