import CoreGraphics
import Foundation

/// The secret gesture that opens the admin access, as on Android (`KioskScreen.tsx`):
/// `count` taps, each within `radius` of the first one, all within `timeout` of the first one.
struct TapSequence {
    /// Taps must stay within 80 pt of the first tap, as on Android.
    static let radius: CGFloat = 80

    var count: Int
    var timeout: TimeInterval

    private var first: (point: CGPoint, time: TimeInterval)?
    /// Taps counted so far in the current sequence.
    private(set) var taps = 0

    init(count: Int, timeout: TimeInterval) {
        self.count = count
        self.timeout = timeout
    }

    /// Records a tap; returns true when it completes the sequence (which then starts over).
    mutating func register(_ point: CGPoint, at time: TimeInterval) -> Bool {
        if let first, time - first.time <= timeout, hypot(point.x - first.point.x, point.y - first.point.y) <= Self.radius {
            taps += 1
        } else {
            first = (point, time)
            taps = 1
        }
        guard taps >= count else { return false }
        first = nil
        taps = 0
        return true
    }
}
