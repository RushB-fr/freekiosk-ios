import XCTest

/// The Backup & Restore card is reachable in the Security tab and Export opens the share sheet.
/// The file format itself is covered by unit tests (`BackupTests`).
final class BackupUITests: XCTestCase {
    func testBackupCardInSecurityTab() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset",
                               "-general.url", "http://127.0.0.1:9/"]
        app.launch()
        for _ in 0..<2 {
            let field = app.secureTextFields["pinField"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText("4821")
            app.buttons["validatePIN"].tap()
        }
        app.buttons["Open Settings First"].tap()
        app.buttons["Security"].tap()

        let export = app.buttons["exportBackup"]
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<6 where !export.isHittable { scroll.swipeUp() }
        XCTAssertTrue(export.isHittable)
        XCTAssertTrue(app.buttons["importBackup"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.lifetime = .keepAlways; add(shot)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("backup-card.png"))
        }

        export.tap()
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 8), "Export opens the share sheet")
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("backup-share.png"))
        }
    }
}
