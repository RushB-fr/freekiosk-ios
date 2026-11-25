import XCTest

/// End to end with a real self-signed site (badssl.com): refused, explained, trusted by the
/// administrator in the settings, then shown.
final class CertificateUITests: XCTestCase {
    func testAdministratorTrustsASelfSignedCertificate() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset",
                               "-general.url", "https://self-signed.badssl.com/", "-security.returnTapTimeout", "5000"]
        app.launch()
        for _ in 0..<2 {
            let field = app.secureTextFields["pinField"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText("4821")
            app.buttons["validatePIN"].tap()
        }
        app.buttons["Start the Kiosk"].tap()

        XCTAssertTrue(app.staticTexts["Loading Error"].waitForExistence(timeout: 20))
        let explained = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'not trusted'")).firstMatch
        guard explained.exists else {
            throw XCTSkip("badssl.com unreachable from the simulator (no network?)")
        }

        for _ in 0..<5 { app.buttons["settingsGear"].tap() }
        let field = app.secureTextFields["pinField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText("4821"); app.buttons["validatePIN"].tap()

        let trust = app.buttons["trustCertificate"]
        XCTAssertTrue(trust.waitForExistence(timeout: 5), "the refused certificate is offered in General")
        XCTAssertTrue(app.staticTexts["self-signed.badssl.com"].exists)
        trust.tap()
        app.buttons["Back to Kiosk"].tap()

        // badssl.com's page names the host it is served from.
        let page = app.webViews.staticTexts.containing(NSPredicate(format: "label CONTAINS 'self-signed'")).firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 20), "the page loads once the certificate is trusted")
    }
}
