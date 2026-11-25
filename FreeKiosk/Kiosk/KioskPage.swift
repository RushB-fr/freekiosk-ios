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

    func didStartLoading() {
        autoReloadTask?.cancel()
    }

    func didFinishLoading() {
        isLoading = false
        errorReason = nil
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
