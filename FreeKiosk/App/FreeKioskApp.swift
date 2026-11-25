import SwiftUI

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

    var body: some View {
        Group {
            if let url = settings.startURL {
                KioskWebView(url: url)
                    .ignoresSafeArea()
            } else {
                SetupView()
            }
        }
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
    }
}
