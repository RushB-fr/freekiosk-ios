import XCTest
@testable import FreeKiosk

/// The cases of the Android `setupQr.test.ts`: both apps must accept and refuse the same codes.
final class SetupQrTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-12-03T12:00:00Z")!

    private func code(_ extra: [String: Any] = [:], version: Int = 1) -> String {
        var object: [String: Any] = ["freekiosk": version, "url": "https://example.com"]
        object.merge(extra) { _, new in new }
        return String(data: try! JSONSerialization.data(withJSONObject: object), encoding: .utf8)!
    }

    private func parse(_ raw: String) -> Result<SetupQr, SetupQr.Failure> { SetupQr.parse(raw, now: now) }

    private func failure(_ raw: String, file: StaticString = #filePath, line: UInt = #line) -> SetupQr.Failure? {
        if case .failure(let f) = parse(raw) { return f }
        XCTFail("expected a failure", file: file, line: line)
        return nil
    }

    func testTheSmallestCodeIsAVersionAndAPage() throws {
        let qr = try parse(code()).get()
        XCTAssertEqual(qr.url.absoluteString, "https://example.com")
        XCTAssertNil(qr.pin)
        XCTAssertTrue(qr.unused.isEmpty)
    }

    func testNormalisesThePageAddress() throws {
        XCTAssertEqual(try parse(code(["url": "example.com/dashboard"])).get().url.absoluteString,
                       "https://example.com/dashboard")
    }

    func testReadsEveryOptionalField() throws {
        let qr = try parse(code([
            "kiosk": true, "autoLaunch": false, "orientation": "reverse_landscape", "brightness": 60.4,
            "statusBar": true, "pin": "1234", "apiKey": "abcdefgh12345678", "expires": "2026-12-31T22:59:59Z",
        ])).get()
        XCTAssertEqual(qr.orientation, .reverseLandscape)
        XCTAssertEqual(qr.brightness, 60)
        XCTAssertEqual(qr.pin, "1234")
        XCTAssertEqual(qr.expires, ISO8601DateFormatter().date(from: "2026-12-31T22:59:59Z"))
        // iOS has nothing to apply these to: they are reported, not used.
        XCTAssertEqual(Set(qr.unused), ["kiosk", "autoLaunch", "statusBar", "apiKey"])
        XCTAssertTrue(qr.carriesSecrets)
    }

    func testIgnoresFieldsItDoesNotKnow() throws {
        XCTAssertNoThrow(try parse(code(["somethingNew": 42, "nested": ["a": 1]])).get())
    }

    func testRefusesTextThatIsNotAFreeKioskCode() {
        for raw in ["", "hello", "[]", "null", "42", "{\"url\":\"https://example.com\"}", "https://example.com"] {
            XCTAssertEqual(failure(raw), .notQr, raw)
        }
    }

    func testRefusesAPayloadLargerThanAnyRealCode() {
        XCTAssertEqual(failure(code(["pad": String(repeating: "x", count: SetupQr.maxLength)])), .notQr)
    }

    func testRefusesAVersionItDoesNotKnow() {
        XCTAssertEqual(failure("{\"freekiosk\":3,\"url\":\"https://example.com\"}"), .version)
        XCTAssertEqual(failure("{\"freekiosk\":0,\"url\":\"https://example.com\"}"), .version)
        XCTAssertEqual(failure("{\"freekiosk\":1.5,\"url\":\"https://example.com\"}"), .version)
        XCTAssertEqual(failure("{\"freekiosk\":\"1\",\"url\":\"https://example.com\"}"), .version)
        XCTAssertEqual(failure("{\"freekiosk\":\"2\",\"url\":\"https://example.com\"}"), .version)
        XCTAssertEqual(failure("{\"freekiosk\":true,\"url\":\"https://example.com\"}"), .version)
    }

    // MARK: - Format version 2 (`settings`)

    /// A version 1 code made on the website before version 2 existed: it must keep working as is.
    func testAVersion1CodeMadeBeforeVersion2StillWorks() throws {
        let raw = "{\"freekiosk\":1,\"url\":\"https://example.com\",\"orientation\":\"auto\",\"brightness\":60,"
            + "\"pin\":\"1234\",\"expires\":\"2026-12-31T22:59:59Z\"}"
        let qr = try parse(raw).get()
        XCTAssertEqual(qr.url.absoluteString, "https://example.com")
        XCTAssertEqual(qr.orientation, .auto)
        XCTAssertEqual(qr.brightness, 60)
        XCTAssertEqual(qr.pin, "1234")
        XCTAssertEqual(qr.settings, SetupQr.Settings())
    }

    func testAVersion1CodeIgnoresSettingsLikeAnyUnknownField() throws {
        let qr = try parse(code(["settings": ["security": ["pinMaxAttempts": 99]]], version: 1)).get()
        XCTAssertEqual(qr.settings, SetupQr.Settings())
        XCTAssertTrue(qr.unused.isEmpty)
    }

    func testAVersion2CodeWithoutSettingsIsAVersion1Code() throws {
        let qr = try parse(code(version: 2)).get()
        XCTAssertEqual(qr.url.absoluteString, "https://example.com")
        XCTAssertEqual(qr.settings, SetupQr.Settings())
    }

    func testVersion2KeepsTheVersion1FieldsAtTheTopLevel() throws {
        let qr = try parse(code(["pin": "1234", "orientation": "portrait", "kiosk": true,
                                 "settings": ["general": ["autoReload": true]]], version: 2)).get()
        XCTAssertEqual(qr.pin, "1234")
        XCTAssertEqual(qr.orientation, .portrait)
        XCTAssertEqual(qr.unused, ["kiosk"])
        XCTAssertEqual(qr.settings.autoReload, true)
    }

    func testReadsEveryWave1Setting() throws {
        let settings: [String: Any] = [
            "general": [
                "autoReload": true, "hideErrorUrl": false, "alwaysLoadFromNetwork": true,
                "inactivityReturn": ["enabled": true, "delay": 120],
            ],
            "display": [
                "pullToRefresh": true, "disableOverscroll": false,
                "zoom": ["level": 150, "mode": "fit", "disableUserZoom": true],
            ],
            "security": ["returnTapCount": 7, "returnTapTimeout": 2500, "pinMaxAttempts": 4, "acceptAllCertificates": true],
        ]
        let s = try parse(code(["settings": settings], version: 2)).get().settings
        XCTAssertEqual(s.autoReload, true)
        XCTAssertEqual(s.hideErrorUrl, false)
        XCTAssertEqual(s.alwaysLoadFromNetwork, true)
        XCTAssertEqual(s.inactivityEnabled, true)
        XCTAssertEqual(s.inactivityDelay, 120)
        XCTAssertEqual(s.pullToRefresh, true)
        XCTAssertEqual(s.disableOverscroll, false)
        XCTAssertEqual(s.zoomLevel, 150)
        XCTAssertEqual(s.zoomMode, .fit)
        XCTAssertEqual(s.disableUserZoom, true)
        XCTAssertEqual(s.returnTapCount, 7)
        XCTAssertEqual(s.returnTapTimeout, 2500)
        XCTAssertEqual(s.pinMaxAttempts, 4)
        XCTAssertEqual(s.acceptAllCertificates, true)
        XCTAssertTrue(s.unknown.isEmpty)
    }

    func testAcceptsTheBoundsOfEveryRange() throws {
        let cases: [(String, Int)] = [("inactivity", 5), ("inactivity", 3600), ("zoom", 50), ("zoom", 200),
                                      ("tapCount", 3), ("tapCount", 10), ("tapTimeout", 1000),
                                      ("tapTimeout", 5000), ("attempts", 3), ("attempts", 10)]
        for (path, value) in cases {
            let settings: [String: Any]
            switch path {
            case "inactivity": settings = ["general": ["inactivityReturn": ["delay": value]]]
            case "zoom": settings = ["display": ["zoom": ["level": value]]]
            case "tapCount": settings = ["security": ["returnTapCount": value]]
            case "tapTimeout": settings = ["security": ["returnTapTimeout": value]]
            default: settings = ["security": ["pinMaxAttempts": value]]
            }
            XCTAssertNoThrow(try parse(code(["settings": settings], version: 2)).get(), "\(path)=\(value)")
        }
    }

    func testKeysItDoesNotKnowAreListedAsUnusedAndSorted() throws {
        let qr = try parse(code(["settings": [
            "general": ["autoReload": true, "somethingNew": 1, "inactivityReturn": ["delay": 60, "scrollTop": true]],
            "display": ["zoom": ["level": 100, "unit": "pt"], "theme": "dark"],
            "security": ["urlFilter": ["enabled": true]],
            "mqtt": ["enabled": true],
        ]], version: 2)).get()
        XCTAssertEqual(qr.settings.unknown, [
            "display.theme", "display.zoom.unit", "general.inactivityReturn.scrollTop", "general.somethingNew",
            "mqtt", "security.urlFilter",
        ])
        XCTAssertEqual(qr.unused, qr.settings.unknown)
        XCTAssertEqual(qr.settings.autoReload, true)
        XCTAssertEqual(qr.settings.inactivityDelay, 60)
        XCTAssertEqual(qr.settings.zoomLevel, 100)
    }

    func testRefusesAWrongTypeOrAValueOutOfRangeAndNamesItsDottedPath() {
        let bad: [(String, [String: Any])] = [
            ("security.pinMaxAttempts", ["security": ["pinMaxAttempts": 11]]),
            ("security.pinMaxAttempts", ["security": ["pinMaxAttempts": 2]]),
            ("security.pinMaxAttempts", ["security": ["pinMaxAttempts": "5"]]),
            ("security.pinMaxAttempts", ["security": ["pinMaxAttempts": 5.5]]),
            ("security.pinMaxAttempts", ["security": ["pinMaxAttempts": true]]),
            ("security.returnTapCount", ["security": ["returnTapCount": 2]]),
            ("security.returnTapCount", ["security": ["returnTapCount": 11]]),
            ("security.returnTapTimeout", ["security": ["returnTapTimeout": 999]]),
            ("security.returnTapTimeout", ["security": ["returnTapTimeout": 5001]]),
            ("security.acceptAllCertificates", ["security": ["acceptAllCertificates": 1]]),
            ("security.acceptAllCertificates", ["security": ["acceptAllCertificates": "true"]]),
            ("general.autoReload", ["general": ["autoReload": "yes"]]),
            ("general.hideErrorUrl", ["general": ["hideErrorUrl": 0]]),
            ("general.alwaysLoadFromNetwork", ["general": ["alwaysLoadFromNetwork": NSNull()]]),
            ("general.inactivityReturn.enabled", ["general": ["inactivityReturn": ["enabled": "on"]]]),
            ("general.inactivityReturn.delay", ["general": ["inactivityReturn": ["delay": 4]]]),
            ("general.inactivityReturn.delay", ["general": ["inactivityReturn": ["delay": 3601]]]),
            ("general.inactivityReturn", ["general": ["inactivityReturn": true]]),
            ("display.pullToRefresh", ["display": ["pullToRefresh": "true"]]),
            ("display.disableOverscroll", ["display": ["disableOverscroll": 2]]),
            ("display.zoom.level", ["display": ["zoom": ["level": 49]]]),
            ("display.zoom.level", ["display": ["zoom": ["level": 201]]]),
            ("display.zoom.level", ["display": ["zoom": ["level": 99.5]]]),
            ("display.zoom.mode", ["display": ["zoom": ["mode": "diagonal"]]]),
            ("display.zoom.mode", ["display": ["zoom": ["mode": 1]]]),
            ("display.zoom.disableUserZoom", ["display": ["zoom": ["disableUserZoom": "no"]]]),
            ("display.zoom", ["display": ["zoom": 100]]),
            ("general", ["general": true]),
            ("display", ["display": [1, 2]]),
            ("security", ["security": "locked"]),
        ]
        for (path, settings) in bad {
            XCTAssertEqual(failure(code(["settings": settings], version: 2)), .invalidField(path), "\(path)")
        }
    }

    func testRefusesSettingsThatIsNotAnObject() {
        for value in [true, "yes", 3, [1, 2]] as [Any] {
            XCTAssertEqual(failure(code(["settings": value], version: 2)), .invalidField("settings"), "\(value)")
        }
    }

    // MARK: - Applying

    /// The ranges the parser checks are those the settings screen offers: they must not drift apart.
    @MainActor
    func testTheParserRangesAreThoseOfKioskSettings() {
        XCTAssertEqual(SetupQr.Settings.inactivityDelayRange, KioskSettings.inactivityDelayRange)
        XCTAssertEqual(SetupQr.Settings.zoomRange, KioskSettings.zoomRange)
        XCTAssertEqual(SetupQr.Settings.tapCountRange, KioskSettings.tapCountRange)
        XCTAssertEqual(SetupQr.Settings.tapTimeoutRange, KioskSettings.tapTimeoutRange)
        XCTAssertEqual(SetupQr.Settings.pinAttemptsRange, KioskSettings.pinAttemptsRange)
    }

    /// The names of the code land on the iOS keys, five of them under another group than Android's.
    @MainActor
    func testApplyStoresEachSettingUnderItsIOSKey() throws {
        let suiteName = "SetupQrTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = KioskSettings(defaults: defaults)
        let certificates = CertificateTrust(defaults: defaults)

        let parsed = try parse(code(["settings": [
            "general": ["autoReload": true, "hideErrorUrl": true, "alwaysLoadFromNetwork": true,
                        "inactivityReturn": ["enabled": true, "delay": 90]],
            "display": ["pullToRefresh": true, "disableOverscroll": true,
                        "zoom": ["level": 130, "mode": "fit", "disableUserZoom": true]],
            "security": ["returnTapCount": 6, "returnTapTimeout": 3000, "pinMaxAttempts": 8, "acceptAllCertificates": true],
        ]], version: 2)).get()
        parsed.settings.apply(to: settings, certificates: certificates)

        XCTAssertEqual(defaults.bool(forKey: "general.autoReload"), true)
        XCTAssertEqual(defaults.bool(forKey: "general.hideErrorUrl"), true)
        XCTAssertEqual(defaults.bool(forKey: "general.alwaysLoadFromNetwork"), true)
        XCTAssertEqual(defaults.bool(forKey: "general.inactivityReturn.enabled"), true)
        XCTAssertEqual(defaults.integer(forKey: "general.inactivityReturn.delay"), 90)
        // Android: display.pullToRefresh, display.disableOverscroll, display.zoom.*
        XCTAssertEqual(defaults.bool(forKey: "general.pullToRefresh"), true)
        XCTAssertEqual(defaults.bool(forKey: "general.disableOverscroll"), true)
        XCTAssertEqual(defaults.integer(forKey: "general.zoom.level"), 130)
        XCTAssertEqual(defaults.string(forKey: "general.zoom.mode"), "fit")
        XCTAssertEqual(defaults.bool(forKey: "general.zoom.disableUserZoom"), true)
        XCTAssertEqual(defaults.integer(forKey: "security.returnTapCount"), 6)
        XCTAssertEqual(defaults.integer(forKey: "security.returnTapTimeout"), 3000)
        XCTAssertEqual(defaults.integer(forKey: "security.pinMaxAttempts"), 8)
        XCTAssertEqual(defaults.bool(forKey: CertificateTrust.acceptAllKey), true)
        XCTAssertTrue(certificates.acceptAll)
    }

    @MainActor
    func testApplyLeavesWhatTheCodeDoesNotSetAndCanTurnAcceptAllOff() throws {
        let suiteName = "SetupQrTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = KioskSettings(defaults: defaults)
        let certificates = CertificateTrust(defaults: defaults)
        certificates.acceptAll = true
        settings.zoomLevel = 120

        let parsed = try parse(code(["settings": ["security": ["acceptAllCertificates": false]]], version: 2)).get()
        parsed.settings.apply(to: settings, certificates: certificates)

        XCTAssertFalse(certificates.acceptAll)
        XCTAssertEqual(settings.zoomLevel, 120)
        XCTAssertFalse(settings.autoReload)
    }

    func testExpiry() {
        XCTAssertEqual(failure(code(["expires": "2026-12-03T11:59:59Z"])), .expired)
        XCTAssertNoThrow(try parse(code(["expires": "2026-12-03T12:00:00Z"])).get())
        XCTAssertEqual(failure(code(["expires": "next week"])), .invalidField("expires"))
        XCTAssertEqual(failure(code(["expires": 20261231])), .invalidField("expires"))
    }

    func testRefusesAMissingEmptyOrBlockedPageAddress() {
        XCTAssertEqual(failure("{\"freekiosk\":1}"), .invalidURL)
        XCTAssertEqual(failure(code(["url": ""])), .invalidURL)
        XCTAssertEqual(failure(code(["url": "javascript:alert(1)"])), .invalidURL)
        XCTAssertEqual(failure(code(["url": "ftp://example.com"])), .invalidURL)
        XCTAssertEqual(failure(code(["url": "has a space.com"])), .invalidURL)
        XCTAssertEqual(failure(code(["url": 42])), .invalidURL)
    }

    func testRefusesAFieldOfTheWrongTypeOrOutsideItsRangeAndNamesIt() {
        let bad: [(String, Any)] = [
            ("kiosk", "yes"), ("autoLaunch", 1), ("statusBar", NSNull()), ("orientation", "diagonal"),
            ("brightness", 101), ("brightness", -1), ("brightness", "50"), ("brightness", true),
            ("pin", "12"), ("pin", "1234567"), ("pin", "abcd"), ("pin", 1234),
            ("apiKey", "short"), ("apiKey", "has a space in it"), ("apiKey", String(repeating: "x", count: 129)),
        ]
        for (field, value) in bad {
            XCTAssertEqual(failure(code([field: value])), .invalidField(field), "\(field)=\(value)")
        }
    }

    func testCarriesSecrets() throws {
        XCTAssertTrue(try parse(code(["pin": "1234"])).get().carriesSecrets)
        XCTAssertTrue(try parse(code(["apiKey": "abcdefgh12345678"])).get().carriesSecrets)
        XCTAssertFalse(try parse(code(["kiosk": true])).get().carriesSecrets)
    }
}
