import XCTest
@testable import FreeKiosk

@MainActor
final class PinStoreTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var secrets: InMemorySecretStore!
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() async throws {
        suiteName = "PinStoreTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        secrets = InMemorySecretStore()
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeStore() -> PinStore {
        PinStore(secrets: secrets, defaults: defaults, now: { [unowned self] in self.clock })
    }

    func testNoDefaultPIN() {
        let store = makeStore()
        XCTAssertFalse(store.hasPIN)
        XCTAssertNotEqual(store.verify("1234", maxAttempts: 5), .accepted)
    }

    func testFormat() {
        XCTAssertTrue(PinStore.isValidFormat("1234"))
        XCTAssertTrue(PinStore.isValidFormat("123456789012"))
        XCTAssertFalse(PinStore.isValidFormat("123"))
        XCTAssertFalse(PinStore.isValidFormat("1234567890123"))
        XCTAssertFalse(PinStore.isValidFormat("12a4"))
        XCTAssertFalse(PinStore.isValidFormat("١٢٣٤"), "only ASCII digits")
    }

    func testStoresAHashNotThePIN() throws {
        makeStore().setPIN("4821")
        let stored = try XCTUnwrap(secrets.data(for: "pin.hash"))
        XCTAssertEqual(stored.count, 64, "32-byte salt + 32-byte PBKDF2-SHA256 key")
        XCTAssertNil(String(data: stored, encoding: .utf8)?.range(of: "4821"))
    }

    func testVerifiesAcrossRestarts() {
        makeStore().setPIN("4821")
        let restarted = makeStore()
        XCTAssertTrue(restarted.hasPIN)
        XCTAssertEqual(restarted.verify("4821", maxAttempts: 5), .accepted)
    }

    func testCountsDownThenLocksOutFor15Minutes() {
        makeStore().setPIN("4821")
        let store = makeStore()
        XCTAssertEqual(store.verify("0000", maxAttempts: 3), .rejected(attemptsRemaining: 2))
        XCTAssertEqual(store.verify("0000", maxAttempts: 3), .rejected(attemptsRemaining: 1))
        guard case .lockedOut(let until) = store.verify("0000", maxAttempts: 3) else {
            return XCTFail("expected a lockout")
        }
        XCTAssertEqual(until, clock.addingTimeInterval(15 * 60))

        // Even the right PIN is refused, also after a restart.
        XCTAssertEqual(makeStore().verify("4821", maxAttempts: 3), .lockedOut(until: until))

        clock = clock.addingTimeInterval(15 * 60 + 1)
        XCTAssertEqual(makeStore().verify("4821", maxAttempts: 3), .accepted)
    }

    func testCorrectPINResetsTheFailures() {
        makeStore().setPIN("4821")
        let store = makeStore()
        _ = store.verify("0000", maxAttempts: 3)
        _ = store.verify("0000", maxAttempts: 3)
        XCTAssertEqual(store.verify("4821", maxAttempts: 3), .accepted)
        XCTAssertEqual(store.verify("0000", maxAttempts: 3), .rejected(attemptsRemaining: 2))
    }

    func testAuthorizationLasts60Seconds() {
        let store = makeStore()
        store.setPIN("4821")
        XCTAssertTrue(store.isAuthorized)
        clock = clock.addingTimeInterval(59)
        XCTAssertTrue(store.isAuthorized)
        clock = clock.addingTimeInterval(2)
        XCTAssertFalse(store.isAuthorized)

        XCTAssertEqual(store.verify("4821", maxAttempts: 5), .accepted)
        store.endAuthorization()
        XCTAssertFalse(store.isAuthorized)
    }
}

final class TapSequenceTests: XCTestCase {
    private let spot = CGPoint(x: 100, y: 100)

    func testFiveTapsOnTheSameSpotOpen() {
        var taps = TapSequence(count: 5, timeout: 1.5)
        for i in 0..<4 { XCTAssertFalse(taps.register(spot, at: Double(i) * 0.2)) }
        XCTAssertTrue(taps.register(spot, at: 0.8))
        XCTAssertFalse(taps.register(spot, at: 0.9), "the sequence starts over after opening")
    }

    func testTooSlowStartsOver() {
        var taps = TapSequence(count: 5, timeout: 1.5)
        for i in 0..<4 { _ = taps.register(spot, at: Double(i) * 0.4) } // 4th tap at 1.2 s
        XCTAssertFalse(taps.register(spot, at: 1.6), "1.6 s after the first tap")
    }

    func testFarTapStartsOver() {
        var taps = TapSequence(count: 3, timeout: 1.5)
        _ = taps.register(spot, at: 0)
        _ = taps.register(spot, at: 0.1)
        XCTAssertFalse(taps.register(CGPoint(x: 300, y: 100), at: 0.2), "200 pt away")
        XCTAssertFalse(taps.register(CGPoint(x: 300, y: 100), at: 0.3))
        XCTAssertTrue(taps.register(CGPoint(x: 340, y: 130), at: 0.4), "50 pt from the new first tap")
    }
}

@MainActor
final class SettingsDraftTests: XCTestCase {
    func testSaveAppliesEverythingOrNothing() throws {
        let suiteName = "SettingsDraftTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = KioskSettings(defaults: defaults)
        settings.setURL("https://example.com")

        var draft = SettingsDraft(settings)
        draft.url = "not a url"
        draft.zoomLevel = 150
        XCTAssertFalse(draft.apply(to: settings))
        XCTAssertEqual(settings.zoomLevel, 100, "nothing saved when the URL is invalid")

        draft.url = "intranet.local/board"
        draft.customUserAgent = "  Kiosk/2  "
        draft.returnTapCount = 99
        XCTAssertTrue(draft.apply(to: settings))
        XCTAssertEqual(settings.startURL?.absoluteString, "https://intranet.local/board")
        XCTAssertEqual(settings.zoomLevel, 150)
        XCTAssertEqual(settings.customUserAgent, "Kiosk/2")
        XCTAssertEqual(settings.returnTapCount, 10)

        let security = try XCTUnwrap(settings.exportConfig()["security"] as? [String: Any])
        XCTAssertEqual(security["returnTapCount"] as? Int, 10)
        XCTAssertEqual(security["pinMaxAttempts"] as? Int, 5)
        XCTAssertEqual(security["returnTapTimeout"] as? Int, 1500)
    }
}

@MainActor
final class PinStoreFailureTests: XCTestCase {
    func testRefusedKeychainWriteIsReported() throws {
        let suiteName = "PinStoreFailureTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let secrets = InMemorySecretStore()
        secrets.failsWrites = true
        let store = PinStore(secrets: secrets, defaults: defaults)
        XCTAssertFalse(store.setPIN("4821"))
        XCTAssertFalse(store.hasPIN)
        XCTAssertFalse(store.isAuthorized)
    }

    func testSettingsAcceptNumbersStoredAsText() throws {
        let suiteName = "TextValues-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("5000", forKey: "security.returnTapTimeout")
        defaults.set("true", forKey: "general.autoReload")
        defaults.set("0.7", forKey: "display.defaultBrightness")
        let settings = KioskSettings(defaults: defaults)
        XCTAssertEqual(settings.returnTapTimeout, 5000)
        XCTAssertTrue(settings.autoReload)
        XCTAssertEqual(settings.defaultBrightness, 0.7)
    }
}

final class GuidedAccessTests: XCTestCase {
    func testAdminAccessRule() {
        XCTAssertTrue(GuidedAccessMonitor.adminAccessAllowed(guidedAccessOn: false, settingsAccessAllowed: false),
                      "outside Guided Access the restriction does not apply")
        XCTAssertTrue(GuidedAccessMonitor.adminAccessAllowed(guidedAccessOn: true, settingsAccessAllowed: true))
        XCTAssertFalse(GuidedAccessMonitor.adminAccessAllowed(guidedAccessOn: true, settingsAccessAllowed: false))
    }

    func testRestrictionIsDeclared() {
        let delegate = AppDelegate()
        XCTAssertEqual(delegate.guidedAccessRestrictionIdentifiers, [GuidedAccessMonitor.settingsRestriction])
        XCTAssertEqual(delegate.textForGuidedAccessRestriction(withIdentifier: GuidedAccessMonitor.settingsRestriction),
                       "FreeKiosk Settings")
    }

    func testGuideCoversTheIssueSteps() {
        let text = GuidedAccessGuide.steps.map { String(localized: $0.title) + " " + String(localized: $0.detail) }.joined(separator: " ")
        for step in ["Guided Access on", "Passcode", "Side Button", "Display Auto-Lock", "triple-click"] {
            XCTAssertTrue(text.contains(step), step)
        }
    }
}

final class FirstLaunchTests: XCTestCase {
    private let suiteName = "FirstLaunchTests"
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        UserDefaults().removePersistentDomain(forName: suiteName)
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testANewInstallDropsTheSecretsOfAPreviousOne() {
        let secrets = InMemorySecretStore()
        secrets.set(Data([1]), for: "pin.hash")
        secrets.set(Data([2]), for: KioskSettings.Key.basicAuthPassword)
        FirstLaunch.clearLeftoverSecrets(defaults: defaults, secrets: secrets)
        XCTAssertNil(secrets.data(for: "pin.hash"))
        XCTAssertNil(secrets.data(for: KioskSettings.Key.basicAuthPassword))
        XCTAssertTrue(defaults.bool(forKey: FirstLaunch.markerKey))
    }

    func testLaterLaunchesKeepTheSecrets() {
        let secrets = InMemorySecretStore()
        FirstLaunch.clearLeftoverSecrets(defaults: defaults, secrets: secrets)
        secrets.set(Data([1]), for: "pin.hash")
        FirstLaunch.clearLeftoverSecrets(defaults: defaults, secrets: secrets)
        XCTAssertEqual(secrets.data(for: "pin.hash"), Data([1]))
    }

    func testAFailedClearIsRetriedNextLaunch() {
        let secrets = InMemorySecretStore()
        secrets.failsWrites = true
        FirstLaunch.clearLeftoverSecrets(defaults: defaults, secrets: secrets)
        XCTAssertFalse(defaults.bool(forKey: FirstLaunch.markerKey))
    }
}

final class AppVersionTests: XCTestCase {
    /// Support asks for this line: "1.0.0 (2)", version then build, both from Info.plist.
    @MainActor func testSettingsShowVersionAndBuild() {
        XCTAssertNotNil(SettingsView.appVersion.range(of: #"^\d+\.\d+\.\d+ \(\d+\)$"#, options: .regularExpression),
                        SettingsView.appVersion)
    }
}
