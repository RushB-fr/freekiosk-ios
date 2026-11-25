import Foundation

/// How the page zoom is applied, as on Android (`general.zoom.mode`).
enum ZoomMode: String, CaseIterable {
    /// CSS zoom on `<html>`: good for most sites.
    case standard
    /// CSS zoom on `<body>`: dashboards such as Home Assistant re-flow to fill the screen.
    case fit
}

/// Local kiosk settings.
///
/// Storage keys are the dotted paths of the cloud config (`general.url`, `general.zoom.level`...),
/// taken from the Android `exportConfig`, so config sync can map them without translation.
/// Defaults are the Android ones unless noted.
@MainActor
final class KioskSettings: ObservableObject {
    enum Key {
        static let url = "general.url"
        static let autoReload = "general.autoReload"
        static let zoomLevel = "general.zoom.level"
        static let zoomMode = "general.zoom.mode"
        static let disableUserZoom = "general.zoom.disableUserZoom"
        static let disableOverscroll = "general.disableOverscroll"
        static let customUserAgent = "general.customUserAgent"
        static let brightnessManagement = "display.brightnessManagement"
        static let defaultBrightness = "display.defaultBrightness"
        static let returnTapCount = "security.returnTapCount"
        static let returnTapTimeout = "security.returnTapTimeout"
        static let pinMaxAttempts = "security.pinMaxAttempts"
    }

    /// Bounds offered in the settings for the secret gesture and the PIN attempts.
    static let tapCountRange = 3...10
    static let tapTimeoutRange = 1000...5000
    static let pinAttemptsRange = 3...10

    /// Zoom bounds offered in the settings (percent).
    static let zoomRange = 50...200

    private let defaults: UserDefaults

    @Published private(set) var startURL: URL?
    /// Reload the page 5 s after a load error.
    @Published var autoReload: Bool { didSet { defaults.set(autoReload, forKey: Key.autoReload) } }
    /// Page zoom in percent (100 = none).
    @Published var zoomLevel: Int {
        didSet {
            // @Published re-enters didSet on assignment: clamp once, persist on the second pass.
            let clamped = Self.zoomRange.clamped(zoomLevel)
            guard clamped == zoomLevel else { zoomLevel = clamped; return }
            defaults.set(zoomLevel, forKey: Key.zoomLevel)
        }
    }
    @Published var zoomMode: ZoomMode { didSet { defaults.set(zoomMode.rawValue, forKey: Key.zoomMode) } }
    /// Block pinch and double-tap zoom.
    @Published var disableUserZoom: Bool { didSet { defaults.set(disableUserZoom, forKey: Key.disableUserZoom) } }
    /// Remove the elastic bounce at the edges of the page.
    @Published var disableOverscroll: Bool { didSet { defaults.set(disableOverscroll, forKey: Key.disableOverscroll) } }
    /// Empty means the default (Safari-like) user agent.
    @Published var customUserAgent: String { didSet { defaults.set(customUserAgent, forKey: Key.customUserAgent) } }
    /// Set the screen brightness when the kiosk is shown.
    /// iOS default is `false` (Android: `true`): an iPad's brightness is left alone until asked.
    @Published var brightnessManagement: Bool {
        didSet { defaults.set(brightnessManagement, forKey: Key.brightnessManagement) }
    }
    /// Brightness applied when `brightnessManagement` is on, 0...1.
    @Published var defaultBrightness: Double {
        didSet {
            let clamped = min(max(defaultBrightness, 0), 1)
            guard clamped == defaultBrightness else { defaultBrightness = clamped; return }
            defaults.set(defaultBrightness, forKey: Key.defaultBrightness)
        }
    }

    /// Taps of the secret gesture that opens the settings.
    @Published var returnTapCount: Int { didSet { defaults.set(returnTapCount, forKey: Key.returnTapCount) } }
    /// Time allowed for the whole gesture, in milliseconds.
    @Published var returnTapTimeout: Int { didSet { defaults.set(returnTapTimeout, forKey: Key.returnTapTimeout) } }
    /// Wrong PINs before a 15 min lockout.
    @Published var pinMaxAttempts: Int { didSet { defaults.set(pinMaxAttempts, forKey: Key.pinMaxAttempts) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        startURL = defaults.string(forKey: Key.url).flatMap(Self.normalizedURL)
        autoReload = defaults.boolValue(Key.autoReload) ?? false
        zoomLevel = Self.zoomRange.clamped(defaults.intValue(Key.zoomLevel) ?? 100)
        zoomMode = defaults.string(forKey: Key.zoomMode).flatMap(ZoomMode.init) ?? .standard
        disableUserZoom = defaults.boolValue(Key.disableUserZoom) ?? false
        disableOverscroll = defaults.boolValue(Key.disableOverscroll) ?? false
        customUserAgent = defaults.string(forKey: Key.customUserAgent) ?? ""
        brightnessManagement = defaults.boolValue(Key.brightnessManagement) ?? false
        defaultBrightness = min(max(defaults.doubleValue(Key.defaultBrightness) ?? 0.5, 0), 1)
        returnTapCount = Self.tapCountRange.clamped(defaults.intValue(Key.returnTapCount) ?? 5)
        returnTapTimeout = Self.tapTimeoutRange.clamped(defaults.intValue(Key.returnTapTimeout) ?? 1500)
        pinMaxAttempts = Self.pinAttemptsRange.clamped(defaults.intValue(Key.pinMaxAttempts) ?? 5)
    }

    /// Saves the page to display. Returns false when `raw` is not a usable http(s) address.
    @discardableResult
    func setURL(_ raw: String) -> Bool {
        guard let url = Self.normalizedURL(raw) else { return false }
        defaults.set(url.absoluteString, forKey: Key.url)
        startURL = url
        return true
    }

    /// Settings that change how the web view is built. When this changes, the web view is recreated.
    var webViewIdentity: String {
        [startURL?.absoluteString ?? "", "\(zoomLevel)", zoomMode.rawValue, "\(disableUserZoom)",
         "\(disableOverscroll)", customUserAgent].joined(separator: "|")
    }

    /// The settings in the cloud config shape (`general` / `display` / `security`), as the Android
    /// `exportConfig` writes them. Only the keys the iOS app supports are included.
    func exportConfig() -> [String: Any] {
        [
            "general": [
                "displayMode": "webview",
                "url": startURL?.absoluteString ?? "",
                "autoReload": autoReload,
                "zoom": [
                    "level": zoomLevel,
                    "mode": zoomMode.rawValue,
                    "disableUserZoom": disableUserZoom,
                ],
                "disableOverscroll": disableOverscroll,
                "customUserAgent": customUserAgent,
            ],
            "display": [
                "brightnessManagement": brightnessManagement,
                "defaultBrightness": defaultBrightness,
            ],
            "security": [
                "returnMode": "tap_anywhere",
                "returnTapCount": returnTapCount,
                "returnTapTimeout": returnTapTimeout,
                "pinMode": "numeric",
                "pinMaxAttempts": pinMaxAttempts,
            ],
        ]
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

extension UserDefaults {
    // Values may arrive as numbers or as text (launch arguments, imported configs): accept both.
    func intValue(_ key: String) -> Int? {
        switch object(forKey: key) {
        case let number as NSNumber: number.intValue
        case let text as String: Int(text.trimmingCharacters(in: .whitespaces))
        default: nil
        }
    }

    func doubleValue(_ key: String) -> Double? {
        switch object(forKey: key) {
        case let number as NSNumber: number.doubleValue
        case let text as String: Double(text.trimmingCharacters(in: .whitespaces))
        default: nil
        }
    }

    func boolValue(_ key: String) -> Bool? {
        switch object(forKey: key) {
        case let number as NSNumber: number.boolValue
        case let text as String: ["true", "yes", "1"].contains(text.lowercased()) ? true
            : ["false", "no", "0"].contains(text.lowercased()) ? false : nil
        default: nil
        }
    }
}

extension ClosedRange where Bound: Comparable {
    func clamped(_ value: Bound) -> Bound {
        Swift.min(Swift.max(value, lowerBound), upperBound)
    }
}
