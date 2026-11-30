import XCTest

/// Enrolls the app in a real FreeKiosk Cloud and checks the link holds. Needs a server and an
/// enrollment token, so it only runs when given them:
///
///     TEST_RUNNER_FK_CLOUD_URL=https://dev.freekiosk.app TEST_RUNNER_FK_CLOUD_TOKEN=123456 xcodebuild test ...
///
/// Never point it at a cloud with real customers: it creates a device in the token's organization.
final class CloudDevUITests: XCTestCase {
    func testEnrollHeartbeatAndLeave() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let server = environment["FK_CLOUD_URL"], let token = environment["FK_CLOUD_TOKEN"] else {
            throw XCTSkip("set FK_CLOUD_URL and FK_CLOUD_TOKEN to enroll in a test cloud")
        }
        let page = try TestServer(pages: ["/": ("<html><body><p>KIOSK PAGE</p></body></html>", false)])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset",
                               "-general.url", page.url("/")]
        app.launch()
        app.enterPIN("4821")
        app.enterPIN("4821")
        app.buttons["Open Settings First"].tap()
        app.buttons["Security"].tap()

        let enroll = app.buttons["enrollDevice"]
        for _ in 0..<6 where !enroll.isHittable { app.swipeUp() }
        let url = app.textFields["https://cloud.freekiosk.app"]
        url.tap()
        url.press(forDuration: 1.2)
        if app.menuItems["Select All"].waitForExistence(timeout: 2) { app.menuItems["Select All"].tap() }
        url.typeText(server)
        let field = app.textFields["A1B2C3"]
        field.tap()
        field.typeText(token)
        enroll.tap()

        let leave = app.buttons["leaveCloud"]
        XCTAssertTrue(leave.waitForExistence(timeout: 20),
                      "enrolled: \(app.staticTexts["enrollmentError"].exists ? app.staticTexts["enrollmentError"].label : "")")
        let status = app.staticTexts["cloudStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 20))
        XCTAssertTrue(status.label.hasPrefix("Last contact"), "first heartbeat accepted: \(status.label)")
        snapshot(app, "cloud-enrolled")

        if environment["FK_CLOUD_KEEP"] == nil {
            leave.tap()
            app.alerts["Leave Cloud Management"].buttons["Unenroll"].tap()
            XCTAssertTrue(app.buttons["enrollDevice"].waitForExistence(timeout: 30), "left the cloud")
        }
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
