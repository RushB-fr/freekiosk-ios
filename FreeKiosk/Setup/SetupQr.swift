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
/// The code is not signed: `expires` keeps an old printed code from configuring a device months
/// later, it is not a protection against someone who can edit a code. A code that carries a PIN is
/// a password on paper.
struct SetupQr: Equatable {
    /// The only format version this app reads.
    static let version = 1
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
    /// Fields present in the code that iOS does not use: some of `kiosk`, `autoLaunch`, `statusBar`, `apiKey`.
    var unused: [String]

    /// True when the code carries a secret (PIN or API key), to warn before applying it.
    var carriesSecrets: Bool { pin != nil || unused.contains("apiKey") }

    /// Reads and checks the text of a scanned code. Nothing is applied here.
    static func parse(_ raw: String, now: Date = Date()) -> Result<SetupQr, Failure> {
        guard !raw.isEmpty, raw.count <= maxLength,
              let data = raw.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              object["freekiosk"] != nil
        else { return .failure(.notQr) }
        guard let v = object["freekiosk"] as? NSNumber, !isBool(v), v.doubleValue == Double(version)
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

        return .success(SetupQr(url: url, orientation: orientation, brightness: brightness, pin: pin,
                                expires: expires, unused: unused))
    }

    /// The numeric PIN the generator and Android accept: 4 to 6 digits.
    static func isValidPIN(_ pin: String) -> Bool {
        (4...6).contains(pin.count) && pin.allSatisfy { ("0"..."9").contains($0) }
    }

    private static func isBool(_ number: NSNumber) -> Bool {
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
