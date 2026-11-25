import Foundation

/// Values being edited in the settings screen. Nothing is applied until Save, as on Android.
struct SettingsDraft: Equatable {
    var url: String
    var autoReload: Bool
    var zoomLevel: Int
    var zoomMode: ZoomMode
    var disableUserZoom: Bool
    var disableOverscroll: Bool
    var customUserAgent: String
    var brightnessManagement: Bool
    var defaultBrightness: Double
    var returnTapCount: Int
    var returnTapTimeout: Int
    var pinMaxAttempts: Int
    var hideErrorUrl: Bool
    var alwaysLoadFromNetwork: Bool
    var pullToRefresh: Bool
    var sessionResetButtonEnabled: Bool
    var backButtonEnabled: Bool
    var backButtonX: Double
    var backButtonY: Double
    var inactivityEnabled: Bool
    var inactivityDelay: Int
    var inactivityResetOnNav: Bool
    var inactivityClearCache: Bool
    var inactivityScrollTop: Bool
    var screenOrientation: ScreenOrientation

    @MainActor
    init(_ settings: KioskSettings) {
        url = settings.startURL?.absoluteString ?? ""
        autoReload = settings.autoReload
        zoomLevel = settings.zoomLevel
        zoomMode = settings.zoomMode
        disableUserZoom = settings.disableUserZoom
        disableOverscroll = settings.disableOverscroll
        customUserAgent = settings.customUserAgent
        brightnessManagement = settings.brightnessManagement
        defaultBrightness = settings.defaultBrightness
        returnTapCount = settings.returnTapCount
        returnTapTimeout = settings.returnTapTimeout
        pinMaxAttempts = settings.pinMaxAttempts
        hideErrorUrl = settings.hideErrorUrl
        alwaysLoadFromNetwork = settings.alwaysLoadFromNetwork
        pullToRefresh = settings.pullToRefresh
        sessionResetButtonEnabled = settings.sessionResetButtonEnabled
        backButtonEnabled = settings.backButtonEnabled
        backButtonX = settings.backButtonX
        backButtonY = settings.backButtonY
        inactivityEnabled = settings.inactivityEnabled
        inactivityDelay = settings.inactivityDelay
        inactivityResetOnNav = settings.inactivityResetOnNav
        inactivityClearCache = settings.inactivityClearCache
        inactivityScrollTop = settings.inactivityScrollTop
        screenOrientation = settings.screenOrientation
    }

    var isURLValid: Bool { KioskSettings.normalizedURL(url) != nil }

    /// Saves every value. Returns false, without saving anything, when the URL is invalid.
    @MainActor
    @discardableResult
    func apply(to settings: KioskSettings) -> Bool {
        guard settings.setURL(url) else { return false }
        settings.autoReload = autoReload
        settings.zoomLevel = zoomLevel
        settings.zoomMode = zoomMode
        settings.disableUserZoom = disableUserZoom
        settings.disableOverscroll = disableOverscroll
        settings.customUserAgent = customUserAgent.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.brightnessManagement = brightnessManagement
        settings.defaultBrightness = defaultBrightness
        settings.returnTapCount = KioskSettings.tapCountRange.clamped(returnTapCount)
        settings.returnTapTimeout = KioskSettings.tapTimeoutRange.clamped(returnTapTimeout)
        settings.pinMaxAttempts = KioskSettings.pinAttemptsRange.clamped(pinMaxAttempts)
        settings.hideErrorUrl = hideErrorUrl
        settings.alwaysLoadFromNetwork = alwaysLoadFromNetwork
        settings.pullToRefresh = pullToRefresh
        settings.sessionResetButtonEnabled = sessionResetButtonEnabled
        settings.backButtonEnabled = backButtonEnabled
        settings.backButtonX = backButtonX
        settings.backButtonY = backButtonY
        settings.inactivityEnabled = inactivityEnabled
        settings.inactivityDelay = inactivityDelay
        settings.inactivityResetOnNav = inactivityResetOnNav
        settings.inactivityClearCache = inactivityClearCache
        settings.inactivityScrollTop = inactivityScrollTop
        settings.screenOrientation = screenOrientation
        return true
    }
}
