import UIKit

/// Locks the interface orientation (`general.screenOrientation`), as on Android.
/// iPhone only in practice: iPadOS ignores the request (observed on iPadOS 27, no error returned),
/// so the settings point iPad users to Rotation Lock in Control Center.
@MainActor
enum OrientationLock {
    /// Read by the app delegate for every window.
    private(set) static var mask: UIInterfaceOrientationMask = .all

    /// The mask for a setting. iPhone does not support upside-down portrait: it falls back to
    /// portrait (asking for an orientation the app does not declare would crash).
    static func mask(for orientation: ScreenOrientation, idiom: UIUserInterfaceIdiom) -> UIInterfaceOrientationMask {
        let isPad = idiom == .pad
        switch orientation {
        case .auto: return isPad ? .all : .allButUpsideDown
        case .portrait: return .portrait
        case .landscape: return .landscapeRight
        case .reversePortrait: return isPad ? .portraitUpsideDown : .portrait
        case .reverseLandscape: return .landscapeLeft
        }
    }

    static func apply(_ orientation: ScreenOrientation) {
        mask = mask(for: orientation, idiom: UIDevice.current.userInterfaceIdiom)
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
        }
    }
}

extension AppDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        MainActor.assumeIsolated { OrientationLock.mask }
    }
}
