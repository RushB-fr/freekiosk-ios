import Foundation
import UIKit

/// Return to the start page after inactivity, with the Android rules (`general.inactivityReturn`).
enum InactivityReturn {
    enum Action: Equatable {
        case none
        /// Load the start page again, clearing the web cache first when asked.
        case goHome(clearCache: Bool)
        /// Already on the start page: scroll back to the top.
        case scrollTop
    }

    struct Rules: Equatable {
        var enabled: Bool
        var delay: TimeInterval
        var clearCache: Bool
        var scrollTop: Bool
    }

    /// What to do now. The caller restarts the timer after any action.
    static func action(rules: Rules, idle: TimeInterval, current: URL?, start: URL) -> Action {
        guard rules.enabled, idle >= rules.delay else { return .none }
        if isSamePage(current, start) {
            return rules.scrollTop ? .scrollTop : .none
        }
        return .goHome(clearCache: rules.clearCache)
    }

    /// Same page, ignoring a trailing slash and the fragment (`#section`).
    static func isSamePage(_ a: URL?, _ b: URL) -> Bool {
        guard let a else { return false }
        func key(_ url: URL) -> String {
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            components?.fragment = nil
            var text = components?.string ?? url.absoluteString
            if text.hasSuffix("/") { text.removeLast() }
            return text.lowercased()
        }
        return key(a) == key(b)
    }
}

/// Reports every touch (tap, scroll, pinch) without ever recognizing, so the page gets all of them.
final class ActivityRecognizer: UIGestureRecognizer {
    var onActivity: (() -> Void)?

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        onActivity?()
        state = .failed
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
}
