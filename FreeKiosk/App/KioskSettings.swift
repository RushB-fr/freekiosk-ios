import Foundation

/// Local kiosk settings. Keys follow the cloud config shape (`general.url`, ...) so config sync
/// can map them directly later.
@MainActor
final class KioskSettings: ObservableObject {
    private enum Key {
        static let url = "general.url"
    }

    private let defaults: UserDefaults

    @Published private(set) var startURL: URL?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        startURL = defaults.string(forKey: Key.url).flatMap(Self.normalizedURL)
    }

    /// Saves the page to display. Returns false when `raw` is not a usable http(s) address.
    @discardableResult
    func setURL(_ raw: String) -> Bool {
        guard let url = Self.normalizedURL(raw) else { return false }
        defaults.set(url.absoluteString, forKey: Key.url)
        startURL = url
        return true
    }

    /// Accepts what an operator types: trims it and assumes https when the scheme is missing.
    nonisolated static func normalizedURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let components = URLComponents(string: candidate),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty
        else { return nil }
        return components.url
    }
}
