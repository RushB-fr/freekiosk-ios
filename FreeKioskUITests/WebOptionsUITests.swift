import XCTest

/// One test per web kiosk option (#23, #42, #43, #44, #45), against pages served by `TestServer`.
final class WebOptionsUITests: XCTestCase {
    private var app: XCUIApplication!
    private var server: TestServer!

    private static let pages: [String: (body: String, cacheable: Bool)] = [
        "/": (page("<h1>START PAGE</h1><a href=\"/second\">to second</a>"), false),
        "/second": (page("<h1>SECOND PAGE</h1>"), false),
        // Shows what localStorage holds, then stores a value: a second visit shows "kept".
        "/session": (page("""
            <h1 id="t">...</h1><a href="/session">again</a>
            <script>
              var v = localStorage.getItem('k');
              document.getElementById('t').textContent = 'STORED ' + (v || 'none');
              if (!v) localStorage.setItem('k', 'kept');
            </script>
            """), false),
        "/cached": (page("<h1>CACHED PAGE</h1><a href=\"/cached\">same page</a>"), true),
        "/r1": (page("<h1>ROTATION ONE</h1>"), false),
        "/r2": (page("<h1>ROTATION TWO</h1>"), false),
        "/planned": (page("<h1>PLANNED PAGE</h1>"), false),
        "/saver": (page("<h1>SCREENSAVER PAGE</h1>"), false),
    ]

    private static func page(_ body: String) -> String {
        "<!doctype html><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
            + "<body style=\"font: 28px -apple-system; margin: 40px\">\(body)</body>"
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        server = try TestServer(pages: Self.pages)
        XCTAssertNotEqual(server.port, 0)
        app = XCUIApplication()
    }

    /// A screenshot of every failed test, for review (`SCREENSHOT_DIR`).
    override func tearDown() {
        if let run = testRun, run.failureCount > 0, let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try? XCUIScreen.main.screenshot().pngRepresentation
                .write(to: URL(fileURLWithPath: dir).appendingPathComponent("fail-\(name.split(separator: " ").last ?? "test").png"))
        }
        super.tearDown()
    }

    /// Blank install on `path` with extra settings (Android keys), through the first setup.
    private func startKiosk(_ path: String, _ settings: [String: String] = [:], url: String? = nil) {
        var args = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-uiTestingReset",
                    "-general.url", url ?? server.url(path)]
        for (key, value) in settings { args += ["-\(key)", value] }
        app.launchArguments = args
        app.launch()
        app.enterPIN("4821")
        app.enterPIN("4821")
        XCTAssertTrue(app.buttons["Start the Kiosk"].waitForExistence(timeout: 5))
        app.buttons["Start the Kiosk"].tap()
    }

    private func pageText(_ text: String) -> XCUIElement {
        app.webViews.staticTexts[text]
    }

    // #43
    func testBackButtonGoesBackInThePage() {
        startKiosk("/", ["general.webviewBackButton.enabled": "YES"])
        XCTAssertTrue(pageText("START PAGE").waitForExistence(timeout: 10))
        let back = app.buttons["webBackButton"]
        XCTAssertFalse(back.exists, "no previous page yet")

        app.webViews.links["to second"].tap()
        XCTAssertTrue(pageText("SECOND PAGE").waitForExistence(timeout: 10))
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        XCTAssertTrue(pageText("START PAGE").waitForExistence(timeout: 10))
        XCTAssertTrue(back.waitForNonExistence(timeout: 5), "hidden again on the first page")
    }

    // #42
    func testSessionResetClearsStoredData() {
        startKiosk("/session", ["general.sessionResetButtonEnabled": "YES"])
        XCTAssertTrue(pageText("STORED none").waitForExistence(timeout: 10))
        app.webViews.links["again"].tap()
        XCTAssertTrue(pageText("STORED kept").waitForExistence(timeout: 10), "localStorage kept between pages")

        app.buttons["sessionResetButton"].tap()
        XCTAssertTrue(app.alerts["End the current session?"].waitForExistence(timeout: 5))
        app.alerts.buttons["Reset session"].tap()
        XCTAssertTrue(pageText("STORED none").waitForExistence(timeout: 10), "storage cleared, start page again")
    }

    // #23
    func testInactivityReturnsToTheStartPage() {
        startKiosk("/", ["general.inactivityReturn.enabled": "YES", "general.inactivityReturn.delay": "5"])
        XCTAssertTrue(pageText("START PAGE").waitForExistence(timeout: 10))
        app.webViews.links["to second"].tap()
        XCTAssertTrue(pageText("SECOND PAGE").waitForExistence(timeout: 10))
        // 5 s without touch, checked every second.
        XCTAssertTrue(pageText("START PAGE").waitForExistence(timeout: 15))
    }

    // #44
    func testHideErrorUrl() {
        startKiosk("/", ["general.hideErrorUrl": "YES"], url: "http://127.0.0.1:9/")
        XCTAssertTrue(app.staticTexts["Loading Error"].waitForExistence(timeout: 10))
        let urlLine = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'URL:'")).firstMatch
        XCTAssertFalse(urlLine.exists)
    }

    // #44
    func testPullToRefreshReloadsThePage() {
        startKiosk("/", ["general.pullToRefresh": "YES"])
        XCTAssertTrue(pageText("START PAGE").waitForExistence(timeout: 10))
        let before = server.count("/")
        let webView = app.webViews.firstMatch
        webView.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
            .press(forDuration: 0.1, thenDragTo: webView.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)))
        let reloaded = expectation(for: NSPredicate { _, _ in self.server.count("/") > before }, evaluatedWith: nil)
        wait(for: [reloaded], timeout: 10)
    }

    // #44
    func testAlwaysLoadFromNetworkRefetchesCachedPages() {
        startKiosk("/cached", ["general.alwaysLoadFromNetwork": "YES"])
        XCTAssertTrue(pageText("CACHED PAGE").waitForExistence(timeout: 10))
        for _ in 0..<2 {
            app.webViews.links["same page"].tap()
            sleep(2)
        }
        // The page says "cache me for an hour": only the option makes the app ask the server again.
        XCTAssertGreaterThanOrEqual(server.count("/cached"), 3)
    }

    // #22
    func testUrlFilterBlocksALinkAndSaysSo() {
        startKiosk("/", ["security.urlFilter.enabled": "YES", "security.urlFilter.mode": "blacklist",
                         "security.urlFilter.list": "(\"*second*\")", "security.urlFilter.showFeedback": "YES"])
        XCTAssertTrue(pageText("START PAGE").waitForExistence(timeout: 10))
        app.webViews.links["to second"].tap()
        let toast = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Blocked by the URL filter'")).firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "feedback shown")
        XCTAssertTrue(pageText("START PAGE").exists, "the page did not change")
        XCTAssertFalse(pageText("SECOND PAGE").exists)
        XCTAssertEqual(server.count("/second"), 0, "the blocked page was never requested")
    }

    // #24
    func testRotationCyclesThroughTheList() {
        startKiosk("/", ["general.urlRotation.enabled": "YES",
                         "general.urlRotation.list": "(\"\(server.url("/r1"))\", \"\(server.url("/r2"))\")",
                         "general.urlRotation.interval": "5"])
        XCTAssertTrue(pageText("ROTATION ONE").waitForExistence(timeout: 10), "starts with the first URL")
        XCTAssertTrue(pageText("ROTATION TWO").waitForExistence(timeout: 12), "next URL after 5 s")
        XCTAssertTrue(pageText("ROTATION ONE").waitForExistence(timeout: 12), "back to the first")
    }

    // #24
    func testPlannerEventReplacesTheMainPage() {
        let event = #"[{"id":"evt_ui","type":"recurring","url":"\#(server.url("/planned"))","name":"All day","enabled":true,"priority":1,"days":[0,1,2,3,4,5,6],"startTime":"00:00","endTime":"23:59"}]"#
        // Launch arguments are parsed as property lists: JSON text must be a quoted plist string.
        let quoted = "\"" + event.replacingOccurrences(of: "\"", with: "\\\"") + "\""
        startKiosk("/", ["general.urlPlanner.enabled": "YES", "general.urlPlanner.events": quoted])
        XCTAssertTrue(pageText("PLANNED PAGE").waitForExistence(timeout: 10), "the active event wins over the main URL")
        sleep(3)
        XCTAssertFalse(pageText("START PAGE").exists, "and stays on it")
    }

    // #21
    func testScreensaverStartsAfterInactivityAndWakesOnTouch() {
        startKiosk("/", ["general.screensaver.enabled": "YES", "general.screensaver.inactivityDelay": "5000"])
        XCTAssertTrue(pageText("START PAGE").waitForExistence(timeout: 10))
        let saver = app.descendants(matching: .any)["screensaver"]
        XCTAssertTrue(saver.waitForExistence(timeout: 15), "starts after 5 s without touch")
        saver.tap()
        XCTAssertTrue(saver.waitForNonExistence(timeout: 5), "the first touch wakes it")
        XCTAssertTrue(pageText("START PAGE").exists, "the kiosk page is back, unchanged")
    }

    // #21
    func testWebPageScreensaver() {
        startKiosk("/", ["general.screensaver.enabled": "YES", "general.screensaver.inactivityDelay": "5000",
                         "general.screensaver.type": "url", "general.screensaver.url": server.url("/saver"),
                         "general.screensaver.brightness": "0.5"])
        XCTAssertTrue(pageText("START PAGE").waitForExistence(timeout: 10))
        let shown = app.webViews.staticTexts["SCREENSAVER PAGE"].waitForExistence(timeout: 30)
        XCTAssertGreaterThan(server.count("/saver"), 0, "the screensaver asked for its page")
        XCTAssertTrue(shown, "and shows it")
    }

    // #45
    func testOrientationLockKeepsLandscape() throws {
        if UIDevice.current.userInterfaceIdiom == .pad {
            throw XCTSkip("iPadOS ignores an app's orientation lock; the iPad settings say so instead")
        }
        XCUIDevice.shared.orientation = .portrait
        startKiosk("/", ["general.screenOrientation": "landscape"])
        XCTAssertTrue(pageText("START PAGE").waitForExistence(timeout: 10))
        sleep(2)
        let frame = app.windows.firstMatch.frame
        XCTAssertGreaterThan(frame.width, frame.height, "device held in portrait, kiosk stays landscape")
    }
}
