import SwiftUI
import UIKit
import WebKit

/// Screensaver (`general.screensaver`), the in-app part of the Android one: after a delay without a
/// touch, dim the screen (`dim`) or show a page (`url`); the first touch wakes it and is not passed
/// to the kiosk page. iOS cannot turn the screen off: at 0 % the screen is covered in black.
enum Screensaver {
    static func shouldStart(enabled: Bool, inactivityEnabled: Bool, delayMilliseconds: Int, idle: TimeInterval) -> Bool {
        enabled && inactivityEnabled && idle * 1000 >= Double(delayMilliseconds)
    }

    /// Brightness of the screens of the app's scenes.
    @MainActor
    static var brightness: CGFloat? {
        get { screens.first?.brightness }
        set { if let value = newValue { screens.forEach { $0.brightness = value } } }
    }

    @MainActor
    private static var screens: [UIScreen] {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }
    }
}

struct ScreensaverOverlay: View {
    let type: ScreensaverType
    let url: URL?
    let brightness: Double
    let wake: () -> Void

    var body: some View {
        ZStack {
            if type == .url, let url {
                ScreensaverWebView(url: url)
                    .allowsHitTesting(false)
            } else if brightness == 0 {
                Color.black
            } else {
                // Dim only: the page stays visible, the touch that wakes is not passed to it.
                Color.black.opacity(0.001)
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture(perform: wake)
        .gesture(DragGesture(minimumDistance: 0).onEnded { _ in wake() })
        .accessibilityElement()
        .accessibilityLabel("Screensaver")
        .accessibilityIdentifier("screensaver")
        .accessibilityAddTraits(.isButton)
    }
}

/// Read-only page shown by the `url` screensaver.
private struct ScreensaverWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isUserInteractionEnabled = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}
