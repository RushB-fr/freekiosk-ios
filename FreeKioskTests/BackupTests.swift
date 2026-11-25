import XCTest
@testable import FreeKiosk

@MainActor
final class BackupTests: XCTestCase {
    private var suites: [String] = []

    private func freshSettings() throws -> KioskSettings {
        let name = "BackupTests-\(UUID().uuidString)"
        suites.append(name)
        return KioskSettings(defaults: try XCTUnwrap(UserDefaults(suiteName: name)))
    }

    override func tearDown() async throws {
        for name in suites { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
    }

    func testRoundTripRestoresEverySetting() throws {
        let source = try freshSettings()
        source.setURL("https://dashboard.local/kiosk")
        source.autoReload = true
        source.zoomLevel = 125
        source.zoomMode = .fit
        source.customUserAgent = "Kiosk/1"
        source.defaultBrightness = 0.8
        source.returnTapCount = 7
        source.inactivityEnabled = true
        source.inactivityDelay = 120
        source.backButtonEnabled = true
        source.backButtonX = 50
        source.screenOrientation = .landscape

        let data = try KioskBackup.export(source)
        let target = try freshSettings()
        let result = try KioskBackup.import(data, into: target)

        XCTAssertEqual(result.ignored, 0)
        XCTAssertFalse(result.hadPIN)
        XCTAssertEqual(target.exportConfig() as NSDictionary, source.exportConfig() as NSDictionary)
    }

    func testExportUsesTheAndroidFormat() throws {
        let settings = try freshSettings()
        settings.setURL("https://example.com")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: KioskBackup.export(settings)) as? [String: Any])
        XCTAssertEqual(object["version"] as? String, "1.0")
        XCTAssertNotNil(object["exportDate"] as? String)
        XCTAssertNotNil(object["appVersion"] as? String)
        let values = try XCTUnwrap(object["settings"] as? [String: String])
        XCTAssertEqual(values["@kiosk_url"], "https://example.com")
        XCTAssertEqual(values["@kiosk_auto_reload"], "false", "booleans as text, like AsyncStorage")
        XCTAssertNil(values["@kiosk_pin"], "the PIN is never exported")
    }

    /// A file written by the Android app: text values, Android-only keys, a PIN.
    func testImportsAnAndroidBackup() throws {
        let android = """
        {
          "version": "1.0",
          "exportDate": "2026-11-20T10:00:00.000Z",
          "appVersion": "1.9.0",
          "settings": {
            "@kiosk_url": "http://homeassistant.local:8123/lovelace",
            "@kiosk_auto_reload": "true",
            "@kiosk_webview_zoom_level": "90",
            "@kiosk_return_tap_count": "6",
            "@default_brightness": "0.4",
            "@kiosk_screen_orientation": "portrait",
            "@kiosk_inactivity_return_enabled": true,
            "@kiosk_pin": "pbkdf2-hash-from-android",
            "@kiosk_external_app_package": "com.example.app",
            "@kiosk_mqtt_enabled": "true"
          }
        }
        """
        let settings = try freshSettings()
        let result = try KioskBackup.import(Data(android.utf8), into: settings)

        XCTAssertEqual(result.applied, 7)
        XCTAssertEqual(result.ignored, 2, "external app and MQTT do not exist on iOS")
        XCTAssertTrue(result.hadPIN)
        XCTAssertEqual(settings.startURL?.absoluteString, "http://homeassistant.local:8123/lovelace")
        XCTAssertTrue(settings.autoReload)
        XCTAssertEqual(settings.zoomLevel, 90)
        XCTAssertEqual(settings.returnTapCount, 6)
        XCTAssertEqual(settings.defaultBrightness, 0.4)
        XCTAssertEqual(settings.screenOrientation, .portrait)
        XCTAssertTrue(settings.inactivityEnabled, "JSON booleans accepted too")
    }

    func testRejectsAFileThatIsNotABackup() throws {
        let settings = try freshSettings()
        XCTAssertThrowsError(try KioskBackup.import(Data("{\"hello\": 1}".utf8), into: settings))
        XCTAssertThrowsError(try KioskBackup.import(Data("not json".utf8), into: settings))
    }

    func testInvalidValuesAreSkipped() throws {
        let settings = try freshSettings()
        settings.setURL("https://kept.example")
        let file = #"{"version":"1.0","settings":{"@kiosk_url":"ftp://nope","@kiosk_webview_zoom_mode":"weird"}}"#
        let result = try KioskBackup.import(Data(file.utf8), into: settings)
        XCTAssertEqual(result.applied, 0)
        XCTAssertEqual(settings.startURL?.absoluteString, "https://kept.example")
    }

    func testFileNameLikeAndroid() {
        let date = ISO8601DateFormatter().date(from: "2026-11-25T18:30:05Z")!
        let name = KioskBackup.fileName(for: date)
        XCTAssertTrue(name.hasPrefix("freekiosk-backup-2026-11-25T"))
        XCTAssertTrue(name.hasSuffix(".json"))
    }
}
