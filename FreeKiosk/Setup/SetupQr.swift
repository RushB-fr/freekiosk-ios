import Foundation

/// Setup QR code: a configuration read from a QR code at the first launch (see `SetupView`).
///
/// The code is made on freekiosk.app/setup-qr/, the same one the Android app reads
/// (`src/utils/setupQr.ts` in RushB-fr/freekiosk). It holds a small JSON object:
///
///     {"freekiosk":1,"url":"https://...","kiosk":true,"autoLaunch":true,"orientation":"auto",
///      "brightness":60,"statusBar":false,"pin":"1234","apiKey":"...","expires":"2026-12-31T22:59:59Z"}
///
/// Only `freekiosk` and `url` are required. What is missing is left to the usual setup (the PIN is
/// asked on the device when the code has none). Unknown fields are ignored. `kiosk`, `autoLaunch`,
/// `statusBar` and `apiKey` are read and checked like on Android, but iOS has nothing to apply them
/// to (no app-level lock, no start at boot, no status bar, no REST API): they are reported, not used.
///
/// Version 2 adds an optional `settings` object, read only when `freekiosk` is 2 (a version 1 code
/// ignores it like any unknown field). Its names are those of the Android structured config, in groups:
///
///     "settings":{"general":{"autoReload":true,"inactivityReturn":{"enabled":true,"delay":120}},
///                 "display":{"pullToRefresh":true,"zoom":{"level":100,"mode":"fit"}},
///                 "security":{"pinMaxAttempts":5,"acceptAllCertificates":false}}
///
/// See `SetupQr.Settings` for the list, the ranges and the iOS key behind each name. The version 1
/// fields stay at the top level and are not repeated inside `settings`.
///
/// The code is not signed: `expires` keeps an old printed code from configuring a device months
/// later, it is not a protection against someone who can edit a code. A code that carries a PIN is
/// a password on paper.
struct SetupQr: Equatable {
    /// The format versions this app reads: 1 (the page, the PIN and a few options) and 2 (adds `settings`).
    static let supportedVersions = [1, 2]
    /// Largest payload read, in characters; a real code is far smaller.
    static let maxLength = 2000

    enum Failure: Error, Equatable {
        case notQr // not a FreeKiosk code at all
        case version // a FreeKiosk code of a version this app does not know
        case expired
        case invalidURL
        case invalidField(String)
    }

    var url: URL
    var orientation: ScreenOrientation?
    /// 0 to 100 (percent).
    var brightness: Int?
    /// 4 to 6 digits; nil means "ask on the device".
    var pin: String?
    var expires: Date?
    /// Fields present in the code that iOS does not use: some of `kiosk`, `autoLaunch`, `statusBar`,
    /// `apiKey`, and the keys of `settings` this app does not know (as dotted paths).
    var unused: [String]
    /// The version 2 `settings`; empty for a version 1 code.
    var settings = Settings()

    /// True when the code carries a secret (PIN or API key), to warn before applying it.
    var carriesSecrets: Bool { pin != nil || unused.contains("apiKey") }

    /// Reads and checks the text of a scanned code. Nothing is applied here.
    static func parse(_ raw: String, now: Date = Date()) -> Result<SetupQr, Failure> {
        guard !raw.isEmpty, raw.count <= maxLength,
              let data = raw.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              object["freekiosk"] != nil
        else { return .failure(.notQr) }
        guard let v = object["freekiosk"] as? NSNumber, !isBool(v),
              let version = supportedVersions.first(where: { Double($0) == v.doubleValue })
        else { return .failure(.version) }

        var expires: Date?
        if let value = object["expires"] {
            guard let text = value as? String, let date = parseInstant(text) else { return .failure(.invalidField("expires")) }
            if now > date { return .failure(.expired) }
            expires = date
        }

        guard let text = object["url"] as? String, let url = checkedURL(text) else { return .failure(.invalidURL) }

        var unused: [String] = []
        for field in ["kiosk", "autoLaunch", "statusBar"] where object[field] != nil {
            guard let number = object[field] as? NSNumber, isBool(number) else { return .failure(.invalidField(field)) }
            unused.append(field)
        }

        var orientation: ScreenOrientation?
        if let value = object["orientation"] {
            guard let text = value as? String, let parsed = ScreenOrientation(rawValue: text) else {
                return .failure(.invalidField("orientation"))
            }
            orientation = parsed
        }

        var brightness: Int?
        if let value = object["brightness"] {
            guard let number = value as? NSNumber, !isBool(number), number.doubleValue.isFinite,
                  (0...100).contains(number.doubleValue)
            else { return .failure(.invalidField("brightness")) }
            brightness = Int(number.doubleValue.rounded())
        }

        var pin: String?
        if let value = object["pin"] {
            guard let text = value as? String, isValidPIN(text) else { return .failure(.invalidField("pin")) }
            pin = text
        }

        if let value = object["apiKey"] {
            guard let text = value as? String, (8...128).contains(text.count),
                  text.rangeOfCharacter(from: .whitespacesAndNewlines) == nil
            else { return .failure(.invalidField("apiKey")) }
            unused.append("apiKey")
        }

        // Version 2 only: a version 1 code ignores `settings` like any other unknown field.
        var settings = Settings()
        if version >= 2, let value = object["settings"] {
            switch Settings.parse(value) {
            case .success(let parsed): settings = parsed
            case .failure(let failure): return .failure(failure)
            }
            unused += settings.unknown
        }

        return .success(SetupQr(url: url, orientation: orientation, brightness: brightness, pin: pin,
                                expires: expires, unused: unused, settings: settings))
    }

    /// The numeric PIN the generator and Android accept: 4 to 6 digits.
    static func isValidPIN(_ pin: String) -> Bool {
        (4...6).contains(pin.count) && pin.allSatisfy { ("0"..."9").contains($0) }
    }

    fileprivate static func isBool(_ number: NSNumber) -> Bool {
        CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    /// The page address as the app reads it: http(s) only, no blank inside.
    private static func checkedURL(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return nil }
        return KioskSettings.normalizedURL(trimmed)
    }

    private static func parseInstant(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return plain.date(from: text) ?? fractional.date(from: text)
    }
}

/// The version 2 `settings`: every field is optional, and what is missing is left to the usual setup.
///
/// The names are those of the Android structured config (which the cloud also speaks). Five of them
/// are filed under another group in the iOS storage keys: `apply` goes through `KioskSettings`
/// properties, so what is stored is always the iOS key.
///
///     name in the code                  iOS key                          range
///     general.autoReload                general.autoReload
///     general.hideErrorUrl              general.hideErrorUrl
///     general.alwaysLoadFromNetwork     general.alwaysLoadFromNetwork
///     general.inactivityReturn.enabled  general.inactivityReturn.enabled
///     general.inactivityReturn.delay    general.inactivityReturn.delay   5 to 3600 s
///     display.pullToRefresh             general.pullToRefresh
///     display.disableOverscroll         general.disableOverscroll
///     display.zoom.level                general.zoom.level               50 to 200
///     display.zoom.mode                 general.zoom.mode                standard | fit
///     display.zoom.disableUserZoom      general.zoom.disableUserZoom
///     security.returnTapCount           security.returnTapCount          3 to 10
///     security.returnTapTimeout         security.returnTapTimeout        1000 to 5000 ms
///     security.pinMaxAttempts           security.pinMaxAttempts          3 to 10
///     security.acceptAllCertificates    ios.acceptAllCertificates        iOS only
///
/// A boolean must be a JSON boolean and a number must be a whole number inside its range: anything
/// else refuses the code and names the dotted path (`security.pinMaxAttempts`).
extension SetupQr {
    struct Settings: Equatable {
        var autoReload: Bool?
        var hideErrorUrl: Bool?
        var alwaysLoadFromNetwork: Bool?
        var inactivityEnabled: Bool?
        var inactivityDelay: Int?
        var pullToRefresh: Bool?
        var disableOverscroll: Bool?
        var zoomLevel: Int?
        var zoomMode: ZoomMode?
        var disableUserZoom: Bool?
        var returnTapCount: Int?
        var returnTapTimeout: Int?
        var pinMaxAttempts: Int?
        /// iOS only. Accepts any certificate the system refuses: the summary warns before it is applied.
        var acceptAllCertificates: Bool?
        /// Keys of the code this app does not know, as dotted paths (sorted): reported, not used.
        var unknown: [String] = []

        /// Copies of the ranges of `KioskSettings` (a main-actor type, not readable from here);
        /// a test keeps them equal.
        static let inactivityDelayRange = 5...3600
        static let zoomRange = 50...200
        static let tapCountRange = 3...10
        static let tapTimeoutRange = 1000...5000
        static let pinAttemptsRange = 3...10

        private static let groups: Set<String> = ["general", "display", "security"]

        /// Reads the `settings` value of a version 2 code. Nothing is applied here.
        static func parse(_ value: Any) -> Result<Settings, Failure> {
            do {
                return .success(try read(value))
            } catch {
                return .failure((error as? Failure) ?? .invalidField("settings"))
            }
        }

        private static func read(_ value: Any) throws -> Settings {
            guard let root = value as? [String: Any] else { throw Failure.invalidField("settings") }
            var s = Settings()
            var unknown: [String] = []

            for group in root.keys.sorted() {
                guard groups.contains(group) else { unknown.append(group); continue }
                guard let fields = root[group] as? [String: Any] else { throw Failure.invalidField(group) }
                var known: Set<String> = []

                switch group {
                case "general":
                    known = ["autoReload", "hideErrorUrl", "alwaysLoadFromNetwork", "inactivityReturn"]
                    s.autoReload = try get(fields, "autoReload", "general.autoReload", bool)
                    s.hideErrorUrl = try get(fields, "hideErrorUrl", "general.hideErrorUrl", bool)
                    s.alwaysLoadFromNetwork = try get(fields, "alwaysLoadFromNetwork", "general.alwaysLoadFromNetwork", bool)
                    if let raw = fields["inactivityReturn"] {
                        guard let sub = raw as? [String: Any] else { throw Failure.invalidField("general.inactivityReturn") }
                        s.inactivityEnabled = try get(sub, "enabled", "general.inactivityReturn.enabled", bool)
                        s.inactivityDelay = try get(sub, "delay", "general.inactivityReturn.delay") { integer($0, in: inactivityDelayRange) }
                        unknown += sub.keys.filter { !["enabled", "delay"].contains($0) }.map { "general.inactivityReturn.\($0)" }
                    }
                case "display":
                    known = ["pullToRefresh", "disableOverscroll", "zoom"]
                    s.pullToRefresh = try get(fields, "pullToRefresh", "display.pullToRefresh", bool)
                    s.disableOverscroll = try get(fields, "disableOverscroll", "display.disableOverscroll", bool)
                    if let raw = fields["zoom"] {
                        guard let sub = raw as? [String: Any] else { throw Failure.invalidField("display.zoom") }
                        s.zoomLevel = try get(sub, "level", "display.zoom.level") { integer($0, in: zoomRange) }
                        s.zoomMode = try get(sub, "mode", "display.zoom.mode") { ($0 as? String).flatMap(ZoomMode.init(rawValue:)) }
                        s.disableUserZoom = try get(sub, "disableUserZoom", "display.zoom.disableUserZoom", bool)
                        unknown += sub.keys.filter { !["level", "mode", "disableUserZoom"].contains($0) }.map { "display.zoom.\($0)" }
                    }
                default: // "security"
                    known = ["returnTapCount", "returnTapTimeout", "pinMaxAttempts", "acceptAllCertificates"]
                    s.returnTapCount = try get(fields, "returnTapCount", "security.returnTapCount") { integer($0, in: tapCountRange) }
                    s.returnTapTimeout = try get(fields, "returnTapTimeout", "security.returnTapTimeout") { integer($0, in: tapTimeoutRange) }
                    s.pinMaxAttempts = try get(fields, "pinMaxAttempts", "security.pinMaxAttempts") { integer($0, in: pinAttemptsRange) }
                    s.acceptAllCertificates = try get(fields, "acceptAllCertificates", "security.acceptAllCertificates", bool)
                }
                unknown += fields.keys.filter { !known.contains($0) }.map { "\(group).\($0)" }
            }

            s.unknown = unknown.sorted()
            return s
        }

        /// The value of `key` converted by `convert`: nil when absent, a refusal naming `path` when it does not fit.
        private static func get<T>(_ fields: [String: Any], _ key: String, _ path: String,
                                   _ convert: (Any) -> T?) throws -> T? {
            guard let raw = fields[key] else { return nil }
            guard let converted = convert(raw) else { throw Failure.invalidField(path) }
            return converted
        }

        private static func bool(_ raw: Any) -> Bool? {
            guard let number = raw as? NSNumber, SetupQr.isBool(number) else { return nil }
            return number.boolValue
        }

        /// A whole number inside `range`.
        private static func integer(_ raw: Any, in range: ClosedRange<Int>) -> Int? {
            guard let number = raw as? NSNumber, !SetupQr.isBool(number) else { return nil }
            let d = number.doubleValue
            guard d.isFinite, d == d.rounded(), d >= Double(range.lowerBound), d <= Double(range.upperBound) else { return nil }
            return Int(d)
        }

        /// Saves what the code sets, through the `KioskSettings` properties (so the stored keys are the
        /// iOS ones). Called when the person taps "Use this setup": nothing is saved before.
        @MainActor
        func apply(to settings: KioskSettings, certificates: CertificateTrust) {
            if let value = autoReload { settings.autoReload = value }
            if let value = hideErrorUrl { settings.hideErrorUrl = value }
            if let value = alwaysLoadFromNetwork { settings.alwaysLoadFromNetwork = value }
            if let value = inactivityEnabled { settings.inactivityEnabled = value }
            if let value = inactivityDelay { settings.inactivityDelay = value }
            if let value = pullToRefresh { settings.pullToRefresh = value }
            if let value = disableOverscroll { settings.disableOverscroll = value }
            if let value = zoomLevel { settings.zoomLevel = value }
            if let value = zoomMode { settings.zoomMode = value }
            if let value = disableUserZoom { settings.disableUserZoom = value }
            if let value = returnTapCount { settings.returnTapCount = value }
            if let value = returnTapTimeout { settings.returnTapTimeout = value }
            if let value = pinMaxAttempts { settings.pinMaxAttempts = value }
            if let value = acceptAllCertificates { certificates.acceptAll = value }
        }
    }
}

extension SetupQr.Failure {
    /// The reason shown to the operator, in the app language.
    var message: String {
        switch self {
        case .notQr: String(localized: "This is not a FreeKiosk setup QR code.")
        case .version: String(localized: "This QR code was made for a newer version of FreeKiosk. Update the app, then scan it again.")
        case .expired: String(localized: "This QR code has expired. Make a new one on freekiosk.app/setup-qr/.")
        case .invalidURL: String(localized: "The page address in this QR code is not valid.")
        case .invalidField(let field):
            String(format: String(localized: "This QR code holds a value FreeKiosk cannot use (%@)."), field)
        }
    }
}
