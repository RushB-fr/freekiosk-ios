import XCTest
@testable import FreeKiosk

final class KioskSettingsTests: XCTestCase {
    func testAddsHTTPSWhenSchemeIsMissing() {
        XCTAssertEqual(KioskSettings.normalizedURL("example.com/page")?.absoluteString, "https://example.com/page")
    }

    func testKeepsExplicitHTTP() {
        XCTAssertEqual(KioskSettings.normalizedURL("http://intranet.local:8080")?.absoluteString, "http://intranet.local:8080")
    }

    func testTrimsWhitespace() {
        XCTAssertEqual(KioskSettings.normalizedURL("  https://example.com \n")?.absoluteString, "https://example.com")
    }

    func testRejectsEmptyAndUnsupportedSchemes() {
        XCTAssertNil(KioskSettings.normalizedURL(""))
        XCTAssertNil(KioskSettings.normalizedURL("   "))
        XCTAssertNil(KioskSettings.normalizedURL("ftp://example.com"))
    }

    @MainActor
    func testPersistsTheURL() throws {
        let suiteName = "KioskSettingsTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertNil(KioskSettings(defaults: defaults).startURL)
        XCTAssertTrue(KioskSettings(defaults: defaults).setURL("example.com"))
        XCTAssertEqual(KioskSettings(defaults: defaults).startURL?.absoluteString, "https://example.com")
    }

    @MainActor
    func testRefusesAnInvalidURLWithoutOverwriting() throws {
        let suiteName = "KioskSettingsTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = KioskSettings(defaults: defaults)
        settings.setURL("https://example.com")
        XCTAssertFalse(settings.setURL("ftp://example.com"))
        XCTAssertEqual(settings.startURL?.absoluteString, "https://example.com")
    }
}

@MainActor
final class KioskSettingsStorageTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "KioskSettingsStorageTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testDefaultsMatchAndroid() {
        let settings = KioskSettings(defaults: defaults)
        XCTAssertFalse(settings.autoReload)
        XCTAssertEqual(settings.zoomLevel, 100)
        XCTAssertEqual(settings.zoomMode, .standard)
        XCTAssertFalse(settings.disableUserZoom)
        XCTAssertFalse(settings.disableOverscroll)
        XCTAssertEqual(settings.customUserAgent, "")
        XCTAssertEqual(settings.defaultBrightness, 0.5)
        // Deliberate difference with Android: iOS leaves the brightness alone by default.
        XCTAssertFalse(settings.brightnessManagement)
    }

    func testEverySettingSurvivesARestart() {
        let settings = KioskSettings(defaults: defaults)
        settings.autoReload = true
        settings.zoomLevel = 150
        settings.zoomMode = .fit
        settings.disableUserZoom = true
        settings.disableOverscroll = true
        settings.customUserAgent = "Kiosk/1.0"
        settings.brightnessManagement = true
        settings.defaultBrightness = 0.8

        let restarted = KioskSettings(defaults: defaults)
        XCTAssertTrue(restarted.autoReload)
        XCTAssertEqual(restarted.zoomLevel, 150)
        XCTAssertEqual(restarted.zoomMode, .fit)
        XCTAssertTrue(restarted.disableUserZoom)
        XCTAssertTrue(restarted.disableOverscroll)
        XCTAssertEqual(restarted.customUserAgent, "Kiosk/1.0")
        XCTAssertTrue(restarted.brightnessManagement)
        XCTAssertEqual(restarted.defaultBrightness, 0.8)
    }

    func testClampsOutOfRangeValues() {
        let settings = KioskSettings(defaults: defaults)
        settings.zoomLevel = 999
        settings.defaultBrightness = 2
        XCTAssertEqual(settings.zoomLevel, 200)
        XCTAssertEqual(settings.defaultBrightness, 1)
        XCTAssertEqual(KioskSettings(defaults: defaults).zoomLevel, 200)
    }

    func testReadsCloudShapedKeys() {
        defaults.set(80, forKey: "general.zoom.level")
        defaults.set("fit", forKey: "general.zoom.mode")
        let settings = KioskSettings(defaults: defaults)
        XCTAssertEqual(settings.zoomLevel, 80)
        XCTAssertEqual(settings.zoomMode, .fit)
    }

    func testExportsTheAndroidConfigShape() throws {
        let settings = KioskSettings(defaults: defaults)
        settings.setURL("example.com")
        settings.zoomLevel = 120
        let config = settings.exportConfig()

        let general = try XCTUnwrap(config["general"] as? [String: Any])
        XCTAssertEqual(general["url"] as? String, "https://example.com")
        XCTAssertEqual(general["displayMode"] as? String, "webview")
        XCTAssertNil(general["zoom"], "under display, as on Android")
        let display = try XCTUnwrap(config["display"] as? [String: Any])
        let zoom = try XCTUnwrap(display["zoom"] as? [String: Any])
        XCTAssertEqual(zoom["level"] as? Int, 120)
        XCTAssertEqual(zoom["mode"] as? String, "standard")
        XCTAssertEqual(display["defaultBrightness"] as? Double, 0.5)
        XCTAssertTrue(JSONSerialization.isValidJSONObject(config))
    }

    func testWebViewIdentityChangesWithSettingsThatShapeTheWebView() {
        let settings = KioskSettings(defaults: defaults)
        let before = settings.webViewIdentity
        settings.autoReload = true
        XCTAssertEqual(settings.webViewIdentity, before, "auto-reload does not need a new web view")
        settings.disableOverscroll = true
        XCTAssertNotEqual(settings.webViewIdentity, before)
    }
}
