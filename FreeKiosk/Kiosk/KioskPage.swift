import Foundation
import WebKit

/// Loading and error state of the kiosk page, shared by the web view and its overlays.
@MainActor
final class KioskPage: ObservableObject {
    /// Delay before an automatic reload, as on Android. Shorter only in tests.
    let autoReloadDelay: Duration

    init(autoReloadDelay: Duration = .seconds(5)) {
        self.autoReloadDelay = autoReloadDelay
    }

    /// True until the first page has finished loading.
    @Published private(set) var isLoading = true
    /// Non-nil while the error screen is shown, e.g. "HTTP 502" or the system error message.
    @Published private(set) var errorReason: String?
    /// Incremented to ask the web view to load `reloadURL` again.
    @Published private(set) var reloadToken = 0
    /// The page to load on reload: the one that failed, or nil for the start page.
    private(set) var reloadURL: URL?

    var autoReload = false
    private var autoReloadTask: Task<Void, Never>?

    // MARK: - Page actions (back button, session reset, inactivity return)

    /// The kiosk web view, set when it is created.
    weak var webView: WKWebView?
    /// Clear the web cache before each load (`general.alwaysLoadFromNetwork`).
    var alwaysLoadFromNetwork = false
    /// Restart the inactivity timer when a page loads (`general.inactivityReturn.resetOnNav`).
    var inactivityResetOnNav = true
    /// Last touch on the page, or page load when `inactivityResetOnNav`.
    private(set) var lastActivity = Date()
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    /// Title of the page, for the dashboard navigation bar.
    @Published private(set) var title = ""
    /// Address of the page on screen, reported to the cloud.
    @Published private(set) var currentURL = ""
    /// Host of the page the URL filter just blocked, shown for 2 s (Android toast).
    @Published private(set) var blockedHost: String?
    private var blockedTask: Task<Void, Never>?

    func showBlocked(host: String) {
        blockedHost = host
        blockedTask?.cancel()
        blockedTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.blockedHost = nil
        }
    }

    func noteActivity(at date: Date = Date()) {
        lastActivity = date
    }

    func updateCanGoBack() {
        canGoBack = webView?.canGoBack ?? false
        canGoForward = webView?.canGoForward ?? false
        title = webView?.title ?? ""
        currentURL = webView?.url?.absoluteString ?? currentURL
    }

    func goBack() {
        webView?.goBack()
    }

    func goForward() {
        webView?.goForward()
    }

    /// Loads `url`, first clearing the web cache when always loading from the network.
    func load(_ url: URL, clearCache: Bool = false) {
        guard let webView else { return }
        var request = URLRequest(url: url)
        if alwaysLoadFromNetwork { request.cachePolicy = .reloadIgnoringLocalCacheData }
        guard clearCache || alwaysLoadFromNetwork else { webView.load(request); return }
        let cache: Set<String> = [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache]
        WKWebsiteDataStore.default().removeData(ofTypes: cache, modifiedSince: .distantPast) { [weak webView] in
            webView?.load(request)
        }
    }

    /// Session reset for shared tablets: clears cookies, cache and web storage, then loads `home`.
    func resetSession(home: URL) {
        let all = WKWebsiteDataStore.allWebsiteDataTypes()
        WKWebsiteDataStore.default().removeData(ofTypes: all, modifiedSince: .distantPast) { [weak self] in
            self?.webView?.load(URLRequest(url: home))
        }
        noteActivity()
    }

    func scrollToTop() {
        webView?.evaluateJavaScript("window.scrollTo({ top: 0, behavior: 'smooth' })")
        webView?.scrollView.setContentOffset(.zero, animated: true)
    }

    func didStartLoading() {
        autoReloadTask?.cancel()
    }

    func didFinishLoading() {
        isLoading = false
        errorReason = nil
        updateCanGoBack()
        if inactivityResetOnNav { noteActivity() }
    }

    func didFail(reason: String, url: URL?) {
        isLoading = false
        errorReason = reason
        reloadURL = url
        autoReloadTask?.cancel()
        guard autoReload else { return }
        autoReloadTask = Task { [weak self] in
            try? await Task.sleep(for: self?.autoReloadDelay ?? .seconds(5))
            guard !Task.isCancelled else { return }
            self?.reload()
        }
    }

    func reload() {
        autoReloadTask?.cancel()
        errorReason = nil
        reloadToken += 1
    }

    // MARK: - Error classification (pure, unit tested)

    /// Whether a main-frame HTTP response should replace the page with the error screen.
    /// As on Android, 4xx pages are shown like a browser would (Cloudflare challenges are 403s);
    /// only 5xx responses are treated as a failure.
    nonisolated static func isFatal(httpStatus: Int) -> Bool {
        httpStatus >= 500
    }

    /// Whether a navigation error should show the error screen. Cancelled loads (a new navigation
    /// started, or our policy blocked a `tel:` link) are not errors.
    nonisolated static func isFatal(_ error: Error) -> Bool {
        let error = error as NSError
        if error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled { return false }
        if error.domain == WKError.errorDomain && error.code == 102 { return false } // frame load interrupted by policy
        return true
    }
}
