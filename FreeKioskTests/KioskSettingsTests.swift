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
