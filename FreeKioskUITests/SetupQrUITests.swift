import XCTest

/// The setup QR code, from the first-launch screen to the kiosk. The simulator has no camera, so
/// the launch argument `-uiTestingSetupQr` hands over the text a scan would have read: everything
/// after the camera is the real flow (parse, summary, confirmation, saving, PIN, welcome).
final class SetupQrUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(code: String) {
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset",
                               "-security.returnTapTimeout", "5000", "-uiTestingSetupQr", "qr:" + code]
        app.launch()
    }

    private func scan() {
        let button = app.buttons["Scan QR Code"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
    }

    func testACodeWithAPinSetsUpTheKiosk() {
        launch(code: #"{"freekiosk":1,"url":"http://127.0.0.1:9/","orientation":"landscape","brightness":40,"pin":"4821","kiosk":true,"apiKey":"abcdefgh12345678"}"#)
        scan()

        // The summary comes first; nothing is saved yet.
        XCTAssertTrue(app.staticTexts["Setup QR code"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Page: http://127.0.0.1:9/"].exists)
        XCTAssertTrue(app.staticTexts["Orientation: Landscape"].exists)
        XCTAssertTrue(app.staticTexts["Brightness: 40 %"].exists)
        XCTAssertTrue(app.staticTexts["PIN: included in the code"].exists)
        XCTAssertTrue(app.staticTexts["Not used on iPad and iPhone: kiosk, apiKey."].exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Enter the address of the page to display."].waitForExistence(timeout: 5),
                      "cancelling the summary saves nothing")

        scan()
        app.buttons["Use this setup"].tap()
        // The code carried the PIN: no PIN screen, straight to the welcome screen.
        XCTAssertTrue(app.staticTexts["Your Kiosk Is Ready"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Choose a PIN Code"].exists)
        app.buttons["Start the Kiosk"].tap()

        // The kiosk shows the page of the code (unreachable here: the error screen has the gear).
        XCTAssertTrue(app.staticTexts["Loading Error"].waitForExistence(timeout: 10))
        let gear = app.buttons["settingsGear"]
        for _ in 0..<5 { gear.tap() }
        XCTAssertTrue(app.staticTexts["Enter PIN Code"].waitForExistence(timeout: 5))
        app.enterPIN("0000")
        XCTAssertTrue(app.staticTexts["Incorrect PIN. 4 attempts remaining"].waitForExistence(timeout: 5))
        app.enterPIN("4821")
        XCTAssertTrue(app.staticTexts["Guided Access Off"].waitForExistence(timeout: 5), "the PIN of the code opens the settings")

        // The brightness setting was turned on, with the value of the code.
        app.buttons["Display"].tap()
        XCTAssertTrue(app.staticTexts["Web Page Zoom"].waitForExistence(timeout: 5))
        let manages = app.staticTexts["FreeKiosk manages screen brightness"]
        for _ in 0..<6 where !manages.exists { app.swipeUp() }
        XCTAssertTrue(manages.exists, "brightness control turned on by the code")
        XCTAssertTrue(app.staticTexts["40%"].exists, "with the brightness of the code")
    }

    func testACodeWithoutAPinAsksForOne() {
        launch(code: #"{"freekiosk":1,"url":"http://127.0.0.1:9/"}"#)
        scan()
        XCTAssertTrue(app.staticTexts["This code has no PIN: you will choose one on this device."].waitForExistence(timeout: 5))
        app.buttons["Use this setup"].tap()
        XCTAssertTrue(app.staticTexts["Choose a PIN Code"].waitForExistence(timeout: 10))
    }

    func testRefusedCodesGiveTheirReason() {
        launch(code: #"{"freekiosk":1,"url":"http://127.0.0.1:9/","expires":"2020-01-01T00:00:00Z"}"#)
        scan()
        XCTAssertTrue(app.staticTexts["This QR code has expired. Make a new one on freekiosk.app/setup-qr/."]
            .waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Enter the address of the page to display."].exists, "still on the first-launch screen")
        XCTAssertFalse(app.buttons["Use this setup"].exists)
    }

    func testACodeFromANewerVersionIsRefused() {
        launch(code: #"{"freekiosk":3,"url":"https://example.com"}"#)
        scan()
        XCTAssertTrue(app.staticTexts["This QR code was made for a newer version of FreeKiosk. Update the app, then scan it again."]
            .waitForExistence(timeout: 5))
    }

    func testACloudEnrollmentCodeAsksBeforeEnrolling() {
        launch(code: "https://cloud.example.com|A1B2C3")
        scan()
        let alert = app.alerts["Enroll in Cloud Management"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "https://cloud.example.com")).firstMatch.exists)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Enter the address of the page to display."].waitForExistence(timeout: 5),
                      "cancelling enrolls nothing")
    }

    func testAnythingElseIsNotTakenForAnEnrollmentCode() {
        launch(code: "https://example.com/some/page")
        scan()
        XCTAssertTrue(app.staticTexts["This is not a FreeKiosk setup QR code."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts["Enroll in Cloud Management"].exists)
    }

    func testTheWelcomeScreenOffersCloudAndOpensItsTab() {
        launch(code: #"{"freekiosk":1,"url":"http://127.0.0.1:9/","pin":"4821"}"#)
        scan()
        app.buttons["Use this setup"].tap()
        XCTAssertTrue(app.staticTexts["Your Kiosk Is Ready"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Manage Several Devices"].exists)
        app.buttons["Enroll This Device"].tap()
        XCTAssertTrue(app.buttons["enrollDevice"].waitForExistence(timeout: 5), "the Cloud tab opens")
    }

    func testTheFirstScreenOffersCloudWithoutAPageOrAPIN() {
        launch(code: "unused")
        XCTAssertTrue(app.staticTexts["Manage Several Devices"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Scan QR Code"].exists, "the scan icon is in the corner")
        app.buttons["Enroll This Device"].tap()
        XCTAssertTrue(app.buttons["enrollDevice"].waitForExistence(timeout: 5), "the Cloud tab opens at once")
        XCTAssertFalse(app.staticTexts["Choose a PIN Code"].exists)
    }
}
