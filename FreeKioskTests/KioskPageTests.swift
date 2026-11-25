import WebKit
import XCTest
@testable import FreeKiosk

final class KioskPageTests: XCTestCase {
    func testOnlyServerErrorsReplaceThePage() {
        XCTAssertFalse(KioskPage.isFatal(httpStatus: 200))
        XCTAssertFalse(KioskPage.isFatal(httpStatus: 403), "Cloudflare challenges are served as 403")
        XCTAssertFalse(KioskPage.isFatal(httpStatus: 404))
        XCTAssertTrue(KioskPage.isFatal(httpStatus: 500))
        XCTAssertTrue(KioskPage.isFatal(httpStatus: 503))
    }

    func testCancelledNavigationsAreNotErrors() {
        XCTAssertFalse(KioskPage.isFatal(NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)))
        XCTAssertFalse(KioskPage.isFatal(NSError(domain: WKError.errorDomain, code: 102)), "blocked tel: link")
        XCTAssertTrue(KioskPage.isFatal(NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)))
        XCTAssertTrue(KioskPage.isFatal(NSError(domain: NSURLErrorDomain, code: NSURLErrorCannotConnectToHost)))
    }

    @MainActor
    func testFailureShowsTheErrorAndReloadClearsIt() {
        let page = KioskPage()
        let url = URL(string: "https://example.com/a")
        page.didFail(reason: "HTTP 502", url: url)
        XCTAssertFalse(page.isLoading)
        XCTAssertEqual(page.errorReason, "HTTP 502")
        XCTAssertEqual(page.reloadURL, url)

        page.reload()
        XCTAssertNil(page.errorReason)
        XCTAssertEqual(page.reloadToken, 1)
    }

    @MainActor
    func testDefaultAutoReloadDelayIsAndroids() {
        XCTAssertEqual(KioskPage().autoReloadDelay, .seconds(5))
    }

    @MainActor
    func testAutoReloadFiresAfterTheDelay() async throws {
        let page = KioskPage(autoReloadDelay: .milliseconds(100))
        page.autoReload = true
        page.didFail(reason: "offline", url: nil)
        XCTAssertEqual(page.reloadToken, 0, "not before the delay")
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(page.reloadToken, 1)
        XCTAssertNil(page.errorReason)
    }

    @MainActor
    func testNoAutoReloadWhenDisabled() async throws {
        let page = KioskPage(autoReloadDelay: .milliseconds(100))
        page.didFail(reason: "offline", url: nil)
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(page.reloadToken, 0)
        XCTAssertEqual(page.errorReason, "offline")
    }
}

final class WebScriptsTests: XCTestCase {
    func testNoScriptAtDefaultZoom() {
        XCTAssertNil(WebScripts.zoom(level: 100, mode: .standard, disableUserZoom: false))
    }

    func testZoomScriptCarriesTheSettings() throws {
        let script = try XCTUnwrap(WebScripts.zoom(level: 125, mode: .fit, disableUserZoom: true))
        XCTAssertTrue(script.contains("var ZOOM = 125 / 100;"))
        XCTAssertTrue(script.contains("var FIT = true;"))
        XCTAssertTrue(script.contains("var DISABLE_USER_ZOOM = true;"))
    }

    func testDisablingUserZoomAloneStillInjects() {
        XCTAssertNotNil(WebScripts.zoom(level: 100, mode: .standard, disableUserZoom: true))
    }
}
