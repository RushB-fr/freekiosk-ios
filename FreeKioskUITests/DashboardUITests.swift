import XCTest

/// Dashboard mode: a grid of tiles instead of one page, as on Android.
final class DashboardUITests: XCTestCase {
    private func page(_ name: String, link: String? = nil) -> (String, Bool) {
        let anchor = link.map { "<p><a id=\"next\" href=\"\($0)\">next page</a></p>" } ?? ""
        return ("<html><head><title>\(name) page</title></head><body style=\"font:40px sans-serif\">"
                + "<p>\(name) content</p>\(anchor)</body></html>", false)
    }

    /// Launch arguments are parsed as property lists: JSON text must be a quoted plist string.
    private func tiles(_ server: TestServer) -> String {
        let json = """
        [{"id":"a","label":"Alpha","url":"\(server.url("/a"))","iconMode":"letter","order":0},\
        {"id":"b","label":"Beta","url":"\(server.url("/b"))","iconMode":"letter","iconColor":"#43A047","order":1}]
        """
        return "\"" + json.replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private func launch(_ server: TestServer, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset",
                               "-general.dashboardMode", "YES", "-general.dashboardTiles", tiles(server),
                               "-security.returnTapTimeout", "5000"] + extra
        app.launch()
        app.enterPIN("4821")
        app.enterPIN("4821")
        app.buttons["Start the Kiosk"].tap()
        return app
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

    func testOpenATileAndComeBackToTheGrid() throws {
        let server = try TestServer(pages: ["/a": page("Alpha", link: "/a2"), "/a2": page("Alpha two"),
                                            "/b": page("Beta")])
        let app = launch(server)

        let alpha = app.buttons["Alpha"]
        XCTAssertTrue(alpha.waitForExistence(timeout: 10), "the grid shows the tiles, without a main page")
        XCTAssertTrue(app.buttons["Beta"].exists)
        XCTAssertFalse(app.buttons["dashboardHome"].isEnabled, "already on the grid")
        snapshot(app, "dashboard-1-grid")

        alpha.tap()
        XCTAssertTrue(app.webViews.staticTexts["Alpha content"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Alpha page"].waitForExistence(timeout: 5), "page title in the bar")
        XCTAssertFalse(app.buttons["dashboardBack"].isEnabled)
        app.webViews.links["next page"].tap()
        XCTAssertTrue(app.webViews.staticTexts["Alpha two content"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["dashboardBack"].waitForEnabled(timeout: 5))
        snapshot(app, "dashboard-2-tile")
        app.buttons["dashboardBack"].tap()
        XCTAssertTrue(app.webViews.staticTexts["Alpha content"].waitForExistence(timeout: 10))

        app.buttons["dashboardHome"].tap()
        XCTAssertTrue(app.buttons["Beta"].waitForExistence(timeout: 5), "back on the grid")
        app.buttons["Beta"].tap()
        XCTAssertTrue(app.webViews.staticTexts["Beta content"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["dashboardBack"].isEnabled, "each tile starts with its own history")
    }

    func testStartTileAndSecretGestureOnTheGrid() throws {
        let server = try TestServer(pages: ["/a": page("Alpha"), "/b": page("Beta")])
        let app = launch(server, extra: ["-general.dashboardStartTile", "b"])

        XCTAssertTrue(app.webViews.staticTexts["Beta content"].waitForExistence(timeout: 10), "starts on the tile")
        app.buttons["dashboardHome"].tap()
        XCTAssertTrue(app.buttons["Alpha"].waitForExistence(timeout: 5))

        // The secret gesture works on the grid too, away from the tiles.
        let spot = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        for _ in 0..<5 { spot.tap() }
        XCTAssertTrue(app.staticTexts["Enter PIN Code"].waitForExistence(timeout: 5))
    }

    func testAddATileInTheSettings() throws {
        let server = try TestServer(pages: ["/a": page("Alpha"), "/b": page("Beta"), "/c": page("Gamma")])
        let app = launch(server)
        XCTAssertTrue(app.buttons["Alpha"].waitForExistence(timeout: 10))
        let spot = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        for _ in 0..<5 { spot.tap() }
        app.enterPIN("4821")

        app.buttons["Dashboard"].tap()
        let add = app.buttons["addTile"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        app.buttons["saveTile"].tap()
        XCTAssertTrue(app.staticTexts["Please enter a label"].waitForExistence(timeout: 3))

        let label = app.textFields["My Dashboard"]
        label.tap()
        label.typeText("Gamma")
        let url = app.textFields["https://example.com"]
        url.tap()
        url.typeText(server.url("/c") + "\n")
        app.buttons["Letter"].tap()
        snapshot(app, "dashboard-3-editor")
        app.buttons["saveTile"].tap()
        XCTAssertTrue(app.buttons["Edit Tile"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons.matching(identifier: "Edit Tile").count, 3, "listed with the two others")
        snapshot(app, "dashboard-4-settings")

        app.swipeUp()
        app.buttons["Save"].tap()
        let gamma = app.buttons["Gamma"]
        XCTAssertTrue(gamma.waitForExistence(timeout: 10), "the new tile is on the grid")
        gamma.tap()
        XCTAssertTrue(app.webViews.staticTexts["Gamma content"].waitForExistence(timeout: 10))
    }

    /// Four settings tabs: the longest names (French) must still fit on an iPhone.
    func testDashboardTabInFrench() throws {
        let server = try TestServer(pages: ["/a": page("Alpha"), "/b": page("Beta")])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR", "-uiTestingReset",
                               "-general.dashboardMode", "YES", "-general.dashboardTiles", tiles(server),
                               "-security.returnTapTimeout", "5000"]
        app.launch()
        app.enterPIN("4821")
        app.enterPIN("4821")
        app.buttons["Ouvrir d'abord les réglages"].tap()
        let tab = app.buttons["Tableau de bord"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()
        XCTAssertTrue(app.staticTexts["Tuiles du tableau de bord"].waitForExistence(timeout: 5))
        snapshot(app, "dashboard-5-settings-fr")
    }
}

private extension XCUIElement {
    func waitForEnabled(timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: self)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }
}
