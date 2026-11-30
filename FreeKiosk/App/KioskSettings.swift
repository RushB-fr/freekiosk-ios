import Foundation

/// How the page zoom is applied, as on Android (`general.zoom.mode`).
enum ZoomMode: String, CaseIterable {
    /// CSS zoom on `<html>`: good for most sites.
    case standard
    /// CSS zoom on `<body>`: dashboards such as Home Assistant re-flow to fill the screen.
    case fit
}

/// Screensaver style (`general.screensaver.type`). Android's `video` is not supported on iOS yet.
enum ScreensaverType: String, CaseIterable {
    case dim, url
}

/// Screen orientation of the kiosk, as on Android (`general.screenOrientation`).
enum ScreenOrientation: String, CaseIterable {
    case auto, portrait, landscape
    case reversePortrait = "reverse_portrait"
    case reverseLandscape = "reverse_landscape"
}

/// Local kiosk settings.
///
/// Storage keys are the dotted paths of the cloud config (`general.url`, `general.zoom.level`...),
/// taken from the Android `exportConfig`, so config sync can map them without translation.
/// Defaults are the Android ones unless noted.
@MainActor
final class KioskSettings: ObservableObject {
    enum Key {
        static let url = "general.url"
        static let autoReload = "general.autoReload"
        static let zoomLevel = "general.zoom.level"
        static let zoomMode = "general.zoom.mode"
        static let disableUserZoom = "general.zoom.disableUserZoom"
        static let disableOverscroll = "general.disableOverscroll"
        static let customUserAgent = "general.customUserAgent"
        static let brightnessManagement = "display.brightnessManagement"
        static let defaultBrightness = "display.defaultBrightness"
        static let returnTapCount = "security.returnTapCount"
        static let returnTapTimeout = "security.returnTapTimeout"
        static let pinMaxAttempts = "security.pinMaxAttempts"
        static let hideErrorUrl = "general.hideErrorUrl"
        static let alwaysLoadFromNetwork = "general.alwaysLoadFromNetwork"
        static let pullToRefresh = "general.pullToRefresh"
        static let sessionResetButtonEnabled = "general.sessionResetButtonEnabled"
        static let backButtonEnabled = "general.webviewBackButton.enabled"
        static let backButtonX = "general.webviewBackButton.xPercent"
        static let backButtonY = "general.webviewBackButton.yPercent"
        static let inactivityEnabled = "general.inactivityReturn.enabled"
        static let inactivityDelay = "general.inactivityReturn.delay"
        static let inactivityResetOnNav = "general.inactivityReturn.resetOnNav"
        static let inactivityClearCache = "general.inactivityReturn.clearCache"
        static let inactivityScrollTop = "general.inactivityReturn.scrollTop"
        static let screenOrientation = "general.screenOrientation"
        static let basicAuthUsername = "general.httpBasicAuth.username"
        static let rotationEnabled = "general.urlRotation.enabled"
        static let rotationList = "general.urlRotation.list"
        static let rotationInterval = "general.urlRotation.interval"
        static let rotationPauseOnTouch = "general.urlRotation.pauseOnTouch"
        static let rotationResumeDelay = "general.urlRotation.resumeDelay"
        static let plannerEnabled = "general.urlPlanner.enabled"
        static let plannerEvents = "general.urlPlanner.events"
        static let screensaverEnabled = "general.screensaver.enabled"
        static let screensaverInactivityEnabled = "general.screensaver.inactivityEnabled"
        static let screensaverInactivityDelay = "general.screensaver.inactivityDelay"
        static let screensaverBrightness = "general.screensaver.brightness"
        static let screensaverType = "general.screensaver.type"
        static let screensaverURL = "general.screensaver.url"
        static let urlFilterEnabled = "security.urlFilter.enabled"
        static let urlFilterMode = "security.urlFilter.mode"
        static let urlFilterList = "security.urlFilter.list"
        static let urlFilterShowFeedback = "security.urlFilter.showFeedback"
        static let dashboardMode = "general.dashboardMode"
        static let dashboardTiles = "general.dashboardTiles"
        static let dashboardIconSize = "general.dashboardIconSize"
        static let dashboardNavAutoHide = "general.dashboardNavAutoHide.enabled"
        static let dashboardNavAutoHideSeconds = "general.dashboardNavAutoHide.seconds"
        static let dashboardSwipeBetweenTiles = "general.dashboardSwipeBetweenTiles"
        static let dashboardStartTile = "general.dashboardStartTile"
        /// Keychain item (secret store), never in the config nor in a backup.
        static let basicAuthPassword = "httpBasicAuth.password"
    }

    /// Inactivity delay bounds in seconds (Android: 5 to 3600).
    static let inactivityDelayRange = 5...3600

    /// Bounds offered in the settings for the secret gesture and the PIN attempts.
    static let tapCountRange = 3...10
    static let tapTimeoutRange = 1000...5000
    static let pinAttemptsRange = 3...10

    /// Zoom bounds offered in the settings (percent).
    static let zoomRange = 50...200

    private let defaults: UserDefaults

    @Published private(set) var startURL: URL?
    /// Reload the page 5 s after a load error.
    @Published var autoReload: Bool { didSet { defaults.set(autoReload, forKey: Key.autoReload) } }
    /// Page zoom in percent (100 = none).
    @Published var zoomLevel: Int {
        didSet {
            // @Published re-enters didSet on assignment: clamp once, persist on the second pass.
            let clamped = Self.zoomRange.clamped(zoomLevel)
            guard clamped == zoomLevel else { zoomLevel = clamped; return }
            defaults.set(zoomLevel, forKey: Key.zoomLevel)
        }
    }
    @Published var zoomMode: ZoomMode { didSet { defaults.set(zoomMode.rawValue, forKey: Key.zoomMode) } }
    /// Block pinch and double-tap zoom.
    @Published var disableUserZoom: Bool { didSet { defaults.set(disableUserZoom, forKey: Key.disableUserZoom) } }
    /// Remove the elastic bounce at the edges of the page.
    @Published var disableOverscroll: Bool { didSet { defaults.set(disableOverscroll, forKey: Key.disableOverscroll) } }
    /// Empty means the default (Safari-like) user agent.
    @Published var customUserAgent: String { didSet { defaults.set(customUserAgent, forKey: Key.customUserAgent) } }
    /// Set the screen brightness when the kiosk is shown.
    /// iOS default is `false` (Android: `true`): an iPad's brightness is left alone until asked.
    @Published var brightnessManagement: Bool {
        didSet { defaults.set(brightnessManagement, forKey: Key.brightnessManagement) }
    }
    /// Brightness applied when `brightnessManagement` is on, 0...1.
    @Published var defaultBrightness: Double {
        didSet {
            let clamped = min(max(defaultBrightness, 0), 1)
            guard clamped == defaultBrightness else { defaultBrightness = clamped; return }
            defaults.set(defaultBrightness, forKey: Key.defaultBrightness)
        }
    }

    /// Taps of the secret gesture that opens the settings.
    @Published var returnTapCount: Int { didSet { defaults.set(returnTapCount, forKey: Key.returnTapCount) } }
    /// Time allowed for the whole gesture, in milliseconds.
    @Published var returnTapTimeout: Int { didSet { defaults.set(returnTapTimeout, forKey: Key.returnTapTimeout) } }
    /// Wrong PINs before a 15 min lockout.
    @Published var pinMaxAttempts: Int { didSet { defaults.set(pinMaxAttempts, forKey: Key.pinMaxAttempts) } }

    /// Hide the page address on the error screen.
    @Published var hideErrorUrl: Bool { didSet { defaults.set(hideErrorUrl, forKey: Key.hideErrorUrl) } }
    /// Clear the web cache before each load, so an updated site never shows old files.
    @Published var alwaysLoadFromNetwork: Bool {
        didSet { defaults.set(alwaysLoadFromNetwork, forKey: Key.alwaysLoadFromNetwork) }
    }
    /// Drag down from the top of the page to reload it.
    @Published var pullToRefresh: Bool { didSet { defaults.set(pullToRefresh, forKey: Key.pullToRefresh) } }
    /// Bottom-left button that clears cookies and web storage, then returns to the start page.
    @Published var sessionResetButtonEnabled: Bool {
        didSet { defaults.set(sessionResetButtonEnabled, forKey: Key.sessionResetButtonEnabled) }
    }
    /// Floating button that goes back in the page history.
    @Published var backButtonEnabled: Bool { didSet { defaults.set(backButtonEnabled, forKey: Key.backButtonEnabled) } }
    /// Back button position in percent of the screen (Android defaults: 2 %, 10 %).
    @Published var backButtonX: Double {
        didSet {
            let clamped = min(max(backButtonX, 0), 100)
            guard clamped == backButtonX else { backButtonX = clamped; return }
            defaults.set(backButtonX, forKey: Key.backButtonX)
        }
    }
    @Published var backButtonY: Double {
        didSet {
            let clamped = min(max(backButtonY, 0), 100)
            guard clamped == backButtonY else { backButtonY = clamped; return }
            defaults.set(backButtonY, forKey: Key.backButtonY)
        }
    }
    /// Return to the start page after a period without touch.
    @Published var inactivityEnabled: Bool { didSet { defaults.set(inactivityEnabled, forKey: Key.inactivityEnabled) } }
    /// Seconds without touch before returning to the start page.
    @Published var inactivityDelay: Int {
        didSet {
            let clamped = Self.inactivityDelayRange.clamped(inactivityDelay)
            guard clamped == inactivityDelay else { inactivityDelay = clamped; return }
            defaults.set(inactivityDelay, forKey: Key.inactivityDelay)
        }
    }
    /// Restart the inactivity timer when a page loads.
    @Published var inactivityResetOnNav: Bool {
        didSet { defaults.set(inactivityResetOnNav, forKey: Key.inactivityResetOnNav) }
    }
    /// Clear the web cache when returning to the start page.
    @Published var inactivityClearCache: Bool {
        didSet { defaults.set(inactivityClearCache, forKey: Key.inactivityClearCache) }
    }
    /// Already on the start page: scroll back to the top instead.
    @Published var inactivityScrollTop: Bool {
        didSet { defaults.set(inactivityScrollTop, forKey: Key.inactivityScrollTop) }
    }
    @Published var screenOrientation: ScreenOrientation {
        didSet { defaults.set(screenOrientation.rawValue, forKey: Key.screenOrientation) }
    }

    // URL rotation (`general.urlRotation`), Android defaults: 30 s, pause off, resume after 60 s.
    @Published var rotationEnabled: Bool { didSet { defaults.set(rotationEnabled, forKey: Key.rotationEnabled) } }
    @Published var rotationList: [String] { didSet { defaults.set(rotationList, forKey: Key.rotationList) } }
    @Published var rotationInterval: Int {
        didSet {
            let clamped = max(5, rotationInterval)
            guard clamped == rotationInterval else { rotationInterval = clamped; return }
            defaults.set(rotationInterval, forKey: Key.rotationInterval)
        }
    }
    @Published var rotationPauseOnTouch: Bool { didSet { defaults.set(rotationPauseOnTouch, forKey: Key.rotationPauseOnTouch) } }
    @Published var rotationResumeDelay: Int {
        didSet {
            let clamped = max(5, rotationResumeDelay)
            guard clamped == rotationResumeDelay else { rotationResumeDelay = clamped; return }
            defaults.set(rotationResumeDelay, forKey: Key.rotationResumeDelay)
        }
    }
    // URL planner (`general.urlPlanner`).
    @Published var plannerEnabled: Bool { didSet { defaults.set(plannerEnabled, forKey: Key.plannerEnabled) } }
    @Published var plannerEvents: [ScheduledEvent] {
        didSet { defaults.set(try? JSONEncoder().encode(plannerEvents), forKey: Key.plannerEvents) }
    }

    // Dashboard mode (`general.dashboard*`): a grid of tiles instead of one page.
    @Published var dashboardMode: Bool { didSet { defaults.set(dashboardMode, forKey: Key.dashboardMode) } }
    @Published var dashboardTiles: [DashboardTile] {
        didSet { defaults.set(try? JSONEncoder().encode(dashboardTiles), forKey: Key.dashboardTiles) }
    }
    @Published var dashboardIconSize: DashboardIconSize {
        didSet { defaults.set(dashboardIconSize.rawValue, forKey: Key.dashboardIconSize) }
    }
    /// On a tile page, hide the navigation bar until a two-finger swipe down.
    @Published var dashboardNavAutoHide: Bool {
        didSet { defaults.set(dashboardNavAutoHide, forKey: Key.dashboardNavAutoHide) }
    }
    @Published var dashboardNavAutoHideSeconds: Int {
        didSet {
            let clamped = Dashboard.navAutoHideRange.clamped(dashboardNavAutoHideSeconds)
            guard clamped == dashboardNavAutoHideSeconds else { dashboardNavAutoHideSeconds = clamped; return }
            defaults.set(dashboardNavAutoHideSeconds, forKey: Key.dashboardNavAutoHideSeconds)
        }
    }
    /// On a tile page, a two-finger swipe left or right opens the next or previous tile.
    @Published var dashboardSwipeBetweenTiles: Bool {
        didSet { defaults.set(dashboardSwipeBetweenTiles, forKey: Key.dashboardSwipeBetweenTiles) }
    }
    /// Tile shown at start and when leaving the settings; empty for the grid.
    @Published var dashboardStartTile: String {
        didSet { defaults.set(dashboardStartTile, forKey: Key.dashboardStartTile) }
    }

    /// The kiosk can be shown: a page to display, or the dashboard.
    var hasContent: Bool { startURL != nil || dashboardMode }

    var rotation: UrlRotation {
        UrlRotation(enabled: rotationEnabled, list: rotationList.compactMap(Self.normalizedURL),
                    interval: TimeInterval(rotationInterval), pauseOnTouch: rotationPauseOnTouch,
                    resumeDelay: TimeInterval(rotationResumeDelay))
    }

    // Screensaver (`general.screensaver`), Android defaults: 10 min of inactivity, black (0).
    @Published var screensaverEnabled: Bool { didSet { defaults.set(screensaverEnabled, forKey: Key.screensaverEnabled) } }
    @Published var screensaverInactivityEnabled: Bool {
        didSet { defaults.set(screensaverInactivityEnabled, forKey: Key.screensaverInactivityEnabled) }
    }
    /// Milliseconds, as on Android.
    @Published var screensaverInactivityDelay: Int {
        didSet {
            let clamped = max(5000, screensaverInactivityDelay)
            guard clamped == screensaverInactivityDelay else { screensaverInactivityDelay = clamped; return }
            defaults.set(screensaverInactivityDelay, forKey: Key.screensaverInactivityDelay)
        }
    }
    /// Screen brightness while the screensaver shows, 0...1.
    @Published var screensaverBrightness: Double {
        didSet {
            let clamped = min(max(screensaverBrightness, 0), 1)
            guard clamped == screensaverBrightness else { screensaverBrightness = clamped; return }
            defaults.set(screensaverBrightness, forKey: Key.screensaverBrightness)
        }
    }
    @Published var screensaverType: ScreensaverType { didSet { defaults.set(screensaverType.rawValue, forKey: Key.screensaverType) } }
    @Published var screensaverURL: String { didSet { defaults.set(screensaverURL, forKey: Key.screensaverURL) } }

    @Published var urlFilterEnabled: Bool { didSet { defaults.set(urlFilterEnabled, forKey: Key.urlFilterEnabled) } }
    @Published var urlFilterMode: UrlFilter.Mode { didSet { defaults.set(urlFilterMode.rawValue, forKey: Key.urlFilterMode) } }
    /// Glob patterns (`*` = any characters).
    @Published var urlFilterList: [String] { didSet { defaults.set(urlFilterList, forKey: Key.urlFilterList) } }
    /// Briefly show "Blocked by the URL filter" when a page is blocked.
    @Published var urlFilterShowFeedback: Bool {
        didSet { defaults.set(urlFilterShowFeedback, forKey: Key.urlFilterShowFeedback) }
    }

    /// HTTP Basic Auth username (`general.httpBasicAuth.username`); empty disables it.
    @Published var basicAuthUsername: String { didSet { defaults.set(basicAuthUsername, forKey: Key.basicAuthUsername) } }
    /// Bumped when the password changes, so the page loads again with the new credentials.
    @Published private(set) var basicAuthRevision = 0
    private let secrets: SecretStore

    var basicAuthPassword: String {
        secrets.data(for: Key.basicAuthPassword).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    /// Stores the password in the Keychain. Returns false when the Keychain refuses it.
    @discardableResult
    func setBasicAuthPassword(_ password: String) -> Bool {
        guard password != basicAuthPassword else { return true }
        let ok = secrets.set(password.isEmpty ? nil : Data(password.utf8), for: Key.basicAuthPassword)
        if ok { basicAuthRevision += 1 }
        return ok
    }

    /// Credentials for an HTTP auth challenge from `host`: only for the hosts of the pages this
    /// kiosk is configured to show, so the password is never sent to a site a link leads to.
    func basicAuthCredential(forHost host: String) -> URLCredential? {
        guard !basicAuthUsername.isEmpty,
              configuredHosts.contains(host.lowercased()) else { return nil }
        // Not kept by WebKit: a changed password is used at once, never an old one from its cache.
        return URLCredential(user: basicAuthUsername, password: basicAuthPassword, persistence: .none)
    }

    /// Hosts of the configured pages.
    var configuredHosts: Set<String> {
        let urls = [startURL] + rotationList.map(Self.normalizedURL) + plannerEvents.map { Self.normalizedURL($0.url) }
            + dashboardTiles.map(\.pageURL)
        return Set(urls.compactMap { $0?.host?.lowercased() })
    }

    init(defaults: UserDefaults = .standard, secrets: SecretStore = KeychainStore()) {
        self.defaults = defaults
        self.secrets = secrets
        startURL = defaults.string(forKey: Key.url).flatMap(Self.normalizedURL)
        autoReload = defaults.boolValue(Key.autoReload) ?? false
        zoomLevel = Self.zoomRange.clamped(defaults.intValue(Key.zoomLevel) ?? 100)
        zoomMode = defaults.string(forKey: Key.zoomMode).flatMap(ZoomMode.init) ?? .standard
        disableUserZoom = defaults.boolValue(Key.disableUserZoom) ?? false
        disableOverscroll = defaults.boolValue(Key.disableOverscroll) ?? false
        customUserAgent = defaults.string(forKey: Key.customUserAgent) ?? ""
        brightnessManagement = defaults.boolValue(Key.brightnessManagement) ?? false
        defaultBrightness = min(max(defaults.doubleValue(Key.defaultBrightness) ?? 0.5, 0), 1)
        returnTapCount = Self.tapCountRange.clamped(defaults.intValue(Key.returnTapCount) ?? 5)
        returnTapTimeout = Self.tapTimeoutRange.clamped(defaults.intValue(Key.returnTapTimeout) ?? 1500)
        pinMaxAttempts = Self.pinAttemptsRange.clamped(defaults.intValue(Key.pinMaxAttempts) ?? 5)
        hideErrorUrl = defaults.boolValue(Key.hideErrorUrl) ?? false
        alwaysLoadFromNetwork = defaults.boolValue(Key.alwaysLoadFromNetwork) ?? false
        pullToRefresh = defaults.boolValue(Key.pullToRefresh) ?? false
        sessionResetButtonEnabled = defaults.boolValue(Key.sessionResetButtonEnabled) ?? false
        backButtonEnabled = defaults.boolValue(Key.backButtonEnabled) ?? false
        backButtonX = min(max(defaults.doubleValue(Key.backButtonX) ?? 2, 0), 100)
        backButtonY = min(max(defaults.doubleValue(Key.backButtonY) ?? 10, 0), 100)
        inactivityEnabled = defaults.boolValue(Key.inactivityEnabled) ?? false
        inactivityDelay = Self.inactivityDelayRange.clamped(defaults.intValue(Key.inactivityDelay) ?? 60)
        inactivityResetOnNav = defaults.boolValue(Key.inactivityResetOnNav) ?? true
        inactivityClearCache = defaults.boolValue(Key.inactivityClearCache) ?? false
        inactivityScrollTop = defaults.boolValue(Key.inactivityScrollTop) ?? true
        screenOrientation = defaults.string(forKey: Key.screenOrientation).flatMap(ScreenOrientation.init) ?? .auto
        basicAuthUsername = defaults.string(forKey: Key.basicAuthUsername) ?? ""
        rotationEnabled = defaults.boolValue(Key.rotationEnabled) ?? false
        rotationList = defaults.stringArray(forKey: Key.rotationList) ?? []
        rotationInterval = max(5, defaults.intValue(Key.rotationInterval) ?? 30)
        rotationPauseOnTouch = defaults.boolValue(Key.rotationPauseOnTouch) ?? false
        rotationResumeDelay = max(5, defaults.intValue(Key.rotationResumeDelay) ?? 60)
        plannerEnabled = defaults.boolValue(Key.plannerEnabled) ?? false
        // Stored as JSON data; JSON text (launch arguments, imports) is accepted too.
        let eventsData = defaults.data(forKey: Key.plannerEvents)
            ?? defaults.string(forKey: Key.plannerEvents).map { Data($0.utf8) }
        plannerEvents = eventsData.flatMap { try? JSONDecoder().decode([ScheduledEvent].self, from: $0) } ?? []
        screensaverEnabled = defaults.boolValue(Key.screensaverEnabled) ?? false
        screensaverInactivityEnabled = defaults.boolValue(Key.screensaverInactivityEnabled) ?? true
        screensaverInactivityDelay = max(5000, defaults.intValue(Key.screensaverInactivityDelay) ?? 600_000)
        screensaverBrightness = min(max(defaults.doubleValue(Key.screensaverBrightness) ?? 0, 0), 1)
        screensaverType = defaults.string(forKey: Key.screensaverType).flatMap(ScreensaverType.init) ?? .dim
        screensaverURL = defaults.string(forKey: Key.screensaverURL) ?? ""
        urlFilterEnabled = defaults.boolValue(Key.urlFilterEnabled) ?? false
        urlFilterMode = defaults.string(forKey: Key.urlFilterMode).flatMap(UrlFilter.Mode.init) ?? .blacklist
        urlFilterList = defaults.stringArray(forKey: Key.urlFilterList) ?? []
        urlFilterShowFeedback = defaults.boolValue(Key.urlFilterShowFeedback) ?? false
        dashboardMode = defaults.boolValue(Key.dashboardMode) ?? false
        let tilesData = defaults.data(forKey: Key.dashboardTiles)
            ?? defaults.string(forKey: Key.dashboardTiles).map { Data($0.utf8) }
        dashboardTiles = tilesData.flatMap { try? JSONDecoder().decode([DashboardTile].self, from: $0) } ?? []
        dashboardIconSize = defaults.string(forKey: Key.dashboardIconSize).flatMap(DashboardIconSize.init) ?? .medium
        dashboardNavAutoHide = defaults.boolValue(Key.dashboardNavAutoHide) ?? false
        dashboardNavAutoHideSeconds = Dashboard.navAutoHideRange.clamped(defaults.intValue(Key.dashboardNavAutoHideSeconds) ?? 4)
        dashboardSwipeBetweenTiles = defaults.boolValue(Key.dashboardSwipeBetweenTiles) ?? false
        dashboardStartTile = defaults.string(forKey: Key.dashboardStartTile) ?? ""
    }

    /// The filter for a page shown as the kiosk's main page.
    func urlFilter(mainURL: URL) -> UrlFilter {
        UrlFilter(enabled: urlFilterEnabled, mode: urlFilterMode, list: urlFilterList, mainURL: mainURL.absoluteString)
    }

    /// Saves the page to display. Returns false when `raw` is not a usable http(s) address.
    @discardableResult
    func setURL(_ raw: String) -> Bool {
        guard let url = Self.normalizedURL(raw) else { return false }
        defaults.set(url.absoluteString, forKey: Key.url)
        startURL = url
        return true
    }

    /// Settings that change how the web view is built. When this changes, the web view is recreated.
    var webViewIdentity: String {
        [startURL?.absoluteString ?? "", "\(zoomLevel)", zoomMode.rawValue, "\(disableUserZoom)",
         "\(disableOverscroll)", customUserAgent, "\(pullToRefresh)",
         "\(urlFilterEnabled)", urlFilterMode.rawValue, urlFilterList.joined(separator: " "),
         "\(urlFilterShowFeedback)"].joined(separator: "|")
    }

    /// The settings in the cloud config shape (`general` / `display` / `security`), as the Android
    /// `exportConfig` writes them. Only the keys the iOS app supports are included.
    func exportConfig() -> [String: Any] {
        [
            "general": [
                "displayMode": "webview",
                "url": startURL?.absoluteString ?? "",
                "autoReload": autoReload,
                "hideErrorUrl": hideErrorUrl,
                "alwaysLoadFromNetwork": alwaysLoadFromNetwork,
                "sessionResetButtonEnabled": sessionResetButtonEnabled,
                "webviewBackButton": [
                    "enabled": backButtonEnabled,
                    "xPercent": backButtonX,
                    "yPercent": backButtonY,
                ],
                "inactivityReturn": [
                    "enabled": inactivityEnabled,
                    "delay": inactivityDelay,
                    "resetOnNav": inactivityResetOnNav,
                    "clearCache": inactivityClearCache,
                    "scrollTop": inactivityScrollTop,
                ],
                // The password is sensitive: never in the config (Android sends it apart).
                "httpBasicAuth": ["username": basicAuthUsername],
                "urlRotation": [
                    "enabled": rotationEnabled,
                    "list": rotationList,
                    "interval": rotationInterval,
                    "pauseOnTouch": rotationPauseOnTouch,
                    "resumeDelay": rotationResumeDelay,
                ],
                "urlPlanner": [
                    "enabled": plannerEnabled,
                    "events": (try? JSONEncoder().encode(plannerEvents))
                        .flatMap { try? JSONSerialization.jsonObject(with: $0) } ?? [],
                ],
                "dashboardMode": dashboardMode,
                "dashboardTiles": (try? JSONEncoder().encode(dashboardTiles))
                    .flatMap { try? JSONSerialization.jsonObject(with: $0) } ?? [],
                "dashboardIconSize": dashboardIconSize.rawValue,
                "dashboardNavAutoHide": ["enabled": dashboardNavAutoHide, "seconds": dashboardNavAutoHideSeconds],
                "dashboardSwipeBetweenTiles": dashboardSwipeBetweenTiles,
                "dashboardStartTile": dashboardStartTile,
            ],
            "display": [
                "brightnessManagement": brightnessManagement,
                "defaultBrightness": defaultBrightness,
                // These six live under `display` on Android, so the cloud's editor finds them there.
                "screenOrientation": screenOrientation.rawValue,
                "zoom": [
                    "level": zoomLevel,
                    "mode": zoomMode.rawValue,
                    "disableUserZoom": disableUserZoom,
                ],
                "disableOverscroll": disableOverscroll,
                "pullToRefresh": pullToRefresh,
                "customUserAgent": customUserAgent,
                "screensaver": [
                    "enabled": screensaverEnabled,
                    "inactivityEnabled": screensaverInactivityEnabled,
                    "inactivityDelay": screensaverInactivityDelay,
                    "brightness": screensaverBrightness,
                    "type": screensaverType.rawValue,
                    "url": screensaverURL,
                ],
            ],
            "security": [
                "urlFilter": [
                    "enabled": urlFilterEnabled,
                    "mode": urlFilterMode.rawValue,
                    "list": urlFilterList,
                    "showFeedback": urlFilterShowFeedback,
                ],
                "returnMode": "tap_anywhere",
                "returnTapCount": returnTapCount,
                "returnTapTimeout": returnTapTimeout,
                "pinMode": "numeric",
                "pinMaxAttempts": pinMaxAttempts,
            ],
        ]
    }

    /// Accepts what an operator types: trims it and assumes https when the scheme is missing.
    nonisolated static func normalizedURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let components = URLComponents(string: candidate),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty
        else { return nil }
        return components.url
    }
}

extension UserDefaults {
    // Values may arrive as numbers or as text (launch arguments, imported configs): accept both.
    func intValue(_ key: String) -> Int? {
        switch object(forKey: key) {
        case let number as NSNumber: number.intValue
        case let text as String: Int(text.trimmingCharacters(in: .whitespaces))
        default: nil
        }
    }

    func doubleValue(_ key: String) -> Double? {
        switch object(forKey: key) {
        case let number as NSNumber: number.doubleValue
        case let text as String: Double(text.trimmingCharacters(in: .whitespaces))
        default: nil
        }
    }

    func boolValue(_ key: String) -> Bool? {
        switch object(forKey: key) {
        case let number as NSNumber: number.boolValue
        case let text as String: ["true", "yes", "1"].contains(text.lowercased()) ? true
            : ["false", "no", "0"].contains(text.lowercased()) ? false : nil
        default: nil
        }
    }
}

extension ClosedRange where Bound: Comparable {
    func clamped(_ value: Bound) -> Bound {
        Swift.min(Swift.max(value, lowerBound), upperBound)
    }
}
