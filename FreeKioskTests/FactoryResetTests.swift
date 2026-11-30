import XCTest
@testable import FreeKiosk

@MainActor
final class FactoryResetTests: XCTestCase {
    func testErasesSettingsAndSecretsButKeepsTheInstallMarker() throws {
        let name = "FactoryResetTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let secrets = InMemorySecretStore()

        let settings = KioskSettings(defaults: defaults, secrets: secrets)
        settings.setURL("https://example.com")
        settings.dashboardMode = true
        settings.setBasicAuthPassword("secret")
        let pin = PinStore(secrets: secrets, defaults: defaults)
        XCTAssertTrue(pin.setPIN("4821"))
        let certificates = CertificateTrust(defaults: defaults)
        certificates.acceptAll = true
        defaults.set(true, forKey: FirstLaunch.markerKey)

        FactoryReset.clearStorage(defaults: defaults, domain: name, secrets: secrets)

        let fresh = KioskSettings(defaults: defaults, secrets: secrets)
        XCTAssertNil(fresh.startURL)
        XCTAssertFalse(fresh.dashboardMode)
        XCTAssertFalse(fresh.hasContent, "back to the first-launch setup")
        XCTAssertEqual(fresh.basicAuthPassword, "")
        XCTAssertFalse(PinStore(secrets: secrets, defaults: defaults).hasPIN, "the PIN is erased, as on Android")
        XCTAssertFalse(CertificateTrust(defaults: defaults).acceptAll)
        XCTAssertTrue(defaults.bool(forKey: FirstLaunch.markerKey),
                      "kept, or the next launch would erase the PIN chosen after the reset")
    }

    func testEnrollmentErasesTheSettingsButKeepsTheNewCloudKey() throws {
        let name = "FactoryResetTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let secrets = InMemorySecretStore()

        let settings = KioskSettings(defaults: defaults, secrets: secrets)
        settings.setURL("https://example.com")
        XCTAssertTrue(PinStore(secrets: secrets, defaults: defaults).setPIN("4821"))
        let key = CloudCredentials(deviceID: "dev1", apiKey: "fk_k", cloudURL: URL(string: "https://dev.freekiosk.app")!,
                                   organizationName: "Acme")
        XCTAssertTrue(key.save(to: secrets))

        FactoryReset.clearStorage(defaults: defaults, domain: name, secrets: secrets, keepingCloudKey: true)

        XCTAssertNil(KioskSettings(defaults: defaults, secrets: secrets).startURL)
        XCTAssertFalse(PinStore(secrets: secrets, defaults: defaults).hasPIN, "the PIN is erased, as on Android")
        XCTAssertEqual(CloudCredentials.load(from: secrets)?.apiKey, "fk_k")

        FactoryReset.clearStorage(defaults: defaults, domain: name, secrets: secrets)
        XCTAssertNil(CloudCredentials.load(from: secrets), "a reset erases the key too")
    }
}
