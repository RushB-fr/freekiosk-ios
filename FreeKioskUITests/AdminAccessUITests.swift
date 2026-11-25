import XCTest

/// End-to-end admin flow on a blank install: mandatory PIN, secret gesture, PIN check, settings.
final class AdminAccessUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// UI test taps are slow: allow the longest gesture time the settings offer (5 s).
    private func launch(url: String) {
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset", "-general.url", url, "-security.returnTapTimeout", "5000"]
        app.launch()
    }

    private func enterPIN(_ pin: String) {
        let field = app.secureTextFields["pinField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(pin)
        app.buttons["validatePIN"].tap()
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }

    /// Unreachable page: the error screen's gear button is the way in, as on Android.
    func testFirstSetupThenGearGestureAndPIN() {
        launch(url: "http://127.0.0.1:9/")

        // First setup: a PIN is mandatory, there is no way back.
        XCTAssertTrue(app.staticTexts["Choose a PIN Code"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Back to Kiosk"].exists)
        snapshot("1-choose-pin")
        enterPIN("4821")
        XCTAssertTrue(app.staticTexts["Confirm the PIN Code"].waitForExistence(timeout: 5))
        enterPIN("4821")
        // The PIN screen must really close (on iPad the page underneath is visible to XCUITest).
        XCTAssertTrue(app.staticTexts["Confirm the PIN Code"].waitForNonExistence(timeout: 5),
                      "PIN screen still shown after confirming")

        // Once, after the setup: how to get back to the settings, with a zone to practise.
        XCTAssertTrue(app.staticTexts["Your Kiosk Is Ready"].waitForExistence(timeout: 5))
        snapshot("2a-welcome")
        let practice = app.otherElements["tapPractice"].exists ? app.otherElements["tapPractice"] : app.buttons["tapPractice"]
        for _ in 0..<5 { practice.tap() }
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "That's it!")).firstMatch
            .waitForExistence(timeout: 3), "practice zone recognises the gesture")
        snapshot("2b-welcome-practised")
        app.buttons["Start the Kiosk"].tap()

        // Kiosk, on the error screen.
        XCTAssertTrue(app.staticTexts["Loading Error"].waitForExistence(timeout: 10))
        snapshot("2-error-screen")

        // Four taps are not enough.
        let gear = app.buttons["settingsGear"]
        for _ in 0..<4 { gear.tap() }
        XCTAssertFalse(app.staticTexts["Enter PIN Code"].waitForExistence(timeout: 2))

        // Wait for the sequence to expire, then 5 quick taps: starting the kiosk ended the
        // authorization, so the PIN is asked, as the welcome screen says.
        sleep(6)
        for _ in 0..<5 { gear.tap() }
        XCTAssertTrue(app.staticTexts["Enter PIN Code"].waitForExistence(timeout: 5))
        enterPIN("0000")
        sleep(1)
        snapshot("4-wrong-pin")
        XCTAssertTrue(app.staticTexts["Incorrect PIN. 4 attempts remaining"].waitForExistence(timeout: 5))
        enterPIN("4821")
        XCTAssertTrue(app.staticTexts["Guided Access Off"].waitForExistence(timeout: 5))
        snapshot("3-settings-general")

        app.buttons["Display"].tap()
        XCTAssertTrue(app.staticTexts["Web Page Zoom"].waitForExistence(timeout: 5))
        snapshot("5-settings-display")
        app.buttons["Security"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "How to Lock This")).firstMatch
            .waitForExistence(timeout: 5),
                      "Guided Access is off in the simulator: the guide is shown")
        XCTAssertTrue(app.staticTexts["Turn on Guided Access"].exists)
        snapshot("6-settings-security")
    }

    /// The whole flow in French: key texts translated, a screenshot per screen for review.
    func testFrenchScreens() {
        app.launchArguments = ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR", "-uiTestingReset",
                               "-general.url", "http://127.0.0.1:9/", "-security.returnTapTimeout", "5000"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Choisissez un code PIN"].waitForExistence(timeout: 5))
        snapshot("fr-1-pin")
        enterPIN("4821")
        XCTAssertTrue(app.staticTexts["Confirmez le code PIN"].waitForExistence(timeout: 5))
        enterPIN("4821")
        XCTAssertTrue(app.staticTexts["Votre kiosque est prêt"].waitForExistence(timeout: 5))
        snapshot("fr-2-welcome")
        app.buttons["Démarrer le kiosque"].tap()

        XCTAssertTrue(app.staticTexts["Erreur de chargement"].waitForExistence(timeout: 10))
        snapshot("fr-3-error")
        let gear = app.buttons["settingsGear"]
        for _ in 0..<5 { gear.tap() }
        XCTAssertTrue(app.staticTexts["Entrez le code PIN"].waitForExistence(timeout: 5))
        enterPIN("0000")
        XCTAssertTrue(app.staticTexts["Code PIN incorrect. 4 tentatives restantes"].waitForExistence(timeout: 5))
        snapshot("fr-4-wrong-pin")
        enterPIN("4821")

        XCTAssertTrue(app.staticTexts["Accès guidé désactivé"].waitForExistence(timeout: 5))
        snapshot("fr-5-general")
        app.buttons["Affichage"].tap()
        XCTAssertTrue(app.staticTexts["Zoom de la page web"].waitForExistence(timeout: 5))
        snapshot("fr-6-display")
        app.buttons["Sécurité"].tap()
        XCTAssertTrue(app.staticTexts["Accès aux réglages"].waitForExistence(timeout: 5))
        snapshot("fr-7-security")
    }

    /// Real page: five taps on the page itself open the PIN screen, and the page still gets the taps.
    func testFiveTapsOnTheWebPage() throws {
        let page = "http://127.0.0.1:8765/index.html"
        guard (try? Data(contentsOf: URL(string: page)!)) != nil else {
            throw XCTSkip("local test page not served on 127.0.0.1:8765")
        }
        launch(url: page)
        enterPIN("4821")
        enterPIN("4821")
        XCTAssertTrue(app.buttons["Start the Kiosk"].waitForExistence(timeout: 5))
        app.buttons["Start the Kiosk"].tap()
        let webView = app.webViews.firstMatch
        XCTAssertTrue(webView.waitForExistence(timeout: 10))
        sleep(2)
        // XCUITest's first tap is slow (1 to 3 s, measured): a tap far from the spot absorbs it.
        // It starts a sequence elsewhere, which the first tap on the spot replaces (> 80 pt away).
        webView.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).tap()
        let spot = webView.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        for _ in 0..<5 { spot.tap() }
        XCTAssertTrue(app.staticTexts["Enter PIN Code"].waitForExistence(timeout: 5),
                      "5 taps on the page open the PIN screen")
    }
}
