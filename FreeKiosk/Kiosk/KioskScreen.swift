import SwiftUI

/// The kiosk: the web page full screen, with the loading and error screens of the Android app
/// (`WebViewComponent.tsx`) on top when needed.
struct KioskScreen: View {
    @EnvironmentObject private var settings: KioskSettings
    @StateObject private var page = KioskPage()
    let url: URL

    var body: some View {
        ZStack {
            KioskWebView(
                url: url,
                zoomLevel: settings.zoomLevel,
                zoomMode: settings.zoomMode,
                disableUserZoom: settings.disableUserZoom,
                disableOverscroll: settings.disableOverscroll,
                customUserAgent: settings.customUserAgent,
                page: page
            )
            .id(settings.webViewIdentity)
            .ignoresSafeArea()

            if page.isLoading {
                LoadingOverlay()
            }
            if let reason = page.errorReason {
                ErrorOverlay(url: page.reloadURL ?? url, reason: reason,
                             autoReload: settings.autoReload, reload: page.reload)
            }
        }
        .onAppear { page.autoReload = settings.autoReload }
        .onChange(of: settings.autoReload) { page.autoReload = $0 }
    }
}

private struct LoadingOverlay: View {
    var body: some View {
        ZStack {
            Colors.surface.ignoresSafeArea()
            VStack(spacing: Spacing.lg) {
                ProgressView()
                    .controlSize(.large)
                    .tint(Colors.primary)
                Text("Loading...")
                    .textStyle(Typography.bodyLarge)
            }
        }
    }
}

private struct ErrorOverlay: View {
    let url: URL
    let reason: String
    let autoReload: Bool
    let reload: () -> Void

    var body: some View {
        ZStack {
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
            }
            .padding(Spacing.screenVertical)
            .frame(maxWidth: 480)
        }
    }
}
