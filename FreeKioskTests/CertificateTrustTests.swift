import Security
import XCTest
@testable import FreeKiosk

@MainActor
final class CertificateTrustTests: XCTestCase {
    /// Self-signed certificate generated for this test (CN=homeassistant.local), and the SHA-256 of its
    /// DER bytes computed by `shasum -a 256`.
    private static let der = Data(base64Encoded: "MIICuDCCAaACCQCNXMhvIsF1szANBgkqhkiG9w0BAQsFADAeMRwwGgYDVQQDDBNob21lYXNzaXN0YW50LmxvY2FsMB4XDTI2MTEyNTE3MDk0N1oXDTM2MTEyMjE3MDk0N1owHjEcMBoGA1UEAwwTaG9tZWFzc2lzdGFudC5sb2NhbDCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBAMijyI4oI0UKBpUNvqf4530APyMpzigEm5EzFbVPmzzuAlDpM20Zm/gqnLSKckD7/shs5ydMiWvW+1eJXpQlhUWI/yq8WUG5pUIIRCGq7v9kEQsZvSXJSphSF2h+e7Yq3TzbjptoHSWtO5ovDF7Dvzrxqt7ZiMp2wgsCjBUW8bIr0FQXTkX1UgNwEqyJt5Ejk3lVBrx9/XQdcczeGuyKJoiwxaLvrOednwo2H5cKklCo7X4lNELfqtyfJSNZJ2JKBI7yZ8mY+p7WTUI3xW74+ymH83QKu/gKN6uDlKBQ6x2B7gpxoPvFVt6us23pn9EzSKzGDFiLHTzpZqyRTyq8JksCAwEAATANBgkqhkiG9w0BAQsFAAOCAQEAS5TnWVj/cDwSNzsycBT579Hrr+R84g6QjPHzh46cY9bKio2df+teMJaEdQqY8x6fD9mfF0Ue61VJkWndWwVPXYKAwrrrOfq0HppwYgG8+TeClbjtyuy1Y1HH+n8r97eG2V9GVP/AZTGSDri30PDoyMgDlAY+vDYM7rzZn44iHlgH8YymldWi7CyzIsoOcRHuJ43H4xRPKL2jz0zFhor/etnbb5kwIO3CerFXad+Y5D1Y/dL0NBNRHJ6ueULVkXoGLXM+Cd8ZIfFGBuUIxpCGstmQWjdEXyslc1JMSP9EzI7HmYqK9BCJru/vpe3IyBa8njaaoChRzOJTVXFg4xoCxQ==")!
    private static let fingerprint = "A62DCCABA5CF6C021A756232A8A24C7FB466C0AB4D2B164EEEE4DAB71CF4F027"

    private var suiteName = ""
    private var defaults: UserDefaults!
    private var certificate: SecCertificate!

    override func setUp() async throws {
        suiteName = "CertificateTrustTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        certificate = try XCTUnwrap(SecCertificateCreateWithData(nil, Self.der as CFData))
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testDescribesTheLeafCertificate() {
        let described = CertificateTrust.describe(certificate, host: "192.168.1.10")
        XCTAssertEqual(described.fingerprint, Self.fingerprint, "same SHA-256 as shasum")
        XCTAssertEqual(described.subject, "homeassistant.local")
        XCTAssertEqual(described.formattedFingerprint.split(separator: ":").count, 32)
    }

    func testDecision() {
        XCTAssertEqual(CertificateTrust.decide(systemOK: true, host: "h", leaf: certificate, isTrusted: { _ in false }),
                       .systemTrusted)
        guard case .refused(let refused) = CertificateTrust.decide(systemOK: false, host: "h", leaf: certificate,
                                                                    isTrusted: { _ in false }) else {
            return XCTFail("an unknown self-signed certificate is refused")
        }
        XCTAssertEqual(refused.fingerprint, Self.fingerprint)
        XCTAssertEqual(CertificateTrust.decide(systemOK: false, host: "h", leaf: certificate,
                                               isTrusted: { $0 == Self.fingerprint }), .trustedByAdmin)
        XCTAssertEqual(CertificateTrust.decide(systemOK: false, host: "h", leaf: certificate,
                                               isTrusted: { _ in false }, acceptAll: true), .acceptedAll)
        XCTAssertEqual(CertificateTrust.decide(systemOK: true, host: "h", leaf: certificate,
                                               isTrusted: { _ in false }, acceptAll: true), .systemTrusted,
                       "a valid certificate keeps the normal handling")
    }

    func testAcceptAllIsOffByDefaultAndSurvivesARestart() {
        XCTAssertFalse(CertificateTrust(defaults: defaults).acceptAll)
        CertificateTrust(defaults: defaults).acceptAll = true
        XCTAssertTrue(CertificateTrust(defaults: defaults).acceptAll)
    }

    func testTrustSurvivesARestartAndCanBeRemoved() {
        let store = CertificateTrust(defaults: defaults)
        let described = CertificateTrust.describe(certificate, host: "192.168.1.10")
        store.refused(described)
        XCTAssertEqual(store.lastRefused, described)

        store.trust(described)
        XCTAssertNil(store.lastRefused)
        XCTAssertTrue(CertificateTrust(defaults: defaults).isTrusted(Self.fingerprint))

        store.remove(described)
        XCTAssertFalse(CertificateTrust(defaults: defaults).isTrusted(Self.fingerprint))
    }

    func testCertificateErrors() {
        XCTAssertTrue(CertificateTrust.isCertificateError(NSError(domain: NSURLErrorDomain, code: NSURLErrorServerCertificateUntrusted)))
        XCTAssertTrue(CertificateTrust.isCertificateError(NSError(domain: NSURLErrorDomain, code: NSURLErrorServerCertificateHasBadDate)))
        XCTAssertFalse(CertificateTrust.isCertificateError(NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)))
    }
}
