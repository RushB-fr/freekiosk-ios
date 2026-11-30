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
    let pullToRefresh: Bool
    @ObservedObject var page: KioskPage
    let certificates: CertificateTrust
    let urlFilter: UrlFilter
    let urlFilterShowFeedback: Bool
    /// HTTP Basic/Digest credentials for a host, or nil.
    let basicAuthCredential: (String) -> URLCredential?
    /// Every tap on the page, in view coordinates: feeds the secret gesture.
    let onTap: (CGPoint) -> Void
    /// Two-finger swipes (dashboard tile pages); nil leaves them to the page.
    var onTwoFingerSwipe: ((UISwipeGestureRecognizer.Direction) -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(page: page, certificates: certificates, basicAuthCredential: basicAuthCredential,
                    urlFilter: urlFilter, urlFilterShowFeedback: urlFilterShowFeedback, onTap: onTap,
                    onTwoFingerSwipe: onTwoFingerSwipe)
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
        page.webView = webView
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

        // Any touch (tap, scroll, pinch) restarts the inactivity timer.
        let activity = ActivityRecognizer(target: nil, action: nil)
        activity.onActivity = { [weak page] in MainActor.assumeIsolated { page?.noteActivity() } }
        webView.addGestureRecognizer(activity)

        if onTwoFingerSwipe != nil {
            for direction: UISwipeGestureRecognizer.Direction in [.up, .down, .left, .right] {
                let swipe = UISwipeGestureRecognizer(target: context.coordinator,
                                                     action: #selector(Coordinator.swiped(_:)))
                swipe.direction = direction
                swipe.numberOfTouchesRequired = 2
                swipe.cancelsTouchesInView = false
                swipe.delegate = context.coordinator
                webView.addGestureRecognizer(swipe)
            }
        }

        if pullToRefresh {
            // Needs the edge stretch, even when overscroll is otherwise disabled.
            webView.scrollView.bounces = true
            webView.scrollView.alwaysBounceVertical = true
            let refresh = UIRefreshControl()
            refresh.addTarget(context.coordinator, action: #selector(Coordinator.pulledToRefresh(_:)), for: .valueChanged)
            webView.scrollView.refreshControl = refresh
        }
        if !customUserAgent.isEmpty {
            webView.customUserAgent = customUserAgent
        }

        let update: (WKWebView) -> Void = { [weak page] _ in
            Task { @MainActor in page?.updateCanGoBack() }
        }
        context.coordinator.observations = [
            webView.observe(\.title) { view, _ in update(view) },
            webView.observe(\.canGoBack) { view, _ in update(view) },
            webView.observe(\.canGoForward) { view, _ in update(view) },
        ]

        context.coordinator.reloadToken = page.reloadToken
        context.coordinator.shownURL = url
        page.load(url)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.onTwoFingerSwipe = onTwoFingerSwipe
        // Planner or rotation moved to another page.
        if context.coordinator.shownURL != url {
            context.coordinator.shownURL = url
            page.load(url)
            return
        }
        guard context.coordinator.reloadToken != page.reloadToken else { return }
        context.coordinator.reloadToken = page.reloadToken
        page.load(page.reloadURL ?? url)
    }

    /// `Version/<iOS major> Mobile/15E148 Safari/604.1`, appended by WebKit to its own user agent.
    static var safariApplicationName: String {
        let major = UIDevice.current.systemVersion.split(separator: ".").first ?? "18"
        return "Version/\(major).0 Mobile/15E148 Safari/604.1"
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, UIGestureRecognizerDelegate {
        let page: KioskPage
        let certificates: CertificateTrust
        let basicAuthCredential: (String) -> URLCredential?
        let urlFilter: UrlFilter
        let urlFilterShowFeedback: Bool
        let onTap: (CGPoint) -> Void
        var onTwoFingerSwipe: ((UISwipeGestureRecognizer.Direction) -> Void)?
        /// Title and history changes, also from scripts (the dashboard bar shows them).
        var observations: [NSKeyValueObservation] = []
        var reloadToken = 0
        /// The page asked of this web view (start, rotation or planner page).
        var shownURL: URL?

        init(page: KioskPage, certificates: CertificateTrust, basicAuthCredential: @escaping (String) -> URLCredential?,
             urlFilter: UrlFilter, urlFilterShowFeedback: Bool, onTap: @escaping (CGPoint) -> Void,
             onTwoFingerSwipe: ((UISwipeGestureRecognizer.Direction) -> Void)?) {
            self.page = page
            self.certificates = certificates
            self.basicAuthCredential = basicAuthCredential
            self.urlFilter = urlFilter
            self.urlFilterShowFeedback = urlFilterShowFeedback
            self.onTap = onTap
            self.onTwoFingerSwipe = onTwoFingerSwipe
        }

        /// HTTPS certificates: the system decides first; a certificate it refuses (self-signed,
        /// expired...) loads only if an administrator trusted that exact certificate, or turned on
        /// "Accept All Certificates". Subresources and WebSockets (camera streams) go through here too.
        func webView(
            _ webView: WKWebView,
            didReceive challenge: URLAuthenticationChallenge,
            completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
        ) {
            let method = challenge.protectionSpace.authenticationMethod
            // Website authentication (401): configured credentials, once. A second challenge means
            // they were refused: let the page show the server's 401 instead of looping.
            if method == NSURLAuthenticationMethodHTTPBasic || method == NSURLAuthenticationMethodHTTPDigest {
                let host = challenge.protectionSpace.host
                let credential = challenge.previousFailureCount == 0
                    ? MainActor.assumeIsolated { basicAuthCredential(host) } : nil
                return credential.map { completionHandler(.useCredential, $0) }
                    ?? completionHandler(.performDefaultHandling, nil)
            }
            guard method == NSURLAuthenticationMethodServerTrust,
                  let trust = challenge.protectionSpace.serverTrust else {
                return completionHandler(.performDefaultHandling, nil)
            }
            let host = challenge.protectionSpace.host
            let certificates = certificates
            // The system evaluation can take time (network checks): off the main thread.
            DispatchQueue.global(qos: .userInitiated).async {
                let systemOK = SecTrustEvaluateWithError(trust, nil)
                let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        let decision = CertificateTrust.decide(systemOK: systemOK, host: host, leaf: leaf,
                                                               isTrusted: certificates.isTrusted,
                                                               acceptAll: certificates.acceptAll)
                        switch decision {
                        case .systemTrusted:
                            completionHandler(.performDefaultHandling, nil)
                        case .trustedByAdmin, .acceptedAll:
                            completionHandler(.useCredential, URLCredential(trust: trust))
                        case .refused(let certificate):
                            certificates.refused(certificate)
                            completionHandler(.performDefaultHandling, nil)
                        }
                    }
                }
            }
        }

        @objc func pulledToRefresh(_ control: UIRefreshControl) {
            guard let webView = control.superview?.superview as? WKWebView else {
                control.endRefreshing()
                return
            }
            webView.reload()
        }

        @objc func tapped(_ recognizer: UITapGestureRecognizer) {
            onTap(recognizer.location(in: recognizer.view))
        }

        @objc func swiped(_ recognizer: UISwipeGestureRecognizer) {
            onTwoFingerSwipe?(recognizer.direction)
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
            guard Self.allowedSchemes.contains(scheme) else { return decisionHandler(.cancel) }

            // URL filter, on the main frame (new windows load here too, see createWebViewWith).
            if navigationAction.targetFrame?.isMainFrame != false, scheme == "http" || scheme == "https",
               let target = navigationAction.request.url, urlFilter.isBlocked(target.absoluteString) {
                decisionHandler(.cancel)
                if urlFilterShowFeedback {
                    let host = target.host ?? target.absoluteString
                    MainActor.assumeIsolated { page.showBlocked(host: host) }
                }
                return
            }

            // Always load from the network: a page navigation (link, script) is replaced by a load
            // that clears the web cache first, so its images, scripts and styles are fetched again.
            // Our own loads carry `.reloadIgnoringLocalCacheData` and pass through.
            let request = navigationAction.request
            if navigationAction.targetFrame?.isMainFrame == true,
               request.httpMethod == "GET",
               navigationAction.navigationType != .backForward,
               request.cachePolicy != .reloadIgnoringLocalCacheData,
               scheme == "http" || scheme == "https",
               let url = request.url,
               MainActor.assumeIsolated({ page.alwaysLoadFromNetwork }) {
                decisionHandler(.cancel)
                MainActor.assumeIsolated { page.load(url) }
                return
            }
            decisionHandler(.allow)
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
            webView.scrollView.refreshControl?.endRefreshing()
            Task { @MainActor in self.page.didFinishLoading() }
        }

        /// Same-document navigations (history.pushState, anchors) also change "can go back".
        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            Task { @MainActor in self.page.updateCanGoBack() }
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            webView.scrollView.refreshControl?.endRefreshing()
            report(error, url: (error as NSError).userInfo[NSURLErrorFailingURLErrorKey] as? URL)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            webView.scrollView.refreshControl?.endRefreshing()
            report(error, url: webView.url)
        }

        /// The web content process died (memory pressure): reload instead of leaving a blank page.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            webView.reload()
        }

        private func report(_ error: Error, url: URL?) {
            guard KioskPage.isFatal(error) else { return }
            let reason = CertificateTrust.isCertificateError(error)
                ? String(localized: "The certificate of this site is not trusted (self-signed or expired). An administrator can trust it in Settings > General.")
                : error.localizedDescription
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

        /// Location for `navigator.geolocation`: granted without the web prompt, like the camera. iOS
        /// still asks the system permission once (usage text in `project.yml`). Before iOS 27 there is
        /// no delegate call, and WebKit shows its own prompt for each site.
        @available(iOS 27.0, *)
        func webView(
            _ webView: WKWebView,
            requestGeolocationPermissionFor origin: WKSecurityOrigin,
            initiatedByFrame frame: WKFrameInfo,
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
