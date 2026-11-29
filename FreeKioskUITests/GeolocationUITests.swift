import CoreLocation
import XCTest

/// A kiosk page reads the device position (a map, a store locator): iOS asks once, then the page
/// gets the position without a second web prompt.
final class GeolocationUITests: XCTestCase {
    private static let page = """
    <html><body style="font:40px sans-serif">
    <p id="s">position: pending</p>
    <script>
    navigator.geolocation.getCurrentPosition(
      p => s.textContent = 'position: ' + p.coords.latitude.toFixed(2) + ' ' + p.coords.longitude.toFixed(2),
      e => s.textContent = 'position: error ' + e.code, {timeout: 30000});
    </script></body></html>
    """

    func testPageGetsTheDevicePosition() throws {
        guard #available(iOS 27.0, *) else {
            throw XCTSkip("before iOS 27, WebKit asks each site itself")
        }
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 48.86, longitude: 2.35))
        let server = try TestServer(pages: ["/": (Self.page, false)])
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset",
                               "-general.url", server.url("/")]
        // The page starts loading behind the first-launch screens, so iOS asks at any moment.
        // The alert is in the simulator's language, not the app's.
        addUIInterruptionMonitor(withDescription: "location permission") { alert in
            // Allow Once, Allow While Using App, Don't Allow: the middle one, whatever the language.
            guard alert.buttons.count == 3 else { return false }
            alert.buttons.element(boundBy: 1).tap()
            return true
        }
        app.launch()
        app.enterPIN("4821")
        app.enterPIN("4821")
        app.buttons["Start the Kiosk"].tap()
        app.tap() // lets XCTest run the interruption monitor if the alert is up

        XCTAssertTrue(app.webViews.staticTexts["position: 48.86 2.35"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.alerts.firstMatch.exists, "no second prompt from the web page")
    }
}
