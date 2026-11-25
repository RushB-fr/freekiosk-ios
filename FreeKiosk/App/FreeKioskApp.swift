import SwiftUI
import UIKit

@main
struct FreeKioskApp: App {
    @StateObject private var settings = KioskSettings()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var settings: KioskSettings
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let url = settings.startURL {
                KioskScreen(url: url)
            } else {
                SetupView()
            }
        }
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            applyBrightness()
        }
        // iOS restores the system brightness when the device is unlocked: apply it again.
        .onChange(of: scenePhase) { if $0 == .active { applyBrightness() } }
        .onChange(of: settings.brightnessManagement) { _ in applyBrightness() }
        .onChange(of: settings.defaultBrightness) { _ in applyBrightness() }
    }

    private func applyBrightness() {
        guard settings.brightnessManagement else { return }
        let screens = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }
        for screen in screens {
            screen.brightness = CGFloat(settings.defaultBrightness)
        }
    }
}
