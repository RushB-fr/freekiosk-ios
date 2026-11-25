import Foundation
import Security

/// Small secret storage: the PIN hash goes to the Keychain, tests use the in-memory version.
protocol SecretStore: AnyObject {
    func data(for key: String) -> Data?
    /// Returns false when the value could not be stored (or deleted).
    @discardableResult func set(_ data: Data?, for key: String) -> Bool
}

/// Keychain items of this app, readable once the device has been unlocked after a reboot
/// (a kiosk is rarely locked, and must still check the PIN after a restart).
final class KeychainStore: SecretStore {
    private let service: String

    init(service: String = "com.freekiosk.ios") {
        self.service = service
    }

    func data(for key: String) -> Data? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    @discardableResult
    func set(_ data: Data?, for key: String) -> Bool {
        let deleted = SecItemDelete(baseQuery(key) as CFDictionary)
        guard let data else { return deleted == errSecSuccess || deleted == errSecItemNotFound }
        var item = baseQuery(key)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    private func baseQuery(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
    }
}

final class InMemorySecretStore: SecretStore {
    private var values: [String: Data] = [:]
    func data(for key: String) -> Data? { values[key] }
    var failsWrites = false
    @discardableResult
    func set(_ data: Data?, for key: String) -> Bool {
        guard !failsWrites else { return false }
        values[key] = data
        return true
    }
}
