import Foundation

/// Config sync with the cloud (`ANDROID_INTEGRATION.md`, Config Sync): the config travels in the
/// Android `exportConfig` shape. Keys the iOS app does not support (Android-only settings) are
/// kept from the last config the cloud sent and sent back unchanged, never dropped.
@MainActor
enum CloudConfig {
    /// What the heartbeat sends: the last cloud config with the app's own values on top.
    static func outgoing(_ settings: KioskSettings, base: [String: Any]?) -> [String: Any] {
        merge(base ?? [:], settings.exportConfig())
    }

    /// Applies a config sent by the cloud. Values of the wrong type are ignored one by one.
    static func apply(_ config: [String: Any], to settings: KioskSettings) {
        let general = config["general"] as? [String: Any] ?? [:]
        let display = config["display"] as? [String: Any] ?? [:]
        let security = config["security"] as? [String: Any] ?? [:]

        if let url = general["url"] as? String, !url.isEmpty { settings.setURL(url) }
        bool(general["autoReload"]) { settings.autoReload = $0 }
        bool(general["hideErrorUrl"]) { settings.hideErrorUrl = $0 }
        bool(general["alwaysLoadFromNetwork"]) { settings.alwaysLoadFromNetwork = $0 }
        bool(general["sessionResetButtonEnabled"]) { settings.sessionResetButtonEnabled = $0 }
        if let back = general["webviewBackButton"] as? [String: Any] {
            bool(back["enabled"]) { settings.backButtonEnabled = $0 }
            double(back["xPercent"]) { settings.backButtonX = min(max($0, 0), 100) }
            double(back["yPercent"]) { settings.backButtonY = min(max($0, 0), 100) }
        }
        if let inactivity = general["inactivityReturn"] as? [String: Any] {
            bool(inactivity["enabled"]) { settings.inactivityEnabled = $0 }
            int(inactivity["delay"]) { settings.inactivityDelay = KioskSettings.inactivityDelayRange.clamped($0) }
            bool(inactivity["resetOnNav"]) { settings.inactivityResetOnNav = $0 }
            bool(inactivity["clearCache"]) { settings.inactivityClearCache = $0 }
            bool(inactivity["scrollTop"]) { settings.inactivityScrollTop = $0 }
        }
        if let auth = general["httpBasicAuth"] as? [String: Any], let user = auth["username"] as? String {
            settings.basicAuthUsername = user
        }
        if let rotation = general["urlRotation"] as? [String: Any] {
            bool(rotation["enabled"]) { settings.rotationEnabled = $0 }
            if let list = rotation["list"] as? [String] { settings.rotationList = list }
            int(rotation["interval"]) { settings.rotationInterval = max(5, $0) }
            bool(rotation["pauseOnTouch"]) { settings.rotationPauseOnTouch = $0 }
            int(rotation["resumeDelay"]) { settings.rotationResumeDelay = max(5, $0) }
        }
        if let planner = general["urlPlanner"] as? [String: Any] {
            bool(planner["enabled"]) { settings.plannerEnabled = $0 }
            if let events = planner["events"], let events = decode([ScheduledEvent].self, events) {
                settings.plannerEvents = events
            }
        }
        bool(general["dashboardMode"]) { settings.dashboardMode = $0 }
        if let tiles = general["dashboardTiles"], let tiles = decode([DashboardTile].self, tiles) {
            settings.dashboardTiles = tiles
        }
        if let size = (general["dashboardIconSize"] as? String).flatMap(DashboardIconSize.init) {
            settings.dashboardIconSize = size
        }
        if let nav = general["dashboardNavAutoHide"] as? [String: Any] {
            bool(nav["enabled"]) { settings.dashboardNavAutoHide = $0 }
            int(nav["seconds"]) { settings.dashboardNavAutoHideSeconds = $0 }
        }
        bool(general["dashboardSwipeBetweenTiles"]) { settings.dashboardSwipeBetweenTiles = $0 }
        if let start = general["dashboardStartTile"] as? String { settings.dashboardStartTile = start }

        bool(display["brightnessManagement"]) { settings.brightnessManagement = $0 }
        double(display["defaultBrightness"]) { settings.defaultBrightness = $0 }
        if let orientation = (display["screenOrientation"] as? String).flatMap(ScreenOrientation.init) {
            settings.screenOrientation = orientation
        }
        if let zoom = display["zoom"] as? [String: Any] {
            int(zoom["level"]) { settings.zoomLevel = $0 }
            if let mode = (zoom["mode"] as? String).flatMap(ZoomMode.init) { settings.zoomMode = mode }
            bool(zoom["disableUserZoom"]) { settings.disableUserZoom = $0 }
        }
        bool(display["disableOverscroll"]) { settings.disableOverscroll = $0 }
        bool(display["pullToRefresh"]) { settings.pullToRefresh = $0 }
        if let agent = display["customUserAgent"] as? String { settings.customUserAgent = agent }
        if let saver = display["screensaver"] as? [String: Any] {
            bool(saver["enabled"]) { settings.screensaverEnabled = $0 }
            bool(saver["inactivityEnabled"]) { settings.screensaverInactivityEnabled = $0 }
            int(saver["inactivityDelay"]) { settings.screensaverInactivityDelay = max(5000, $0) }
            double(saver["brightness"]) { settings.screensaverBrightness = min(max($0, 0), 1) }
            // "video" is Android only: the iOS type is left as it is.
            if let type = (saver["type"] as? String).flatMap(ScreensaverType.init) { settings.screensaverType = type }
            if let url = saver["url"] as? String { settings.screensaverURL = url }
        }

        if let filter = security["urlFilter"] as? [String: Any] {
            bool(filter["enabled"]) { settings.urlFilterEnabled = $0 }
            if let mode = (filter["mode"] as? String).flatMap(UrlFilter.Mode.init) { settings.urlFilterMode = mode }
            if let list = filter["list"] as? [String] { settings.urlFilterList = list }
            bool(filter["showFeedback"]) { settings.urlFilterShowFeedback = $0 }
        }
        int(security["returnTapCount"]) { settings.returnTapCount = KioskSettings.tapCountRange.clamped($0) }
        int(security["returnTapTimeout"]) { settings.returnTapTimeout = KioskSettings.tapTimeoutRange.clamped($0) }
        int(security["pinMaxAttempts"]) { settings.pinMaxAttempts = KioskSettings.pinAttemptsRange.clamped($0) }
    }

    /// `overlay` on top of `base`, section by section: nested dictionaries merge, anything else
    /// in `overlay` wins.
    static func merge(_ base: [String: Any], _ overlay: [String: Any]) -> [String: Any] {
        var result = base
        for (key, value) in overlay {
            if let inner = value as? [String: Any], let existing = result[key] as? [String: Any] {
                result[key] = merge(existing, inner)
            } else {
                result[key] = value
            }
        }
        return result
    }

    // JSON numbers and booleans both arrive as NSNumber: tell them apart by their Core
    // Foundation type, since Swift would happily read 1 as true and true as 1.
    private static func isBoolean(_ number: NSNumber) -> Bool {
        CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    private static func bool(_ value: Any?, _ set: (Bool) -> Void) {
        if let number = value as? NSNumber, isBoolean(number) { set(number.boolValue) }
    }

    private static func int(_ value: Any?, _ set: (Int) -> Void) {
        if let number = value as? NSNumber, !isBoolean(number) { set(number.intValue) }
    }

    private static func double(_ value: Any?, _ set: (Double) -> Void) {
        if let number = value as? NSNumber, !isBoolean(number) { set(number.doubleValue) }
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ value: Any) -> T? {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
