import CryptoKit
import Foundation
import Security

/// Self-signed certificates for local HTTPS pages (Home Assistant on the LAN), as the Android app
/// accepts them: trust one certificate, identified by its SHA-256 fingerprint.
///
/// A refused certificate is offered in a "proceed or cancel" dialog on the kiosk, as on Android, and
/// remembered once accepted. The administrator can also trust it or remove it in the settings, or
/// accept every certificate (local networks with many self-signed devices: NVR, cameras).
@MainActor
final class CertificateTrust: ObservableObject {
    struct Certificate: Codable, Equatable, Identifiable {
        var host: String
        var subject: String
        /// SHA-256 of the leaf certificate (DER), uppercase hex without separators.
        var fingerprint: String
        var id: String { fingerprint }

        /// `AB:CD:...` for display, like the Android dialog.
        var formattedFingerprint: String {
            stride(from: 0, to: fingerprint.count, by: 2).map { offset in
                let start = fingerprint.index(fingerprint.startIndex, offsetBy: offset)
                return String(fingerprint[start..<fingerprint.index(start, offsetBy: 2)])
            }.joined(separator: ":")
        }
    }

    private static let key = "ios.trustedCertificates"
    static let acceptAllKey = "ios.acceptAllCertificates"
    private let defaults: UserDefaults

    @Published private(set) var trusted: [Certificate]
    /// The last certificate refused by the kiosk page, shown in the settings to be trusted.
    @Published private(set) var lastRefused: Certificate?
    /// Accept any certificate the system refuses, without asking. Off by default.
    @Published var acceptAll: Bool {
        didSet { defaults.set(acceptAll, forKey: Self.acceptAllKey) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        acceptAll = defaults.bool(forKey: Self.acceptAllKey)
        trusted = (defaults.data(forKey: Self.key)).flatMap { try? JSONDecoder().decode([Certificate].self, from: $0) } ?? []
    }

    func isTrusted(_ fingerprint: String) -> Bool {
        trusted.contains { $0.fingerprint == fingerprint }
    }

    func refused(_ certificate: Certificate) {
        guard !isTrusted(certificate.fingerprint) else { return }
        lastRefused = certificate
    }

    func trust(_ certificate: Certificate) {
        if !isTrusted(certificate.fingerprint) { trusted.append(certificate) }
        if lastRefused?.fingerprint == certificate.fingerprint { lastRefused = nil }
        save()
    }

    func remove(_ certificate: Certificate) {
        trusted.removeAll { $0.fingerprint == certificate.fingerprint }
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(trusted), forKey: Self.key)
    }

    // MARK: - Server trust evaluation (pure, unit tested)

    enum Decision: Equatable {
        /// The system trusts the certificate: normal handling.
        case systemTrusted
        /// Not trusted by the system, but trusted by the administrator.
        case trustedByAdmin
        /// Not trusted by the system, accepted because "Accept All Certificates" is on.
        case acceptedAll
        /// Refused: the load fails with a certificate error.
        case refused(Certificate)
    }

    /// Decides for a server trust challenge. `systemOK` is the result of the system evaluation.
    nonisolated static func decide(systemOK: Bool, host: String, leaf: SecCertificate?,
                                   isTrusted: (String) -> Bool, acceptAll: Bool = false) -> Decision {
        if systemOK { return .systemTrusted }
        if acceptAll { return .acceptedAll }
        guard let leaf else { return .refused(Certificate(host: host, subject: "", fingerprint: "")) }
        let certificate = describe(leaf, host: host)
        return isTrusted(certificate.fingerprint) ? .trustedByAdmin : .refused(certificate)
    }

    nonisolated static func describe(_ certificate: SecCertificate, host: String) -> Certificate {
        let der = SecCertificateCopyData(certificate) as Data
        let fingerprint = SHA256.hash(data: der).map { String(format: "%02X", $0) }.joined()
        let subject = SecCertificateCopySubjectSummary(certificate) as String? ?? ""
        return Certificate(host: host, subject: subject, fingerprint: fingerprint)
    }

    /// Certificate errors of URLSession / WebKit (bad, untrusted, unknown root, expired...).
    nonisolated static func isCertificateError(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == NSURLErrorDomain
            && (NSURLErrorServerCertificateNotYetValid...NSURLErrorSecureConnectionFailed).contains(error.code)
    }
}
