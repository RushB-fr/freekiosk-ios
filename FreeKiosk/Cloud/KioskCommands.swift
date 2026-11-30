import AVFoundation
import UIKit
import WebKit

/// Sound for the `speak`, `play_sound` and `audio_stop` commands. Kept alive between commands.
@MainActor
enum KioskAudio {
    private static let speech = AVSpeechSynthesizer()
    private static var player: AVPlayer?

    static func speak(_ text: String) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: Locale.preferredLanguages.first)
        speech.speak(utterance)
    }

    static func play(_ url: URL) {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        player = AVPlayer(url: url)
        player?.play()
    }

    static func stop() {
        speech.stopSpeaking(at: .immediate)
        player?.pause()
        player = nil
    }
}

extension KioskPage {
    /// PNG of what the web view shows, for the `screenshot` command.
    func snapshotPNG() async -> Data? {
        guard let webView else { return nil }
        let image: UIImage? = await withCheckedContinuation { continuation in
            webView.takeSnapshot(with: nil) { image, _ in continuation.resume(returning: image) }
        }
        return image?.pngData()
    }

    func evaluate(_ script: String) async -> CommandOutcome {
        guard let webView else { return .failure("No page loaded") }
        do {
            _ = try await webView.evaluateJavaScript(script)
            return .success("JavaScript executed")
        } catch {
            return .failure("JavaScript error: \(error.localizedDescription)")
        }
    }

    /// `clear_cache`: cache and cookies, then the page again.
    func clearCacheAndReload() async {
        let types: Set<String> = [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeCookies]
        await WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast)
        reload()
    }
}
