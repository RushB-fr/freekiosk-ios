import Combine
import SwiftUI
import WebKit

/// The kiosk: the web page full screen, with the loading and error screens of the Android app
/// (`WebViewComponent.tsx`) on top when needed. The secret tap gesture calls `openAdmin`.
struct KioskScreen: View {
    @EnvironmentObject private var settings: KioskSettings
    @EnvironmentObject private var certificates: CertificateTrust
    @EnvironmentObject private var cloud: CloudLink
    @StateObject private var page = KioskPage()
    @State private var taps = TapSequence(count: 5, timeout: 1.5)
    @State private var confirmsSessionReset = false
    /// A certificate the page was refused, offered to be trusted, like the Android dialog.
    @State private var certificatePrompt: CertificateTrust.Certificate?
    /// Certificates already offered: "Cancel" is not asked again until the app restarts.
    @State private var promptedCertificates: Set<String> = []
    @State private var screensaverOn = false
    /// Brightness before the screensaver, restored when it wakes.
    @State private var brightnessBeforeScreensaver: CGFloat?
    /// Planner and rotation: which page to show now.
    @StateObject private var content: KioskContent
    /// Dashboard mode: the open tile, nil on the tile grid.
    @State private var openTileID: String?
    /// Dashboard mode with an auto-hidden navigation bar: shown after a two-finger swipe down.
    @State private var navRevealed = false
    @State private var navHideTask: Task<Void, Never>?
    /// Message of a `toast` command from the cloud, shown for its duration.
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    /// The main page (`general.url`).
    let url: URL
    /// True while the PIN or settings screens cover the kiosk: the inactivity timer waits.
    var paused = false
    let openAdmin: () -> Void

    init(url: URL, paused: Bool = false, openAdmin: @escaping () -> Void) {
        self.url = url
        self.paused = paused
        self.openAdmin = openAdmin
        _content = StateObject(wrappedValue: KioskContent(start: url))
    }

    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            if settings.dashboardMode && !navAutoHideActive {
                navBar
            }
            ZStack {
                if showsGrid {
                    DashboardGrid(tiles: dashboardTiles, iconSize: settings.dashboardIconSize, open: openTile)
                        // Taps on the grid count for the secret gesture, as on the page.
                        .simultaneousGesture(SpatialTapGesture().onEnded {
                            page.noteActivity()
                            registerTap(at: $0.location)
                        })
                } else {
                    KioskWebView(
                        url: content.url,
                        zoomLevel: settings.zoomLevel,
                        zoomMode: settings.zoomMode,
                        disableUserZoom: settings.disableUserZoom,
                        disableOverscroll: settings.disableOverscroll,
                        customUserAgent: settings.customUserAgent,
                        pullToRefresh: settings.pullToRefresh,
                        page: page,
                        certificates: certificates,
                        urlFilter: settings.urlFilter(mainURL: content.url),
                        urlFilterShowFeedback: settings.urlFilterShowFeedback,
                        basicAuthCredential: { settings.basicAuthCredential(forHost: $0) },
                        onTap: { registerTap(at: $0) },
                        onTwoFingerSwipe: tileSwipesEnabled ? { handleTwoFingerSwipe($0) } : nil
                    )
                    // A planner event starts on a fresh web view (the previous page's audio and scripts stop).
                    // Each dashboard tile starts on a fresh web view too, with its own history.
                    .id(settings.webViewIdentity + "|" + (content.plannerEvent?.id ?? "") + "|" + (openTileID ?? ""))
                    .ignoresSafeArea()
                }

                if !showsGrid && settings.backButtonEnabled && page.canGoBack && page.errorReason == nil {
                    FloatingBackButton(xPercent: settings.backButtonX, yPercent: settings.backButtonY,
                                       action: page.goBack)
                }
                if !showsGrid && settings.sessionResetButtonEnabled && page.errorReason == nil {
                    SessionResetButton { confirmsSessionReset = true }
                }

                if let host = page.blockedHost {
                    VStack {
                        Spacer()
                        Text("Blocked by the URL filter: \(host)")
                            .font(.system(size: FontSizes.md, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, Spacing.xl)
                            .padding(.vertical, Spacing.sm + 2)
                            .background(Capsule().fill(Color.black.opacity(0.8)))
                            .padding(.bottom, 40)
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
                if let toast {
                    VStack {
                        Spacer()
                        Text(verbatim: toast)
                            .font(.system(size: FontSizes.md, weight: .semibold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, Spacing.xl)
                            .padding(.vertical, Spacing.sm + 2)
                            .background(Capsule().fill(Color.black.opacity(0.8)))
                            .padding(.bottom, 60)
                            .accessibilityIdentifier("cloudToast")
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
                if screensaverOn {
                    ScreensaverOverlay(type: settings.screensaverType,
                                       url: KioskSettings.normalizedURL(settings.screensaverURL),
                                       brightness: settings.screensaverBrightness,
                                       wake: wakeScreensaver)
                }
                if !showsGrid && page.isLoading {
                    LoadingOverlay(gear: registerGearTap)
                }
                if !showsGrid, let reason = page.errorReason {
                    ErrorOverlay(url: settings.hideErrorUrl ? nil : page.reloadURL ?? content.url, reason: reason,
                                 autoReload: settings.autoReload, reload: page.reload, gear: registerGearTap)
                }
            }
        }
        .overlay(alignment: .top) {
            if navAutoHideActive && navRevealed {
                navBar.transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: navRevealed)
        // Like a browser and the Android app: proceed or not, remembered until removed in the settings.
        .alert("SSL Certificate Warning", isPresented: Binding(get: { certificatePrompt != nil },
                                                               set: { if !$0 { certificatePrompt = nil } }),
               presenting: certificatePrompt) { certificate in
            Button("Cancel", role: .cancel) {}
            Button("Proceed & Remember") { certificates.trust(certificate) }
        } message: { certificate in
            Text("\(certificate.host) uses a certificate that is not trusted (self-signed or expired). Only proceed if this is your own device or server.")
        }
        .alert("End the current session?", isPresented: $confirmsSessionReset) {
            Button("Cancel", role: .cancel) {}
            Button("Reset session", role: .destructive) { page.resetSession(home: content.url) }
        } message: {
            Text("This clears cookies, cache and stored data of the web page, then returns to the start page.")
        }
        .onAppear {
            page.autoReload = settings.autoReload
            page.alwaysLoadFromNetwork = settings.alwaysLoadFromNetwork
            page.inactivityResetOnNav = settings.inactivityResetOnNav
            updateTapRules()
        }
        .onChange(of: settings.autoReload) { page.autoReload = $0 }
        .onChange(of: page.currentURL) { cloud.currentURL = $0 }
        .onAppear {
            cloud.execute = { command in await run(command) }
            cloud.capture = { [page] in await page.snapshotPNG() }
        }
        .onChange(of: settings.alwaysLoadFromNetwork) { page.alwaysLoadFromNetwork = $0 }
        .onChange(of: settings.inactivityResetOnNav) { page.inactivityResetOnNav = $0 }
        // Leaving the settings counts as activity: the timer starts again from there.
        .onChange(of: paused) { _ in page.noteActivity() }
        .onReceive(tick) { now in
            updateContent(now)
            checkInactivity(now)
            checkScreensaver(now)
        }
        // Opening the settings (through the gesture) wakes the screen.
        .onChange(of: paused) { if $0 { wakeScreensaver() } }
        .onAppear { updateContent(Date(), force: true) }
        .onChange(of: scheduleSignature) { _ in updateContent(Date(), force: true) }
        // New website credentials: one reload of the same web view (credentials are read at each
        // challenge). Recreating the web view per changed field interrupted the authenticated retry.
        .onChange(of: "\(settings.basicAuthUsername)|\(settings.basicAuthRevision)") { _ in page.reload() }
        // A certificate just trusted: load the page again, also when only a stream or a
        // subresource had failed (the page itself loaded).
        .onChange(of: certificates.trusted.count) { _ in page.reload() }
        .onChange(of: certificates.acceptAll) { if $0 { page.reload() } }
        .onChange(of: certificates.lastRefused) { offerToTrust($0, covered: paused) }
        // Refused while the PIN, welcome or settings screen covered the page: offer it once that
        // screen has finished closing (an alert presented during the dismissal is dropped by iOS).
        .onChange(of: paused) { covered in
            guard !covered else { return }
            // `paused` is passed, not read: the delayed closure holds this view's previous value.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                offerToTrust(certificates.lastRefused, covered: false)
            }
        }
        // The start tile, at start and when leaving the settings (Android `dashboardStartTile`).
        .onAppear { openStartTile() }
        .onChange(of: paused) { if !$0 { openStartTile() } }
        .onChange(of: settings.dashboardMode) { _ in openStartTile() }
        .onChange(of: settings.returnTapCount) { _ in updateTapRules() }
        .onChange(of: settings.returnTapTimeout) { _ in updateTapRules() }
    }

    // MARK: - Cloud commands

    /// A command from the dashboard. What iOS cannot do (reboot, screen off, volume, apps)
    /// answers with an error, never a fake success.
    private func run(_ command: CloudCommand) async -> CommandOutcome {
        switch command.type {
        case "reload":
            page.reload()
            return .success("Page reloaded")
        case "clear_cache":
            await page.clearCacheAndReload()
            return .success("Cache and cookies cleared")
        case "execute_js":
            guard let code = command.params["code"], !code.isEmpty else { return .failure("No code") }
            return await page.evaluate(code)
        case "toast":
            guard let message = command.params["message"], !message.isEmpty else { return .failure("No message") }
            showToast(message, milliseconds: Int(command.params["duration"] ?? "") ?? 3000)
            return .success("Toast shown")
        case "screensaver_on":
            startScreensaver()
            return .success("Screensaver on")
        case "screensaver_off", "wake":
            wakeScreensaver()
            return .success("Screensaver off")
        case "speak":
            guard let text = command.params["text"], !text.isEmpty else { return .failure("No text") }
            KioskAudio.speak(text)
            return .success("Speaking")
        case "play_sound":
            guard let url = command.params["url"].flatMap(KioskSettings.normalizedURL) else { return .failure("Invalid URL") }
            KioskAudio.play(url)
            return .success("Playing")
        case "audio_stop":
            KioskAudio.stop()
            return .success("Audio stopped")
        default:
            return .unsupported(command.type)
        }
    }

    private func showToast(_ message: String, milliseconds: Int) {
        toastTask?.cancel()
        withAnimation { toast = message }
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(min(max(milliseconds, 1000), 30_000)))
            guard !Task.isCancelled else { return }
            withAnimation { toast = nil }
        }
    }

    // MARK: - Dashboard mode

    private var dashboardTiles: [DashboardTile] { Dashboard.ordered(settings.dashboardTiles) }

    private var openedTile: DashboardTile? {
        guard settings.dashboardMode, let openTileID else { return nil }
        return dashboardTiles.first { $0.id == openTileID && $0.pageURL != nil }
    }

    /// The tile grid replaces the web view, unless a planner event is on.
    private var showsGrid: Bool {
        settings.dashboardMode && openedTile == nil && content.plannerEvent == nil
    }

    /// The page the kiosk returns to: the open tile in dashboard mode, else the main page.
    private var homeURL: URL {
        settings.dashboardMode ? openedTile?.pageURL ?? url : url
    }

    private var navAutoHideActive: Bool {
        settings.dashboardMode && settings.dashboardNavAutoHide && !showsGrid
    }

    private var tileSwipesEnabled: Bool {
        settings.dashboardMode && openedTile != nil && (settings.dashboardNavAutoHide || settings.dashboardSwipeBetweenTiles)
    }

    private var navBar: some View {
        DashboardNavBar(onTilePage: !showsGrid, canGoBack: page.canGoBack, canGoForward: page.canGoForward,
                        title: page.title,
                        back: { touchNavBar(); page.goBack() },
                        forward: { touchNavBar(); page.goForward() },
                        reload: { touchNavBar(); page.reload() },
                        home: showGrid)
    }

    private func openTile(_ tile: DashboardTile) {
        guard tile.pageURL != nil else { return }
        openTileID = tile.id
        page.noteActivity()
        updateContent(Date(), force: true)
    }

    private func showGrid() {
        openTileID = nil
        navRevealed = false
        page.noteActivity()
        updateContent(Date(), force: true)
    }

    private func openStartTile() {
        guard settings.dashboardMode else { openTileID = nil; return }
        let start = dashboardTiles.first { $0.id == settings.dashboardStartTile && $0.pageURL != nil }
        openTileID = start?.id
        navRevealed = false
        updateContent(Date(), force: true)
    }

    /// Two fingers on a tile page: down shows the auto-hidden bar, up hides it, left and right
    /// open the next and previous tile.
    private func handleTwoFingerSwipe(_ direction: UISwipeGestureRecognizer.Direction) {
        page.noteActivity()
        switch direction {
        case .down where navAutoHideActive:
            navRevealed = true
            touchNavBar()
        case .up where navAutoHideActive:
            navRevealed = false
        case .left, .right:
            guard settings.dashboardSwipeBetweenTiles, let current = openedTile else { return }
            let tiles = dashboardTiles.filter { $0.pageURL != nil }
            guard let index = tiles.firstIndex(of: current) else { return }
            openTile(tiles[Dashboard.nextTileIndex(index, count: tiles.count, swipeLeft: direction == .left)])
        default:
            return
        }
    }

    /// The auto-hidden bar stays up for the configured time after it is shown or last touched.
    private func touchNavBar() {
        guard navAutoHideActive else { return }
        navHideTask?.cancel()
        let seconds = settings.dashboardNavAutoHideSeconds
        navHideTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            navRevealed = false
        }
    }

    private func offerToTrust(_ certificate: CertificateTrust.Certificate?, covered: Bool) {
        guard let certificate, !certificate.fingerprint.isEmpty, !covered, !certificates.acceptAll,
              certificatePrompt == nil, !promptedCertificates.contains(certificate.fingerprint) else { return }
        promptedCertificates.insert(certificate.fingerprint)
        certificatePrompt = certificate
    }

    /// Changes when a setting of the planner, the rotation or the main page changes.
    private var scheduleSignature: String {
        let events = (try? JSONEncoder().encode(settings.plannerEvents)).map { $0.base64EncodedString() } ?? ""
        return [url.absoluteString, "\(settings.rotationEnabled)", settings.rotationList.joined(separator: " "),
                "\(settings.rotationInterval)", "\(settings.plannerEnabled)", events,
                "\(settings.dashboardMode)", openTileID ?? "",
                settings.dashboardTiles.map { $0.id + $0.url }.joined(separator: " ")].joined(separator: "|")
    }

    private func updateContent(_ now: Date, force: Bool = false) {
        // Android: no URL rotation in dashboard mode.
        let rotation = settings.dashboardMode
            ? UrlRotation(enabled: false, list: [], interval: 0, pauseOnTouch: false, resumeDelay: 0) : settings.rotation
        content.update(now: now, start: homeURL, rotation: rotation, plannerEnabled: settings.plannerEnabled,
                       events: settings.plannerEvents, lastTouch: page.lastActivity, force: force)
    }

    private func checkScreensaver(_ now: Date) {
        guard !screensaverOn, !paused else { return }
        guard Screensaver.shouldStart(enabled: settings.screensaverEnabled,
                                      inactivityEnabled: settings.screensaverInactivityEnabled,
                                      delayMilliseconds: settings.screensaverInactivityDelay,
                                      idle: now.timeIntervalSince(page.lastActivity)) else { return }
        startScreensaver()
    }

    /// Also the `screensaver_on` command, which does not need the screensaver to be enabled.
    private func startScreensaver() {
        guard !screensaverOn else { return }
        brightnessBeforeScreensaver = Screensaver.brightness
        Screensaver.brightness = CGFloat(settings.screensaverBrightness)
        screensaverOn = true
    }

    private func wakeScreensaver() {
        guard screensaverOn else { return }
        screensaverOn = false
        Screensaver.brightness = settings.brightnessManagement
            ? CGFloat(settings.defaultBrightness) : brightnessBeforeScreensaver
        page.noteActivity()
    }

    private func checkInactivity(_ now: Date) {
        // Android: no inactivity return while the rotation or a planner event drives the page.
        guard !paused, !content.isScheduled else { return }
        if settings.dashboardMode {
            // Back to the tile grid, from a tile page only (Android).
            guard settings.inactivityEnabled, openTileID != nil,
                  now.timeIntervalSince(page.lastActivity) >= TimeInterval(settings.inactivityDelay) else { return }
            if settings.inactivityClearCache {
                let cache: Set<String> = [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache]
                WKWebsiteDataStore.default().removeData(ofTypes: cache, modifiedSince: .distantPast) {}
            }
            showGrid()
            return
        }
        guard page.errorReason == nil else { return }
        let rules = InactivityReturn.Rules(enabled: settings.inactivityEnabled,
                                           delay: TimeInterval(settings.inactivityDelay),
                                           clearCache: settings.inactivityClearCache,
                                           scrollTop: settings.inactivityScrollTop)
        let action = InactivityReturn.action(rules: rules, idle: now.timeIntervalSince(page.lastActivity),
                                             current: page.webView?.url, start: url)
        switch action {
        case .none: return
        case .goHome(let clearCache): page.load(homeURL, clearCache: clearCache)
        case .scrollTop: page.scrollToTop()
        }
        page.noteActivity(at: now)
    }

    private func updateTapRules() {
        taps.count = settings.returnTapCount
        taps.timeout = TimeInterval(settings.returnTapTimeout) / 1000
    }

    private func registerTap(at point: CGPoint) {
        if taps.register(point, at: ProcessInfo.processInfo.systemUptime) {
            openAdmin()
        }
    }

    /// The fallback gear button counts as taps at one fixed spot, as on Android.
    private func registerGearTap() {
        registerTap(at: CGPoint(x: -1000, y: -1000))
    }
}

/// Fallback settings button of the loading and error screens (Android `fallbackSettingsButton`):
/// tapping it the configured number of times opens the PIN screen.
private struct GearButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape.fill")
                .font(.system(size: Spacing.iconSize))
                .foregroundStyle(Colors.textSecondary)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Color.black.opacity(0.08)))
                .overlay(Circle().stroke(Color.black.opacity(0.12), lineWidth: 1))
        }
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("settingsGear")
        .padding(Spacing.xl)
    }
}

private struct LoadingOverlay: View {
    let gear: () -> Void

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Colors.surface.ignoresSafeArea()
            VStack(spacing: Spacing.lg) {
                ProgressView()
                    .controlSize(.large)
                    .tint(Colors.primary)
                Text("Loading...")
                    .textStyle(Typography.bodyLarge)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            GearButton(action: gear)
        }
    }
}

private struct ErrorOverlay: View {
    /// Nil when the URL is hidden (`general.hideErrorUrl`).
    let url: URL?
    let reason: String
    let autoReload: Bool
    let reload: () -> Void
    let gear: () -> Void

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Colors.surface.ignoresSafeArea()
            VStack(spacing: 0) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(Colors.warning)
                    .padding(.bottom, Spacing.lg)
                Text("Loading Error")
                    .textStyle(TextStyle(size: FontSizes.xl, weight: .bold, color: Colors.textPrimary))
                    .padding(.bottom, Spacing.md)
                Group {
                    if let url {
                        Text("URL: \(url.absoluteString)")
                    }
                    Text("Reason: \(reason)")
                    if autoReload {
                        Text("Automatic reload in 5 seconds...")
                    }
                }
                .textStyle(Typography.body)
                .multilineTextAlignment(.center)
                .padding(.bottom, Spacing.md)

                Button(action: reload) {
                    Label("Reload Now", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.primary)
                .padding(.top, Spacing.sm)

                Text("Tap the settings button 5× to return to settings")
                    .textStyle(Typography.hint)
                    .padding(.top, Spacing.xl)
            }
            .padding(Spacing.screenVertical)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            GearButton(action: gear)
        }
    }
}

/// Floating button that goes back in the page history (Android `webviewBackButton`).
/// It never leaves the kiosk: only shown when the page has a previous page.
private struct FloatingBackButton: View {
    let xPercent: Double
    let yPercent: Double
    let action: () -> Void

    var body: some View {
        GeometryReader { geometry in
            Button(action: action) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Colors.textOnPrimary)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(Colors.primary.opacity(0.9)))
                    .shadow(color: Colors.shadow.opacity(0.25), radius: 6, y: 2)
            }
            .accessibilityLabel("Back")
            .accessibilityIdentifier("webBackButton")
            // Percentages of the free space, so 0 % and 100 % keep the button on screen.
            .position(x: 24 + (geometry.size.width - 48) * xPercent / 100,
                      y: 24 + (geometry.size.height - 48) * yPercent / 100)
        }
    }
}

/// Small bottom-left button for shared tablets (Android `SessionResetButton`).
private struct SessionResetButton: View {
    let action: () -> Void

    var body: some View {
        VStack {
            Spacer()
            HStack {
                Button(action: action) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Colors.textSecondary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Colors.surface.opacity(0.9)))
                        .overlay(Circle().stroke(Colors.border, lineWidth: 1))
                }
                .accessibilityLabel("End the current session?")
                .accessibilityIdentifier("sessionResetButton")
                Spacer()
            }
        }
        .padding(Spacing.xl)
    }
}
