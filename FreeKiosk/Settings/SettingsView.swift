import SwiftUI
import UIKit

/// Admin settings, laid out like the Android `SettingsScreenNew.tsx`: title, status badge, icon tabs,
/// cards, and a Save button. Android-only tabs (Dashboard, Advanced) are not shown.
struct SettingsView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case general, display, security
        var id: Self { self }
        var title: LocalizedStringKey {
            switch self {
            case .general: "General"
            case .display: "Display"
            case .security: "Security"
            }
        }
        var icon: String {
            switch self {
            case .general: "house.fill"
            case .display: "display"
            case .security: "lock.shield.fill"
            }
        }
    }

    @EnvironmentObject private var settings: KioskSettings
    @EnvironmentObject private var guidedAccessMonitor: GuidedAccessMonitor
    @ObservedObject var pinStore: PinStore
    let close: () -> Void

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
                        case .security: SecurityTab(draft: binding, guidedAccess: guidedAccess, changePIN: { changingPIN = true })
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
        .onAppear { draft = SettingsDraft(settings) }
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
        }
        .padding(.top, Spacing.sm)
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
            SettingsInput(label: "URL", placeholder: "https://example.com",
                          hint: "The page shown full screen by the kiosk.",
                          error: showsURLError && !draft.isURLValid ? "Enter a valid http or https address." : nil,
                          keyboard: .URL, text: $draft.url)
        }
        SettingsSection(title: "Auto Reload", icon: "arrow.clockwise") {
            SettingsSwitch(label: "Reload on Error",
                           hint: "Automatically reload the page on network error",
                           isOn: $draft.autoReload)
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
        SettingsSection(title: "Page Edges", icon: "arrow.up.and.down") {
            SettingsSwitch(label: "Disable Overscroll Effect",
                           hint: "Remove the elastic stretch shown when dragging past the top or bottom of a page.",
                           isOn: $draft.disableOverscroll)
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
            Text("iOS only lets the person on site lock the iPad to an app. Settings > Accessibility > Guided Access, then triple-click the side or home button in FreeKiosk.")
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
