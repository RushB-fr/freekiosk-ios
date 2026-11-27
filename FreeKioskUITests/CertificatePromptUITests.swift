import XCTest

/// A page that loads fine but uses a resource on a self-signed host (a camera stream on the LAN):
/// the kiosk asks to proceed or cancel, like the Android app. Uses badssl.com, skipped offline.
final class CertificatePromptUITests: XCTestCase {
    private static let page = """
    <html><body style="font:40px sans-serif">
    <p id="s">stream: pending</p>
    <script>
    fetch('https://self-signed.badssl.com/', {mode: 'no-cors', cache: 'no-store'})
      .then(() => s.textContent = 'stream: ok').catch(() => s.textContent = 'stream: failed');
    </script></body></html>
    """

    private func status(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.webViews.staticTexts[text]
    }

    func testProceedTrustsTheCertificate() throws {
        let server = try TestServer(pages: ["/": (Self.page, false)])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset",
                               "-general.url", server.url("/")]
        app.launch()
        app.enterPIN("4821")
        app.enterPIN("4821")
        app.buttons["Start the Kiosk"].tap()

        XCTAssertTrue(status(app, "stream: failed").waitForExistence(timeout: 20))
        let prompt = app.alerts["SSL Certificate Warning"]
        guard prompt.waitForExistence(timeout: 5) else {
            throw XCTSkip("no certificate challenge: badssl.com unreachable from the simulator?")
        }
        XCTAssertTrue(prompt.staticTexts.containing(NSPredicate(format: "label CONTAINS 'self-signed.badssl.com'"))
            .firstMatch.exists)
        prompt.buttons["Proceed & Remember"].tap()

        XCTAssertTrue(status(app, "stream: ok").waitForExistence(timeout: 20), "the page reloads and the stream works")
    }

    func testCancelIsNotAskedAgain() throws {
        let server = try TestServer(pages: ["/": (Self.page, false)])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset",
                               "-general.url", server.url("/")]
        app.launch()
        app.enterPIN("4821")
        app.enterPIN("4821")
        app.buttons["Start the Kiosk"].tap()

        let prompt = app.alerts["SSL Certificate Warning"]
        guard prompt.waitForExistence(timeout: 20) else {
            throw XCTSkip("no certificate challenge: badssl.com unreachable from the simulator?")
        }
        prompt.buttons["Cancel"].tap()
        XCTAssertTrue(prompt.waitForNonExistence(timeout: 5))
        XCTAssertFalse(prompt.waitForExistence(timeout: 5), "not asked again for the same certificate")
    }

    func testAcceptAllCertificatesLoadsWithoutAsking() throws {
        let server = try TestServer(pages: ["/": (Self.page, false)])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset",
                               "-general.url", server.url("/"), "-ios.acceptAllCertificates", "YES"]
        app.launch()
        app.enterPIN("4821")
        app.enterPIN("4821")
        app.buttons["Start the Kiosk"].tap()

        let loaded = status(app, "stream: ok").waitForExistence(timeout: 20)
        if !loaded, status(app, "stream: failed").exists, !app.alerts.firstMatch.exists {
            throw XCTSkip("badssl.com unreachable from the simulator?")
        }
        XCTAssertTrue(loaded)
        XCTAssertFalse(app.alerts["SSL Certificate Warning"].exists)
    }
}
