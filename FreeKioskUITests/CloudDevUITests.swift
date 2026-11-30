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
        // Set up through the first-launch screen, not launch arguments: those stay in force for the
        // whole run and would survive the wipes.
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset"]
        app.launch()
        firstLaunch(app, page: page.url("/"))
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
        let confirm = app.alerts["Enroll in Cloud Management"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.buttons["Enroll"].tap()

        // As on Android, enrolling erases the local settings: a device with no cloud config yet is
        // back at the first-launch setup, with no PIN.
        XCTAssertTrue(app.staticTexts["Enter the address of the page to display."].waitForExistence(timeout: 60),
                      "settings erased: \(app.staticTexts["enrollmentError"].exists ? app.staticTexts["enrollmentError"].label : "")")
        firstLaunch(app, page: page.url("/"))
        app.buttons["Open Settings First"].tap()
        app.buttons["Security"].tap()

        let leave = app.buttons["leaveCloud"]
        for _ in 0..<6 where !leave.isHittable { app.swipeUp() }
        XCTAssertTrue(leave.waitForExistence(timeout: 10), "still enrolled after the wipe")
        let status = app.staticTexts["cloudStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 20))
        XCTAssertTrue(status.label.hasPrefix("Last contact"), "first heartbeat accepted: \(status.label)")
        snapshot(app, "cloud-enrolled")

        if environment["FK_CLOUD_KEEP"] == nil {
            leave.tap()
            app.alerts["Leave Cloud Management"].buttons["Unenroll"].tap()
            XCTAssertTrue(app.staticTexts["Enter the address of the page to display."].waitForExistence(timeout: 30),
                          "left the cloud and erased everything")
        }
    }

    /// First-launch setup: the page, then a new PIN.
    private func firstLaunch(_ app: XCUIApplication, page: String) {
        let field = app.textFields["https://example.com"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(page)
        app.buttons["Start"].tap()
        app.enterPIN("4821")
        app.enterPIN("4821")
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
