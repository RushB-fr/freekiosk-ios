import SwiftUI

/// The kiosk: the web page full screen, with the loading and error screens of the Android app
/// (`WebViewComponent.tsx`) on top when needed. The secret tap gesture calls `openAdmin`.
struct KioskScreen: View {
    @EnvironmentObject private var settings: KioskSettings
    @StateObject private var page = KioskPage()
    @State private var taps = TapSequence(count: 5, timeout: 1.5)
    let url: URL
    let openAdmin: () -> Void

    var body: some View {
        ZStack {
            KioskWebView(
                url: url,
                zoomLevel: settings.zoomLevel,
                zoomMode: settings.zoomMode,
                disableUserZoom: settings.disableUserZoom,
                disableOverscroll: settings.disableOverscroll,
                customUserAgent: settings.customUserAgent,
                page: page,
                onTap: { registerTap(at: $0) }
            )
            .id(settings.webViewIdentity)
            .ignoresSafeArea()

            if page.isLoading {
                LoadingOverlay(gear: registerGearTap)
            }
            if let reason = page.errorReason {
                ErrorOverlay(url: page.reloadURL ?? url, reason: reason,
                             autoReload: settings.autoReload, reload: page.reload, gear: registerGearTap)
            }
        }
        .onAppear {
            page.autoReload = settings.autoReload
            updateTapRules()
        }
        .onChange(of: settings.autoReload) { page.autoReload = $0 }
        .onChange(of: settings.returnTapCount) { _ in updateTapRules() }
        .onChange(of: settings.returnTapTimeout) { _ in updateTapRules() }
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
    let url: URL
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
                    Text("URL: \(url.absoluteString)")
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
