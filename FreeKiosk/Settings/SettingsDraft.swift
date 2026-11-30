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
    var basicAuthUsername: String
    var basicAuthPassword: String
    var urlFilterEnabled: Bool
    var screensaverEnabled: Bool
    var screensaverInactivityEnabled: Bool
    var screensaverInactivityDelay: Int
    var screensaverBrightness: Double
    var screensaverType: ScreensaverType
    var screensaverURL: String
    var rotationEnabled: Bool
    var rotationList: [String]
    var rotationInterval: Int
    var rotationPauseOnTouch: Bool
    var rotationResumeDelay: Int
    var plannerEnabled: Bool
    var plannerEvents: [ScheduledEvent]
    var urlFilterMode: UrlFilter.Mode
    var urlFilterList: [String]
    var urlFilterShowFeedback: Bool
    var dashboardMode: Bool
    var dashboardTiles: [DashboardTile]
    var dashboardIconSize: DashboardIconSize
    var dashboardNavAutoHide: Bool
    var dashboardNavAutoHideSeconds: Int
    var dashboardSwipeBetweenTiles: Bool
    var dashboardStartTile: String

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
        basicAuthUsername = settings.basicAuthUsername
        basicAuthPassword = settings.basicAuthPassword
        urlFilterEnabled = settings.urlFilterEnabled
        screensaverEnabled = settings.screensaverEnabled
        screensaverInactivityEnabled = settings.screensaverInactivityEnabled
        screensaverInactivityDelay = settings.screensaverInactivityDelay
        screensaverBrightness = settings.screensaverBrightness
        screensaverType = settings.screensaverType
        screensaverURL = settings.screensaverURL
        rotationEnabled = settings.rotationEnabled
        rotationList = settings.rotationList
        rotationInterval = settings.rotationInterval
        rotationPauseOnTouch = settings.rotationPauseOnTouch
        rotationResumeDelay = settings.rotationResumeDelay
        plannerEnabled = settings.plannerEnabled
        plannerEvents = settings.plannerEvents
        urlFilterMode = settings.urlFilterMode
        urlFilterList = settings.urlFilterList
        urlFilterShowFeedback = settings.urlFilterShowFeedback
        dashboardMode = settings.dashboardMode
        dashboardTiles = Dashboard.ordered(settings.dashboardTiles)
        dashboardIconSize = settings.dashboardIconSize
        dashboardNavAutoHide = settings.dashboardNavAutoHide
        dashboardNavAutoHideSeconds = settings.dashboardNavAutoHideSeconds
        dashboardSwipeBetweenTiles = settings.dashboardSwipeBetweenTiles
        dashboardStartTile = settings.dashboardStartTile
    }

    var isURLValid: Bool { KioskSettings.normalizedURL(url) != nil }

    /// Saves every value. Returns false, without saving anything, when the URL is invalid.
    /// In dashboard mode the URL is not used (the tiles are the pages) and may stay empty.
    @MainActor
    @discardableResult
    func apply(to settings: KioskSettings) -> Bool {
        guard settings.setURL(url) || dashboardMode else { return false }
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
        // Password first: the page reloads when the username changes, and must find both.
        settings.setBasicAuthPassword(basicAuthPassword)
        settings.basicAuthUsername = basicAuthUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.urlFilterEnabled = urlFilterEnabled
        settings.screensaverEnabled = screensaverEnabled
        settings.screensaverInactivityEnabled = screensaverInactivityEnabled
        settings.screensaverInactivityDelay = screensaverInactivityDelay
        settings.screensaverBrightness = screensaverBrightness
        settings.screensaverType = screensaverType
        settings.screensaverURL = screensaverURL
        settings.rotationEnabled = rotationEnabled
        settings.rotationList = rotationList
        settings.rotationInterval = rotationInterval
        settings.rotationPauseOnTouch = rotationPauseOnTouch
        settings.rotationResumeDelay = rotationResumeDelay
        settings.plannerEnabled = plannerEnabled
        settings.plannerEvents = plannerEvents
        settings.urlFilterMode = urlFilterMode
        settings.urlFilterList = urlFilterList
        settings.urlFilterShowFeedback = urlFilterShowFeedback
        // Order renumbered from the list, as the Android editor does after a move.
        settings.dashboardTiles = dashboardTiles.enumerated().map { index, tile in
            var tile = tile
            tile.order = index
            return tile
        }
        settings.dashboardIconSize = dashboardIconSize
        settings.dashboardNavAutoHide = dashboardNavAutoHide
        settings.dashboardNavAutoHideSeconds = dashboardNavAutoHideSeconds
        settings.dashboardSwipeBetweenTiles = dashboardSwipeBetweenTiles
        settings.dashboardStartTile = dashboardTiles.contains { $0.id == dashboardStartTile } ? dashboardStartTile : ""
        settings.dashboardMode = dashboardMode
        return true
    }
}
