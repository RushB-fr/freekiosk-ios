import SwiftUI
import UIKit
import WebKit

/// Full-screen web view showing the kiosk page. Nothing in the page may take the user out of the app.
///
/// The view is built once from the settings; `RootView` recreates it (`.id`) when a setting that
/// shapes it changes (URL, zoom, user agent, overscroll).
struct KioskWebView: UIViewRepresentable {
    let url: URL
    let zoomLevel: Int
    let zoomMode: ZoomMode
    let disableUserZoom: Bool
    let disableOverscroll: Bool
    let customUserAgent: String
    @ObservedObject var page: KioskPage
    /// Every tap on the page, in view coordinates: feeds the secret gesture.
    let onTap: (CGPoint) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(page: page, onTap: onTap)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        // Default user agent reads as Safari, so sites serve their normal mobile/tablet version.
        configuration.applicationNameForUserAgent = Self.safariApplicationName
        if let script = WebScripts.zoom(level: zoomLevel, mode: zoomMode, disableUserZoom: disableUserZoom) {
            configuration.userContentController.addUserScript(
                WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
            )
        }

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.bounces = !disableOverscroll
        webView.scrollView.pinchGestureRecognizer?.isEnabled = !disableUserZoom
        webView.allowsLinkPreview = false

        // Watches taps without taking them from the page.
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.cancelsTouchesInView = false
        tap.delaysTouchesBegan = false
        tap.delaysTouchesEnded = false
        tap.delegate = context.coordinator
        webView.addGestureRecognizer(tap)
        if !customUserAgent.isEmpty {
            webView.customUserAgent = customUserAgent
        }

        context.coordinator.reloadToken = page.reloadToken
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard context.coordinator.reloadToken != page.reloadToken else { return }
        context.coordinator.reloadToken = page.reloadToken
        webView.load(URLRequest(url: page.reloadURL ?? url))
    }

    /// `Version/<iOS major> Mobile/15E148 Safari/604.1`, appended by WebKit to its own user agent.
    static var safariApplicationName: String {
        let major = UIDevice.current.systemVersion.split(separator: ".").first ?? "18"
        return "Version/\(major).0 Mobile/15E148 Safari/604.1"
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, UIGestureRecognizerDelegate {
        let page: KioskPage
        let onTap: (CGPoint) -> Void
        var reloadToken = 0

        init(page: KioskPage, onTap: @escaping (CGPoint) -> Void) {
            self.page = page
            self.onTap = onTap
        }

        @objc func tapped(_ recognizer: UITapGestureRecognizer) {
            onTap(recognizer.location(in: recognizer.view))
        }

        /// Recognize alongside WebKit's own gestures, so the page still gets every tap.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        /// Schemes that stay inside the web view. Anything else (tel:, mailto:, itms-apps:...)
        /// would hand over to another app.
        private static let allowedSchemes: Set<String> = ["http", "https", "about", "blob", "data"]

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            let scheme = navigationAction.request.url?.scheme?.lowercased() ?? ""
            decisionHandler(Self.allowedSchemes.contains(scheme) ? .allow : .cancel)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse,
            decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
        ) {
            if navigationResponse.isForMainFrame,
               let response = navigationResponse.response as? HTTPURLResponse,
               KioskPage.isFatal(httpStatus: response.statusCode) {
                decisionHandler(.cancel)
                let reason = "HTTP \(response.statusCode)"
                let url = response.url
                Task { @MainActor in self.page.didFail(reason: reason, url: url) }
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            Task { @MainActor in self.page.didStartLoading() }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor in self.page.didFinishLoading() }
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            report(error, url: (error as NSError).userInfo[NSURLErrorFailingURLErrorKey] as? URL)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            report(error, url: webView.url)
        }

        /// The web content process died (memory pressure): reload instead of leaving a blank page.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            webView.reload()
        }

        private func report(_ error: Error, url: URL?) {
            guard KioskPage.isFatal(error) else { return }
            let reason = error.localizedDescription
            Task { @MainActor in self.page.didFail(reason: reason, url: url) }
        }

        /// Camera and microphone for `getUserMedia`: granted without a web prompt, as on Android
        /// (`mediaCapturePermissionGrantType="grant"`). The page is chosen by the operator. iOS still
        /// asks the system permission once per device (usage texts in `project.yml`).
        func webView(
            _ webView: WKWebView,
            requestMediaCapturePermissionFor origin: WKSecurityOrigin,
            initiatedByFrame frame: WKFrameInfo,
            type: WKMediaCaptureType,
            decisionHandler: @escaping (WKPermissionDecision) -> Void
        ) {
            decisionHandler(.grant)
        }

        /// `target="_blank"` and `window.open`: load in the same view instead of a new window.
        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }
    }
}
