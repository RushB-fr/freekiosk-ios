import XCTest

/// "Reset All Settings" in the Security tab: back to the first launch, PIN included (as on Android).
final class ResetUITests: XCTestCase {
    func testResetReturnsToTheFirstLaunch() throws {
        let server = try TestServer(pages: ["/": ("<html><body><p>KIOSK PAGE</p></body></html>", false)])
        let app = XCUIApplication()
        // Set up through the first-launch screen, not launch arguments: those stay in force for the
        // whole run and would come back after the reset.
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset"]
        app.launch()
        let setupField = app.textFields["https://example.com"]
        XCTAssertTrue(setupField.waitForExistence(timeout: 10))
        setupField.tap()
        setupField.typeText(server.url("/"))
        app.buttons["Start"].tap()
        app.enterPIN("4821")
        app.enterPIN("4821")
        app.buttons["Open Settings First"].tap()
        app.buttons["Security"].tap()

        let reset = app.buttons["resetAllSettings"]
        for _ in 0..<6 where !reset.isHittable { app.swipeUp() }
        reset.tap()
        let alert = app.alerts["Reset"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(reset.exists, "cancel keeps everything")

        reset.tap()
        alert.buttons["Reset"].tap()
        XCTAssertTrue(app.staticTexts["Enter the address of the page to display."].waitForExistence(timeout: 10),
                      "first-launch setup")

        // The old PIN is gone: after a new address, a new PIN is asked for.
        let field = app.textFields["https://example.com"]
        field.tap()
        field.typeText(server.url("/"))
        app.buttons["Start"].tap()
        XCTAssertTrue(app.staticTexts["Choose a PIN Code"].waitForExistence(timeout: 10))
    }
}
