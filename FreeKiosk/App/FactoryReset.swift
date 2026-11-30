import Foundation
import WebKit

/// "Reset All Settings", as on Android (`handleResetSettings`): every setting, the PIN, the website
/// password, the trusted certificates and the web data (cookies, cache, storage) are erased, and the
/// app starts again as on its first launch.
///
/// Enrolling in FreeKiosk Cloud erases the same, except the new cloud key: the device is then
/// configured from the cloud (Android `CloudSyncService.enroll`).
enum FactoryReset {
    /// Erases the stored state. The web data is cleared asynchronously; `done` runs on the main
    /// queue once everything is gone, and the caller then rebuilds the app from the empty storage.
    @MainActor
    static func perform(defaults: UserDefaults = .standard, domain: String? = Bundle.main.bundleIdentifier,
                        secrets: SecretStore = KeychainStore(), clearWebData: Bool = true,
                        keepingCloudKey: Bool = false, done: @escaping @MainActor () -> Void) {
        clearStorage(defaults: defaults, domain: domain, secrets: secrets, keepingCloudKey: keepingCloudKey)
        guard clearWebData else { return done() }
        WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                                modifiedSince: .distantPast) {
            MainActor.assumeIsolated { done() }
        }
    }

    static func clearStorage(defaults: UserDefaults, domain: String?, secrets: SecretStore,
                             keepingCloudKey: Bool = false) {
        // The install marker survives: without it the next launch would take the reset app for a
        // reinstall and erase the PIN chosen after the reset (see `FirstLaunch`).
        let installed = defaults.bool(forKey: FirstLaunch.markerKey)
        if let domain { defaults.removePersistentDomain(forName: domain) }
        if installed { defaults.set(true, forKey: FirstLaunch.markerKey) }
        for key in FirstLaunch.secretKeys where !(keepingCloudKey && key == CloudCredentials.secretKey) {
            secrets.set(nil, for: key)
        }
    }
}
