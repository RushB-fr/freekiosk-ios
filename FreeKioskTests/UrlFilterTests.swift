import XCTest
@testable import FreeKiosk

/// Same cases as the Android `isUrlBlocked` rules.
final class UrlFilterTests: XCTestCase {
    private let main = "https://kiosk.example.com/home"

    private func filter(_ mode: UrlFilter.Mode, _ list: [String], enabled: Bool = true) -> UrlFilter {
        UrlFilter(enabled: enabled, mode: mode, list: list, mainURL: main)
    }

    func testOffBlocksNothing() {
        XCTAssertFalse(filter(.whitelist, [], enabled: false).isBlocked("https://anything.example"))
    }

    func testBlacklistWithWildcards() {
        let f = filter(.blacklist, ["*facebook.com*", "*/privacy*", "https://example.com/admin/*"])
        XCTAssertTrue(f.isBlocked("https://www.facebook.com/login"))
        XCTAssertTrue(f.isBlocked("http://site.example/legal/privacy?x=1"))
        XCTAssertTrue(f.isBlocked("https://example.com/admin/users"))
        XCTAssertFalse(f.isBlocked("https://example.com/shop"))
        XCTAssertFalse(f.isBlocked("http://example.com/admin/users"), "explicit https:// pattern")
    }

    func testEmptyBlacklistBlocksNothing() {
        XCTAssertFalse(filter(.blacklist, []).isBlocked("https://other.example"))
    }

    func testWhitelist() {
        let f = filter(.whitelist, ["docs.example.com*"])
        XCTAssertFalse(f.isBlocked("https://docs.example.com/page"))
        XCTAssertFalse(f.isBlocked("http://docs.example.com"), "no protocol in the pattern: both accepted")
        XCTAssertTrue(f.isBlocked("https://other.example/"))
    }

    func testEmptyWhitelistOnlyAllowsTheMainPage() {
        let f = filter(.whitelist, [])
        XCTAssertTrue(f.isBlocked("https://kiosk.example.com/other"))
        XCTAssertFalse(f.isBlocked("https://kiosk.example.com/home?tab=2#top"), "same page, query and fragment ignored")
        XCTAssertFalse(f.isBlocked("https://KIOSK.example.com/home/"), "case and trailing slash ignored")
    }

    func testMainPageAlwaysAllowedEvenIfBlacklisted() {
        XCTAssertFalse(filter(.blacklist, ["*kiosk.example.com*"]).isBlocked("https://kiosk.example.com/home"))
        XCTAssertTrue(filter(.blacklist, ["*kiosk.example.com*"]).isBlocked("https://kiosk.example.com/other"))
    }

    func testRegexCharactersAreLiteral() {
        let f = filter(.blacklist, ["example.com/a+b(1)"])
        XCTAssertTrue(f.isBlocked("https://example.com/a+b(1)"))
        XCTAssertFalse(f.isBlocked("https://exampleXcom/aab1"), "the dot and + are literal")
    }

    func testOriginPath() {
        XCTAssertEqual(UrlFilter.originPath("https://A.com"), "https://a.com/")
        XCTAssertEqual(UrlFilter.originPath("https://a.com/x/?q#f"), "https://a.com/x")
    }
}
