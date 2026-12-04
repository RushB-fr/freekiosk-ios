import SwiftUI
import UIKit

/// Admin settings, laid out like the Android `SettingsScreenNew.tsx`: title, status badge, icon tabs,
/// cards, and a Save button. The Android-only Advanced tab is not shown.
struct SettingsView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case general, display, dashboard, security, cloud
        var id: Self { self }
        var title: LocalizedStringKey {
            switch self {
            case .general: "General"
            case .display: "Display"
            case .dashboard: "Dashboard"
            case .security: "Security"
            case .cloud: "Cloud"
            }
        }
        var icon: String {
            switch self {
            case .general: "house.fill"
            case .display: "display"
            case .dashboard: "square.grid.2x2.fill"
            case .security: "lock.shield.fill"
            case .cloud: "cloud.fill"
            }
        }
    }

    @EnvironmentObject private var settings: KioskSettings
    @EnvironmentObject private var guidedAccessMonitor: GuidedAccessMonitor
    @ObservedObject var pinStore: PinStore
    let factoryReset: () -> Void
    let close: () -> Void
    /// The tab shown first (the welcome screen sends the operator straight to Cloud).
    var startTab: Tab = .general

    @State private var draft: SettingsDraft?
    @State private var tab: Tab = .general
    @State private var showsURLError = false
    @State private var changingPIN = false

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                if let binding = Binding($draft) {
                    VStack(spacing: 0) {
                        switch tab {
                        case .general: GeneralTab(draft: binding, showsURLError: showsURLError)
                        case .display: DisplayTab(draft: binding)
                        case .dashboard: DashboardTab(draft: binding)
                        case .cloud: CloudSection()
                        case .security:
                            SecurityTab(draft: binding, guidedAccess: guidedAccess, changePIN: { changingPIN = true })
                            BackupSection { draft = SettingsDraft(settings) }
                            ResetSection(reset: factoryReset)
                        }
                        footer
                    }
                    .padding(.horizontal, Spacing.screenHorizontal)
                    .padding(.vertical, Spacing.screenVertical)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Colors.background.ignoresSafeArea())
        .onAppear {
            draft = SettingsDraft(settings)
            tab = startTab
        }
        .fullScreenCover(isPresented: $changingPIN) {
            PinView(mode: .create, pinStore: pinStore, maxAttempts: settings.pinMaxAttempts,
                    onSuccess: { changingPIN = false }, onCancel: { changingPIN = false })
        }
    }

    private var guidedAccess: Bool { guidedAccessMonitor.isEnabled }

    private var header: some View {
        VStack(spacing: 0) {
            Text("Settings")
                .textStyle(Typography.title)
                .padding(.top, Spacing.lg)
            StatusBadge(isActive: guidedAccess, activeText: "Guided Access Active", inactiveText: "Guided Access Off")
                .padding(.horizontal, Spacing.screenHorizontal)
                .padding(.top, Spacing.md)
                .padding(.bottom, Spacing.lg)
                .frame(maxWidth: 720)
            HStack(spacing: 0) {
                ForEach(Tab.allCases) { item in
                    let active = item == tab
                    Button { tab = item } label: {
                        VStack(spacing: 4) {
                            Image(systemName: item.icon).font(.system(size: 20))
                            // Colour comes from the parent: active tab in brand blue.
                            Text(item.title)
                                .font(.system(size: Typography.tab.size, weight: active ? .semibold : .medium))
                                .tracking(Typography.tab.tracking)
                                .textCase(.uppercase)
                                // Five tabs: long names (TABLEAU DE BORD) shrink rather than wrap.
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        .foregroundStyle(active ? Colors.tabActive : Colors.tabInactive)
                        .padding(.vertical, Spacing.md)
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(active ? Colors.tabIndicator : .clear)
                                .frame(height: Spacing.tabIndicatorHeight)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .background(Colors.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(Colors.border).frame(height: 1) }
    }

    private var footer: some View {
        VStack(spacing: Spacing.md) {
            Button(action: save) {
                Label("Save", systemImage: "square.and.arrow.down.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            Button("Back to Kiosk", action: close)
                .font(Typography.label.font)
                .foregroundStyle(Colors.primary)
                .padding(.vertical, Spacing.sm)
            // Asked for by support (freekiosk.app/support), as on Android.
            Text("Version \(Self.appVersion)")
                .textStyle(Typography.hint)
                .accessibilityIdentifier("appVersion")
        }
        .padding(.top, Spacing.sm)
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    private func save() {
        guard let draft else { return }
        guard draft.apply(to: settings) else {
            showsURLError = true
            tab = .general
            return
        }
        close()
    }
}

private struct GeneralTab: View {
    @Binding var draft: SettingsDraft
    let showsURLError: Bool

    var body: some View {
        SettingsSection(title: "Web Page", icon: "globe") {
            SettingsSwitch(label: "Use Dashboard Mode", hint: "Replace single URL with a multi-URL dashboard",
                           isOn: $draft.dashboardMode)
                .accessibilityIdentifier("dashboardMode")
            if draft.dashboardMode {
                SettingsInfoBox(kind: .info, text: "Dashboard mode is active. Configure your tiles in the Dashboard tab.")
            } else {
                SettingsInput(label: "URL", placeholder: "https://example.com",
                              hint: "The page shown full screen by the kiosk.",
                              error: showsURLError && !draft.isURLValid ? "Enter a valid http or https address." : nil,
                              keyboard: .URL, text: $draft.url)
            }
        }
        SettingsSection(title: "Website Authentication", icon: "person.badge.key") {
            SettingsInput(label: "Username", placeholder: "Leave empty to disable",
                          hint: "Username for HTTP Basic Auth (401 challenges)", text: $draft.basicAuthUsername)
            Text("Password").textStyle(Typography.label).padding(.bottom, Spacing.sm)
            SecureField("Password", text: $draft.basicAuthPassword)
                .font(.system(size: FontSizes.lg))
                .padding(.horizontal, Spacing.inputPadding)
                .frame(minHeight: Spacing.inputHeight)
                .background(RoundedRectangle(cornerRadius: Spacing.inputRadius).fill(Colors.surfaceVariant))
                .overlay(RoundedRectangle(cornerRadius: Spacing.inputRadius).stroke(Colors.border, lineWidth: 1))
                .accessibilityIdentifier("basicAuthPassword")
            Text("Stored in the device Keychain (not in plain text)").textStyle(Typography.hint).padding(.top, Spacing.xs)
            SettingsInfoBox(kind: .info, text: "When a website returns a 401 Unauthorized response, FreeKiosk will automatically reply with these credentials. Leave username empty to disable.")
        }
        CertificatesSection()
        RotationSection(draft: $draft)
        PlannerSection(draft: $draft)
        SettingsSection(title: "Auto Reload", icon: "arrow.clockwise") {
            SettingsSwitch(label: "Reload on Error",
                           hint: "Automatically reload the page on network error",
                           isOn: $draft.autoReload)
            SettingsSwitch(label: "Hide the URL on the error screen",
                           hint: "Show only the error message when a page fails to load, not its address",
                           isOn: $draft.hideErrorUrl)
            SettingsSwitch(label: "Always Load from the Network",
                           hint: "Fetch every image, script and style sheet again on each load, so an updated site never shows old files. Uses more data, and the page cannot show from cache while the network is down.",
                           isOn: $draft.alwaysLoadFromNetwork)
        }
        SettingsSection(title: "Inactivity Return", icon: "clock.arrow.circlepath") {
            SettingsSwitch(label: "Return to Start Page on Inactivity",
                           hint: "Automatically navigate back to the start URL when the screen hasn't been touched for a set duration",
                           isOn: $draft.inactivityEnabled)
            if draft.inactivityEnabled {
                SettingsSlider(label: "Inactivity Timeout (seconds)",
                               hint: "Time in seconds before returning to start page (5-3600)",
                               range: 5...3600, step: 5, presets: [30, 60, 300, 600],
                               format: { "\(Int($0)) s" },
                               value: Binding(get: { Double(draft.inactivityDelay) },
                                              set: { draft.inactivityDelay = Int($0) }))
                SettingsSwitch(label: "Reset Timer on Page Load",
                               hint: "Restart the inactivity timer when a new page loads within the WebView",
                               isOn: $draft.inactivityResetOnNav)
                SettingsSwitch(label: "Clear Cache on Return",
                               hint: "Clear the WebView cache when returning to the start page (full reload)",
                               isOn: $draft.inactivityClearCache)
                SettingsSwitch(label: "Scroll to Top on Start Page",
                               hint: "Smoothly scroll back to the top of the page when already on the start page",
                               isOn: $draft.inactivityScrollTop)
            }
        }
        SettingsSection(title: "Web Navigation Button", icon: "chevron.left.circle") {
            SettingsSwitch(label: "Enable Back Button",
                           hint: "Show a floating button to navigate back in web history (NOT app navigation)",
                           isOn: $draft.backButtonEnabled)
            if draft.backButtonEnabled {
                SettingsSlider(label: "Position X (%)", hint: "Horizontal position: 0% (left) to 100% (right)",
                               range: 0...100, format: { "\(Int($0)) %" }, value: $draft.backButtonX)
                SettingsSlider(label: "Position Y (%)", hint: "Vertical position: 0% (top) to 100% (bottom)",
                               range: 0...100, format: { "\(Int($0)) %" }, value: $draft.backButtonY)
            }
        }
        SettingsSection(title: "Session Reset Button", icon: "arrow.counterclockwise") {
            SettingsSwitch(label: "Enable Session Reset Button",
                           hint: "Show a small button in the bottom-left corner for shared tablets. After a confirmation it clears cookies, cache and web storage, then returns to the start URL.",
                           isOn: $draft.sessionResetButtonEnabled)
        }
    }
}

private struct DisplayTab: View {
    @Binding var draft: SettingsDraft

    var body: some View {
        SettingsSection(title: "Brightness Control", icon: "sun.max.fill") {
            SettingsSwitch(label: "App Brightness Control",
                           hint: draft.brightnessManagement
                               ? "FreeKiosk manages screen brightness"
                               : "System manages brightness (Control Center, iOS settings)",
                           isOn: $draft.brightnessManagement)
            if draft.brightnessManagement {
                SettingsSlider(label: "Brightness", range: 0...1, step: 0.05, presets: [0.25, 0.5, 0.75, 1],
                               format: { "\(Int(($0 * 100).rounded()))%" }, value: $draft.defaultBrightness)
            }
        }
        SettingsSection(title: "Web Page Zoom", icon: "plus.magnifyingglass") {
            SettingsModeSelector(label: "Mode",
                                 options: [(.standard, "Standard", "doc.text"), (.fit, "Home Assistant", "house")],
                                 hint: draft.zoomMode == .standard
                                     ? "Zooms the whole document (html). Recommended for most websites."
                                     : "Zooms the page body so dashboards re-flow to fill the screen.",
                                 selection: $draft.zoomMode)
            SettingsSlider(label: "Zoom Level",
                           hint: "Adjusts how web pages are rendered. 100% matches Safari's default.",
                           range: Double(KioskSettings.zoomRange.lowerBound)...Double(KioskSettings.zoomRange.upperBound),
                           step: 5, presets: [75, 100, 125, 150],
                           format: { "\(Int($0))%" },
                           value: Binding(get: { Double(draft.zoomLevel) }, set: { draft.zoomLevel = Int($0) }))
            SettingsSwitch(label: "Disable User Zoom",
                           hint: "Prevent pinch-to-zoom and double-tap zoom on the web page. The admin zoom level above still applies.",
                           isOn: $draft.disableUserZoom)
        }
        SettingsSection(title: "Screensaver", icon: "moon.zzz.fill") {
            SettingsSwitch(label: "Enable Screensaver", hint: "Activate screensaver after a period of inactivity",
                           isOn: $draft.screensaverEnabled)
            if draft.screensaverEnabled {
                SettingsModeSelector(label: "Screensaver Style",
                                     options: [(.dim, "Dim Only (default)", "sun.min"), (.url, "Web Page", "globe")],
                                     hint: draft.screensaverType == .dim
                                         ? "Just dim the brightness (current behavior)"
                                         : "Show a web page (clock, dashboard, HTML)",
                                     selection: $draft.screensaverType)
                if draft.screensaverType == .url {
                    SettingsInput(label: "Screensaver URL", placeholder: "https://example.com",
                                  hint: "The page is shown read-only; tap anywhere to wake",
                                  error: !draft.screensaverURL.isEmpty && KioskSettings.normalizedURL(draft.screensaverURL) == nil
                                      ? "Invalid URL. Enter a full URL starting with https:// or http://" : nil,
                                  keyboard: .URL, text: $draft.screensaverURL)
                }
                SettingsSlider(label: "Screensaver Brightness", hint: "Screen brightness when screensaver is active",
                               range: 0...1, step: 0.05, presets: [0, 0.05, 0.1],
                               format: { "\(Int(($0 * 100).rounded()))%" }, value: $draft.screensaverBrightness)
                if draft.screensaverType == .url && draft.screensaverBrightness < 0.1 {
                    SettingsInfoBox(kind: .warning, text: "Screensaver Brightness is below 10%. Raise it (see slider below) so the content is visible, or switch to Dim Only.")
                }
                SettingsSlider(label: "Inactivity Delay", hint: "Time in minutes before screensaver activates",
                               range: 1...120, step: 1, presets: [1, 5, 10, 30],
                               format: { "\(Int($0)) min" },
                               value: Binding(get: { Double(draft.screensaverInactivityDelay) / 60_000 },
                                              set: { draft.screensaverInactivityDelay = Int($0 * 60_000) }))
            }
        }
        SettingsSection(title: "Page Edges", icon: "arrow.up.and.down") {
            SettingsSwitch(label: "Disable Overscroll Effect",
                           hint: "Remove the elastic stretch shown when dragging past the top or bottom of a page.",
                           isOn: $draft.disableOverscroll)
            SettingsSwitch(label: "Pull Down to Refresh",
                           hint: "Drag down from the top of the page to reload it, as in a browser. Does nothing when the page or the list under your finger is scrolled.",
                           isOn: $draft.pullToRefresh)
        }
        SettingsSection(title: "Screen Orientation", icon: "rectangle.portrait.rotate") {
            if UIDevice.current.userInterfaceIdiom == .pad {
                // iPadOS ignores an app's orientation lock (observed on iPadOS 27): say so instead of
                // offering a setting that does nothing.
                SettingsInfoBox(kind: .info, text: "On iPad, the system decides the orientation. To keep the kiosk in one orientation, turn on Rotation Lock in Control Center.")
            } else {
            SettingsRadioGroup(hint: "Lock the screen to one orientation, or follow the device.",
                               options: [(.auto, "Follow the device"), (.portrait, "Portrait"),
                                         (.landscape, "Landscape"), (.reversePortrait, "Portrait (upside down)"),
                                         (.reverseLandscape, "Landscape (reversed)")],
                               selection: $draft.screenOrientation)
            }
        }
        SettingsSection(title: "User Agent", icon: "person.text.rectangle") {
            SettingsInput(label: "Custom User Agent", placeholder: "Default (Safari)",
                          hint: draft.customUserAgent.isEmpty
                              ? "Leave empty to use the default Safari user agent."
                              : "Custom UA active. Clear the field to use the default.",
                          text: $draft.customUserAgent)
        }
    }
}

private struct SecurityTab: View {
    @Binding var draft: SettingsDraft
    let guidedAccess: Bool
    let changePIN: () -> Void

    var body: some View {
        SettingsSection(title: "Lock Mode", icon: "lock.fill") {
            Text("Guided Access").textStyle(Typography.label)
            Text("iOS only lets the person on site lock the device to an app. Settings > Accessibility > Guided Access, then triple-click the side or home button in FreeKiosk.")
                .textStyle(Typography.hint)
                .padding(.top, Spacing.xs)
            SettingsInfoBox(kind: guidedAccess ? .success : .warning,
                            text: guidedAccess
                                ? "Guided Access is on: only the 5-tap gesture + PIN code opens the settings."
                                : "Guided Access is off: a visitor can leave the app with a swipe from the bottom edge.")
        }
        SettingsSection(title: guidedAccess ? "Guided Access Setup" : "How to Lock This \(UIDevice.current.model)", icon: "list.number") {
            GuidedAccessGuide()
        }
        SettingsSection(title: "Settings Access", icon: "hand.tap.fill") {
            SettingsSlider(label: "Taps to Open Settings",
                           hint: "Tap this many times at the same spot to open the settings.",
                           range: Double(KioskSettings.tapCountRange.lowerBound)...Double(KioskSettings.tapCountRange.upperBound),
                           format: { "\(Int($0))" },
                           value: Binding(get: { Double(draft.returnTapCount) }, set: { draft.returnTapCount = Int($0) }))
            SettingsSlider(label: "Time Allowed",
                           hint: "All the taps must happen within this time.",
                           range: Double(KioskSettings.tapTimeoutRange.lowerBound)...Double(KioskSettings.tapTimeoutRange.upperBound),
                           step: 250, format: { "\(($0 / 1000).formatted(.number.precision(.fractionLength(0...2)))) s" },
                           value: Binding(get: { Double(draft.returnTapTimeout) }, set: { draft.returnTapTimeout = Int($0) }))
        }
        SettingsSection(title: "URL Filtering", icon: "line.3.horizontal.decrease.circle") {
            SettingsSwitch(label: "Enable URL Filtering",
                           hint: "Control which URLs can be accessed in the kiosk browser",
                           isOn: $draft.urlFilterEnabled)
            if draft.urlFilterEnabled {
                SettingsModeSelector(label: "Filter Mode",
                                     options: [(.blacklist, "Blacklist", "nosign"), (.whitelist, "Whitelist", "checkmark.circle")],
                                     hint: draft.urlFilterMode == .blacklist
                                         ? "URLs matching these patterns will be blocked. The main kiosk URL is always allowed, even if it matches a pattern."
                                         : "Only the main kiosk URL and URLs matching these patterns will be allowed. With an empty list, only your kiosk URL can be accessed.",
                                     selection: $draft.urlFilterMode)
                UrlListEditor(items: $draft.urlFilterList, placeholder: "*example.com*",
                              emptyHint: draft.urlFilterMode == .blacklist
                                  ? "Add URL patterns to block"
                                  : "Only your main kiosk URL is currently allowed. Add patterns to allow more URLs.",
                              validate: { UrlFilter.compile($0) == nil ? nil : $0 })
                SettingsInfoBox(kind: .info, text: "Use * as wildcard to match any characters.\n\nExamples:\n• *facebook.com* → matches any URL containing facebook.com\n• */privacy* → matches any path containing /privacy\n• https://example.com/admin/* → matches all admin pages")
                SettingsSwitch(label: "Show Blocked Notification",
                               hint: "Briefly display a toast message when a URL is blocked",
                               isOn: $draft.urlFilterShowFeedback)
            }
        }
        SettingsSection(title: "PIN Code", icon: "key.fill") {
            SettingsSlider(label: "Attempts Before Lockout",
                           hint: "After this many wrong PINs, the PIN screen is locked for 15 minutes.",
                           range: Double(KioskSettings.pinAttemptsRange.lowerBound)...Double(KioskSettings.pinAttemptsRange.upperBound),
                           format: { "\(Int($0))" },
                           value: Binding(get: { Double(draft.pinMaxAttempts) }, set: { draft.pinMaxAttempts = Int($0) }))
            Button("Change PIN", action: changePIN)
                .font(Typography.label.font)
                .foregroundStyle(Colors.primary)
        }
    }
}

/// Self-signed certificates (#41): trust the one the kiosk page refused, remove trusted ones, or
/// accept them all. Applied at once (not on Save): trusting is an explicit administrator action.
private struct CertificatesSection: View {
    @EnvironmentObject private var certificates: CertificateTrust

    var body: some View {
        SettingsSection(title: "HTTPS Certificates", icon: "lock.shield") {
            SettingsSwitch(label: "Accept All Certificates",
                           hint: "Loads pages and streams whose certificate is self-signed or expired, without asking.",
                           isOn: $certificates.acceptAll)
                .accessibilityIdentifier("acceptAllCertificates")
            if certificates.acceptAll {
                SettingsInfoBox(kind: .warning, text: "Only on a network you control: a fake site would be accepted too.")
            }
            if let refused = certificates.lastRefused, !certificates.acceptAll {
                Text("Certificate refused by the kiosk page").textStyle(Typography.label)
                CertificateDetails(certificate: refused)
                SettingsInfoBox(kind: .warning, text: "Trust it only if this is your own server (Home Assistant, NAS...) and the fingerprint matches the one of its certificate.")
                Button("Trust This Certificate") { certificates.trust(refused) }
                    .buttonStyle(.primary)
                    .padding(.top, Spacing.md)
                    .accessibilityIdentifier("trustCertificate")
            }
            if !certificates.trusted.isEmpty {
                Text("Trusted Certificates").textStyle(Typography.label).padding(.top, Spacing.md)
                ForEach(certificates.trusted) { certificate in
                    HStack(alignment: .top) {
                        CertificateDetails(certificate: certificate)
                        Spacer()
                        Button("Remove") { certificates.remove(certificate) }
                            .font(Typography.labelSmall.font)
                            .foregroundStyle(Colors.error)
                    }
                    .padding(.vertical, Spacing.xs)
                }
            }
        }
    }
}

private struct CertificateDetails: View {
    let certificate: CertificateTrust.Certificate

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(verbatim: certificate.host).textStyle(Typography.labelSmall)
            if !certificate.subject.isEmpty {
                Text(verbatim: certificate.subject).textStyle(Typography.hint)
            }
            Text(verbatim: "SHA-256 " + certificate.formattedFingerprint)
                .textStyle(Typography.mono)
                .textSelection(.enabled)
        }
        .padding(.top, Spacing.xs)
    }
}

/// FreeKiosk Cloud (Android: Advanced tab, Cloud Management): enroll with a token from the
/// dashboard, see the link, leave. Applied at once, not on Save.
private struct CloudSection: View {
    @EnvironmentObject private var cloud: CloudLink
    @State private var server = CloudLink.defaultServer
    @State private var token = ""
    @State private var busy = false
    @State private var error: String?
    @State private var confirmingLeave = false
    @State private var confirmingEnroll = false
    @State private var scanning = false

    var body: some View {
        SettingsSection(title: "Cloud Management", icon: "cloud") {
            if let credentials = cloud.credentials {
                SettingsInfoBox(kind: .success, text: "This device is enrolled in \(credentials.organizationName).")
                status
                Button { confirmingLeave = true } label: {
                    Label(busy ? "Unenrolling..." : "Leave Cloud Management", systemImage: "xmark.icloud")
                        .font(Typography.label.font)
                        .foregroundStyle(Colors.error)
                        .frame(maxWidth: .infinity, minHeight: Spacing.inputHeight)
                        .overlay(RoundedRectangle(cornerRadius: Spacing.inputRadius).stroke(Colors.error, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(busy)
                .accessibilityIdentifier("leaveCloud")
                .padding(.top, Spacing.md)
            } else {
                SettingsInfoBox(kind: .info, text: "Enroll this device in a FreeKiosk Cloud instance to manage it remotely.")
                    .padding(.bottom, Spacing.md)
                SettingsInput(label: "Cloud URL", placeholder: "https://cloud.freekiosk.app", keyboard: .URL, text: $server)
                    .accessibilityIdentifier("cloudURL")
                SettingsInput(label: "Enrollment Token", placeholder: "A1B2C3", text: $token)
                    .accessibilityIdentifier("enrollmentToken")
                if EnrollmentScanner.isAvailable {
                    Button { scanning = true } label: {
                        Label("Scan QR Code", systemImage: "qrcode.viewfinder")
                            .font(Typography.label.font)
                            .foregroundStyle(Colors.primary)
                            .frame(maxWidth: .infinity, minHeight: Spacing.inputHeight)
                            .overlay(RoundedRectangle(cornerRadius: Spacing.inputRadius).stroke(Colors.primary, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, Spacing.md)
                }
                if let error {
                    Text(verbatim: error)
                        .textStyle(TextStyle(size: FontSizes.sm, weight: .regular, color: Colors.error))
                        .padding(.bottom, Spacing.sm)
                        .accessibilityIdentifier("enrollmentError")
                }
                Button { confirmingEnroll = true } label: {
                    Label(busy ? "Enrolling..." : "Enroll Device", systemImage: "icloud.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary)
                .disabled(busy)
                .accessibilityIdentifier("enrollDevice")
            }
        }
        .fullScreenCover(isPresented: $scanning) {
            EnrollmentScanner(scanned: { code in
                if let server = code.server, !server.isEmpty { self.server = server }
                token = code.token
                scanning = false
            }, cancel: { scanning = false })
        }
        .alert("Leave Cloud Management", isPresented: $confirmingLeave) {
            Button("Cancel", role: .cancel) {}
            Button("Unenroll", role: .destructive, action: leave)
        } message: {
            Text("This will disconnect the device from the cloud and wipe all FreeKiosk settings.\n\nContinue?")
        }
        .alert("Enroll in Cloud Management", isPresented: $confirmingEnroll) {
            Button("Cancel", role: .cancel) {}
            Button("Enroll", role: .destructive, action: enroll)
        } message: {
            Text("Enrolling will reset all local FreeKiosk settings. The device will then be configured from the cloud.\n\nContinue?")
        }
    }

    @ViewBuilder
    private var status: some View {
        switch cloud.status {
        case .idle:
            Text("Connecting...").textStyle(Typography.hint)
        case .connected(let date):
            Text("Last contact: \(date.formatted(date: .omitted, time: .standard))").textStyle(Typography.hint)
                .accessibilityIdentifier("cloudStatus")
        case .failing(let reason):
            Text("Cloud not reachable: \(reason)")
                .textStyle(TextStyle(size: FontSizes.sm, weight: .regular, color: Colors.warning))
                .accessibilityIdentifier("cloudStatus")
        }
    }

    private func enroll() {
        busy = true
        error = nil
        Task {
            error = await cloud.enroll(server: server, token: token)
            busy = false
            if error == nil { token = "" }
        }
    }

    private func leave() {
        busy = true
        Task {
            await cloud.leave()
            busy = false
        }
    }
}

/// Reset All Settings, as on Android: back to the first launch, PIN included.
private struct ResetSection: View {
    let reset: () -> Void
    @State private var confirming = false

    var body: some View {
        SettingsSection(title: "Reset", icon: "arrow.counterclockwise") {
            Button { confirming = true } label: {
                Label("Reset All Settings", systemImage: "trash")
                    .font(Typography.label.font)
                    .foregroundStyle(Colors.error)
                    .frame(maxWidth: .infinity, minHeight: Spacing.inputHeight)
                    .overlay(RoundedRectangle(cornerRadius: Spacing.inputRadius).stroke(Colors.error, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("resetAllSettings")
        }
        .alert("Reset", isPresented: $confirming) {
            Button("Cancel", role: .cancel) {}
            Button("Reset", role: .destructive, action: reset)
        } message: {
            Text("This will erase all settings and restart the app with default values.\n\nContinue?")
        }
    }
}

/// Backup & Restore (#46), in the Android file format (see `KioskBackup`). Exports the saved
/// settings; a restore applies at once and refreshes the values being edited.
private struct BackupSection: View {
    @EnvironmentObject private var settings: KioskSettings
    let onRestored: () -> Void

    @State private var exportFile: URL?
    @State private var choosingFile = false
    @State private var pendingRestore: Data?
    @State private var result: RestoreResult?

    enum RestoreResult: Identifiable {
        case restored(KioskBackup.ImportResult)
        case invalid
        var id: String { if case .invalid = self { "invalid" } else { "restored" } }
    }

    var body: some View {
        SettingsSection(title: "Backup & Restore", icon: "externaldrive") {
            Text("Save the settings to a file, or load a file exported by FreeKiosk on another device. The PIN is never saved in the file.")
                .textStyle(Typography.hint)
                .padding(.bottom, Spacing.md)
            // Stacked: side by side, two primary buttons (min. 200 pt each) overflow an iPhone screen.
            VStack(spacing: Spacing.md) {
                if let exportFile {
                    ShareLink(item: exportFile) {
                        Label("Export", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("exportBackup")
                }
                Button { choosingFile = true } label: {
                    Label("Import", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary)
                .accessibilityIdentifier("importBackup")
            }
        }
        .onAppear(perform: writeExportFile)
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.json]) { picked in
            guard case .success(let url) = picked else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            pendingRestore = try? Data(contentsOf: url)
            if pendingRestore == nil { result = .invalid }
        }
        .alert("Restore Configuration", isPresented: Binding(get: { pendingRestore != nil },
                                                             set: { if !$0 { pendingRestore = nil } })) {
            Button("Cancel", role: .cancel) { pendingRestore = nil }
            Button("Restore") { restore() }
        } message: {
            Text("This will replace all current settings with the backup.\n\nAre you sure you want to continue?")
        }
        .alert(item: $result) { result in
            switch result {
            case .invalid:
                Alert(title: Text("Invalid Backup"), message: Text("The selected file is not a valid FreeKiosk backup."))
            case .restored(let done):
                Alert(title: Text("Restore Complete"),
                      message: Text(done.hadPIN
                          ? "Configuration restored successfully!\n\nThe PIN was not imported: the current PIN stays."
                          : "Configuration restored successfully!"))
            }
        }
    }

    private func writeExportFile() {
        guard let data = try? KioskBackup.export(settings) else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(KioskBackup.fileName())
        if (try? data.write(to: url, options: .atomic)) != nil { exportFile = url }
    }

    private func restore() {
        guard let data = pendingRestore else { return }
        pendingRestore = nil
        if let done = try? KioskBackup.import(data, into: settings) {
            onRestored()
            writeExportFile()
            result = .restored(done)
        } else {
            result = .invalid
        }
    }
}
