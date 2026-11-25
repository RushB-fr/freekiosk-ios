import CommonCrypto
import Foundation

/// The admin PIN, with the Android rules: PBKDF2-SHA256 (100 000 iterations, 32-byte salt),
/// lockout for 15 min after `maxAttempts` failures, and an authorization valid 60 s.
///
/// Difference with Android: there is no default PIN. The operator chooses one at setup.
@MainActor
final class PinStore: ObservableObject {
    nonisolated static let iterations: UInt32 = 100_000
    nonisolated static let saltLength = 32
    nonisolated static let lockoutDuration: TimeInterval = 15 * 60
    nonisolated static let authorizationDuration: TimeInterval = 60
    nonisolated static let lengthRange = 4...12

    enum Verification: Equatable {
        case accepted
        case rejected(attemptsRemaining: Int)
        case lockedOut(until: Date)
    }

    private enum Key {
        static let hash = "pin.hash" // secret store: salt (32 bytes) + derived key (32 bytes)
        static let failedAttempts = "pin.failedAttempts"
        static let lockedUntil = "pin.lockedUntil"
    }

    private let secrets: SecretStore
    private let defaults: UserDefaults
    private let now: () -> Date

    @Published private(set) var hasPIN: Bool
    private var authorizedUntil: Date?

    init(secrets: SecretStore = KeychainStore(), defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.secrets = secrets
        self.defaults = defaults
        self.now = now
        hasPIN = secrets.data(for: Key.hash) != nil
    }

    /// Accepted PIN format: 4 to 12 digits.
    nonisolated static func isValidFormat(_ pin: String) -> Bool {
        lengthRange.contains(pin.count) && pin.allSatisfy(\.isASCIIDigit)
    }

    /// Sets a new PIN and authorizes the operator who just chose it.
    /// Returns false, keeping the previous state, when the Keychain refuses the write.
    @discardableResult
    func setPIN(_ pin: String) -> Bool {
        precondition(Self.isValidFormat(pin), "validate the format before calling setPIN")
        var salt = Data(count: Self.saltLength)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, Self.saltLength, $0.baseAddress!) }
        precondition(status == errSecSuccess, "no system randomness")
        guard secrets.set(salt + Self.derive(pin, salt: salt), for: Key.hash),
              secrets.data(for: Key.hash) != nil
        else { return false }
        hasPIN = true
        resetFailures()
        authorizedUntil = now().addingTimeInterval(Self.authorizationDuration)
        return true
    }

    /// Time until which the PIN cannot be tried, if locked.
    var lockedUntil: Date? {
        let date = defaults.object(forKey: Key.lockedUntil) as? Date
        guard let date, date > now() else { return nil }
        return date
    }

    /// True for 60 s after a correct PIN: reopening the settings does not ask again.
    var isAuthorized: Bool {
        guard let authorizedUntil else { return false }
        return authorizedUntil > now()
    }

    func endAuthorization() {
        authorizedUntil = nil
    }

    func verify(_ pin: String, maxAttempts: Int) -> Verification {
        if let lockedUntil { return .lockedOut(until: lockedUntil) }
        guard let stored = secrets.data(for: Key.hash), stored.count == Self.saltLength * 2 else {
            return .rejected(attemptsRemaining: maxAttempts)
        }
        let salt = stored.prefix(Self.saltLength)
        let expected = stored.suffix(Self.saltLength)
        if Self.constantTimeEqual(Self.derive(pin, salt: Data(salt)), Data(expected)) {
            resetFailures()
            authorizedUntil = now().addingTimeInterval(Self.authorizationDuration)
            return .accepted
        }
        let failures = defaults.integer(forKey: Key.failedAttempts) + 1
        if failures >= maxAttempts {
            let until = now().addingTimeInterval(Self.lockoutDuration)
            defaults.set(until, forKey: Key.lockedUntil)
            defaults.set(0, forKey: Key.failedAttempts)
            return .lockedOut(until: until)
        }
        defaults.set(failures, forKey: Key.failedAttempts)
        return .rejected(attemptsRemaining: maxAttempts - failures)
    }

    private func resetFailures() {
        defaults.removeObject(forKey: Key.failedAttempts)
        defaults.removeObject(forKey: Key.lockedUntil)
    }

    nonisolated private static func derive(_ pin: String, salt: Data) -> Data {
        let password = Array(pin.utf8)
        var derived = Data(count: saltLength)
        let status = derived.withUnsafeMutableBytes { out in
            salt.withUnsafeBytes { saltBytes in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    password.map { Int8(bitPattern: $0) }, password.count,
                    saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), iterations,
                    out.bindMemory(to: UInt8.self).baseAddress, saltLength
                )
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 failed")
        return derived
    }

    nonisolated private static func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        return zip(a, b).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
