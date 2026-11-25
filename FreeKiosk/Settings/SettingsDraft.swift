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
        return true
    }
}
