import UIKit
import XCTest
@testable import FreeKiosk

final class InactivityReturnTests: XCTestCase {
    private let start = URL(string: "https://example.com/home")!
    private let rules = InactivityReturn.Rules(enabled: true, delay: 60, clearCache: false, scrollTop: true)

    func testNothingBeforeTheDelayOrWhenDisabled() {
        let other = URL(string: "https://example.com/other")
        XCTAssertEqual(InactivityReturn.action(rules: rules, idle: 59, current: other, start: start), .none)
        var off = rules; off.enabled = false
        XCTAssertEqual(InactivityReturn.action(rules: off, idle: 600, current: other, start: start), .none)
    }

    func testGoesHomeFromAnotherPage() {
        let other = URL(string: "https://example.com/other")
        XCTAssertEqual(InactivityReturn.action(rules: rules, idle: 60, current: other, start: start),
                       .goHome(clearCache: false))
        var clearing = rules; clearing.clearCache = true
        XCTAssertEqual(InactivityReturn.action(rules: clearing, idle: 60, current: other, start: start),
                       .goHome(clearCache: true))
    }

    func testOnTheStartPageScrollsToTopOrDoesNothing() {
        let same = URL(string: "https://example.com/home/#section")
        XCTAssertEqual(InactivityReturn.action(rules: rules, idle: 60, current: same, start: start), .scrollTop)
        var noScroll = rules; noScroll.scrollTop = false
        XCTAssertEqual(InactivityReturn.action(rules: noScroll, idle: 60, current: same, start: start), .none)
    }

    func testSamePageIgnoresTrailingSlashFragmentAndCase() {
        XCTAssertTrue(InactivityReturn.isSamePage(URL(string: "https://EXAMPLE.com/home/#a"), start))
        XCTAssertFalse(InactivityReturn.isSamePage(URL(string: "https://example.com/home?x=1"), start))
        XCTAssertFalse(InactivityReturn.isSamePage(nil, start))
    }
}

@MainActor
final class OrientationLockTests: XCTestCase {
    func testMasks() {
        XCTAssertEqual(OrientationLock.mask(for: .auto, idiom: .pad), .all)
        XCTAssertEqual(OrientationLock.mask(for: .auto, idiom: .phone), .allButUpsideDown)
        XCTAssertEqual(OrientationLock.mask(for: .portrait, idiom: .phone), .portrait)
        XCTAssertEqual(OrientationLock.mask(for: .landscape, idiom: .phone), .landscapeRight)
        XCTAssertEqual(OrientationLock.mask(for: .reverseLandscape, idiom: .pad), .landscapeLeft)
        XCTAssertEqual(OrientationLock.mask(for: .reversePortrait, idiom: .pad), .portraitUpsideDown)
        XCTAssertEqual(OrientationLock.mask(for: .reversePortrait, idiom: .phone), .portrait,
                       "iPhone does not support upside down: never ask for it")
    }
}

@MainActor
final class WebOptionsSettingsTests: XCTestCase {
    func testDefaultsMatchAndroidAndSurviveARestart() throws {
        let suiteName = "WebOptions-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = KioskSettings(defaults: defaults)
        XCTAssertFalse(settings.inactivityEnabled)
        XCTAssertEqual(settings.inactivityDelay, 60)
        XCTAssertTrue(settings.inactivityResetOnNav)
        XCTAssertTrue(settings.inactivityScrollTop)
        XCTAssertEqual(settings.backButtonX, 2)
        XCTAssertEqual(settings.backButtonY, 10)
        XCTAssertEqual(settings.screenOrientation, .auto)

        settings.inactivityEnabled = true
        settings.inactivityDelay = 99_999
        settings.backButtonX = -5
        settings.screenOrientation = .reverseLandscape
        settings.pullToRefresh = true

        let restarted = KioskSettings(defaults: defaults)
        XCTAssertTrue(restarted.inactivityEnabled)
        XCTAssertEqual(restarted.inactivityDelay, 3600, "clamped to the Android bound")
        XCTAssertEqual(restarted.backButtonX, 0)
        XCTAssertEqual(restarted.screenOrientation, .reverseLandscape)
        XCTAssertTrue(restarted.pullToRefresh)

        let general = try XCTUnwrap(restarted.exportConfig()["general"] as? [String: Any])
        let display = try XCTUnwrap(restarted.exportConfig()["display"] as? [String: Any])
        XCTAssertEqual(display["screenOrientation"] as? String, "reverse_landscape", "under display, as on Android")
        let inactivity = try XCTUnwrap(general["inactivityReturn"] as? [String: Any])
        XCTAssertEqual(inactivity["delay"] as? Int, 3600)
        XCTAssertNotNil(general["webviewBackButton"] as? [String: Any])
        XCTAssertTrue(JSONSerialization.isValidJSONObject(restarted.exportConfig()))
    }
}

@MainActor
final class BasicAuthTests: XCTestCase {
    func testCredentialsOnlyForConfiguredHostsAndNeverExported() throws {
        let name = "BasicAuth-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let secrets = InMemorySecretStore()
        let settings = KioskSettings(defaults: defaults, secrets: secrets)
        settings.setURL("https://ha.local:8123/lovelace")
        XCTAssertNil(settings.basicAuthCredential(forHost: "ha.local"), "no username: disabled")

        settings.basicAuthUsername = "kiosk"
        XCTAssertTrue(settings.setBasicAuthPassword("s3cret"))
        let credential = try XCTUnwrap(settings.basicAuthCredential(forHost: "HA.local"))
        XCTAssertEqual(credential.user, "kiosk")
        XCTAssertEqual(credential.password, "s3cret")
        XCTAssertNil(settings.basicAuthCredential(forHost: "evil.example"), "never sent to another host")

        let restarted = KioskSettings(defaults: defaults, secrets: secrets)
        XCTAssertEqual(restarted.basicAuthPassword, "s3cret", "kept in the secret store")
        let exported = String(data: try JSONSerialization.data(withJSONObject: restarted.exportConfig()), encoding: .utf8)!
        XCTAssertFalse(exported.contains("s3cret"), "the password is never in the config")
        XCTAssertFalse(String(data: try KioskBackup.export(restarted), encoding: .utf8)!.contains("s3cret"))
    }
}

final class ScreensaverTests: XCTestCase {
    func testStartsAfterTheDelayOnlyWhenEnabled() {
        XCTAssertFalse(Screensaver.shouldStart(enabled: true, inactivityEnabled: true, delayMilliseconds: 600_000, idle: 599))
        XCTAssertTrue(Screensaver.shouldStart(enabled: true, inactivityEnabled: true, delayMilliseconds: 600_000, idle: 600))
        XCTAssertFalse(Screensaver.shouldStart(enabled: false, inactivityEnabled: true, delayMilliseconds: 5000, idle: 999))
        XCTAssertFalse(Screensaver.shouldStart(enabled: true, inactivityEnabled: false, delayMilliseconds: 5000, idle: 999))
    }

    @MainActor
    func testDefaultsMatchAndroid() throws {
        let name = "Screensaver-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = KioskSettings(defaults: defaults, secrets: InMemorySecretStore())
        XCTAssertFalse(settings.screensaverEnabled)
        XCTAssertTrue(settings.screensaverInactivityEnabled)
        XCTAssertEqual(settings.screensaverInactivityDelay, 600_000, "10 minutes")
        XCTAssertEqual(settings.screensaverBrightness, 0)
        XCTAssertEqual(settings.screensaverType, .dim)
    }
}

/// A Swift method whose labels differ from the protocol requirement compiles (with only a
/// "nearly matches" warning) but WebKit never calls it. Check the Objective-C selectors.
final class WebViewDelegateSelectorTests: XCTestCase {
    func testPermissionDelegatesMatchWebKitSelectors() throws {
        let coordinator: AnyClass = KioskWebView.Coordinator.self
        XCTAssertTrue(coordinator.instancesRespond(to: NSSelectorFromString(
            "webView:requestMediaCapturePermissionForOrigin:initiatedByFrame:type:decisionHandler:")))
        guard #available(iOS 27.0, *) else { throw XCTSkip("the geolocation delegate exists from iOS 27") }
        XCTAssertTrue(coordinator.instancesRespond(to: NSSelectorFromString(
            "webView:requestGeolocationPermissionForOrigin:initiatedByFrame:decisionHandler:")))
    }
}
