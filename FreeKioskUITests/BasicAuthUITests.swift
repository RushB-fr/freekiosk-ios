import XCTest

/// Website authentication (#25): a 401 page loads once the administrator enters the credentials.
final class BasicAuthUITests: XCTestCase {
    func testCredentialsFromTheSettingsOpenAProtectedPage() throws {
        let server = try TestServer(pages: ["/secret": ("<h1>SECRET PAGE</h1>", false)],
                                    protected: ["/secret": "kiosk:s3cret"])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset",
                               "-general.url", server.url("/secret"), "-security.returnTapTimeout", "5000"]
        app.launch()
        for _ in 0..<2 {
            let field = app.secureTextFields["pinField"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText("4821")
            app.buttons["validatePIN"].tap()
        }
        // Behind the welcome screen the kiosk already tried the page: 401 without credentials.
        XCTAssertTrue(app.webViews.staticTexts["UNAUTHORIZED"].waitForExistence(timeout: 10), "401 without credentials")
        // Straight to the settings (the tap gesture has its own tests).
        app.buttons["Open Settings First"].tap()
        let username = app.textFields["Leave empty to disable"]
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<4 where !username.isHittable { scroll.swipeUp() }
        username.tap()
        username.typeText("kiosk")
        let password = app.secureTextFields["basicAuthPassword"]
        password.tap()
        // Return closes the keyboard, which would otherwise hide Save on iPad.
        password.typeText("s3cret\n")
        let save = app.buttons["Save"]
        for _ in 0..<8 where !save.isHittable { scroll.swipeUp() }
        save.tap()

        let loaded = app.webViews.staticTexts["SECRET PAGE"].waitForExistence(timeout: 10)
        if !loaded {
            print("DIAGAUTH log=\(server.log)")
            print("DIAGAUTH tree=" + String(app.debugDescription.prefix(2500)))
        }
        XCTAssertTrue(loaded, "the page loads with the credentials")
    }
}
