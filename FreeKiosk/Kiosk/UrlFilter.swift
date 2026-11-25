import Foundation

/// URL filter (`security.urlFilter`), ported from the Android `isUrlBlocked`
/// (`freekiosk/src/components/WebViewComponent.tsx`) so a pattern behaves the same on both apps.
///
/// Patterns are globs: `*` matches any characters. A pattern with `http(s)://` must match the
/// whole address; without, any protocol is accepted. A trailing slash is optional.
/// The kiosk's own page (same origin and path) is always allowed.
struct UrlFilter {
    enum Mode: String, CaseIterable {
        case blacklist, whitelist
    }

    /// Nil when the filter is off.
    let mode: Mode?
    private let patterns: [NSRegularExpression]
    private let mainOriginPath: String

    init(enabled: Bool, mode: Mode, list: [String], mainURL: String) {
        self.mode = enabled ? mode : nil
        patterns = list.compactMap(Self.compile)
        mainOriginPath = Self.originPath(mainURL)
    }

    /// Android: escape regex characters except `*`, turn `*` into `.*`, anchor.
    static func compile(_ pattern: String) -> NSRegularExpression? {
        let trimmed = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let special = Set(".+?^${}()|[]\\")
        var escaped = ""
        for character in trimmed {
            if character == "*" { escaped += ".*" }
            else if special.contains(character) { escaped += "\\" + String(character) }
            else { escaped.append(character) }
        }
        let hasProtocol = trimmed.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) != nil
        let source = hasProtocol ? "^\(escaped)/?$" : "^https?://\(escaped)/?$"
        return try? NSRegularExpression(pattern: source, options: [.caseInsensitive])
    }

    /// Origin and path, lowercased, without query, fragment or trailing slash (except the root).
    static func originPath(_ url: String) -> String {
        let regex = try! NSRegularExpression(pattern: "^(https?://[^/?#]+)([^?#]*)", options: [.caseInsensitive])
        let range = NSRange(url.startIndex..., in: url)
        guard let match = regex.firstMatch(in: url, range: range),
              let origin = Range(match.range(at: 1), in: url) else { return url.lowercased() }
        var path = Range(match.range(at: 2), in: url).map { String(url[$0]) } ?? ""
        if path.isEmpty { path = "/" }
        if !path.hasPrefix("/") { path = "/" + path }
        if path.count > 1 && path.hasSuffix("/") { path.removeLast() }
        return (String(url[origin]) + path).lowercased()
    }

    func isBlocked(_ target: String) -> Bool {
        guard let mode else { return false }
        if mode == .blacklist && patterns.isEmpty { return false }
        if Self.originPath(target) == mainOriginPath { return false }
        let range = NSRange(target.startIndex..., in: target)
        let matches = patterns.contains { $0.firstMatch(in: target, range: range) != nil }
        switch mode {
        case .blacklist: return matches
        case .whitelist: return !matches
        }
    }
}
