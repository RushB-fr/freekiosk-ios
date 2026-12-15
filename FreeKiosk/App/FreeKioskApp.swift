import SwiftUI
import UIKit

@main
struct FreeKioskApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    /// Bumped by "Reset All Settings": the whole app is rebuilt from the emptied storage.
    @State private var generation = 0

    init() {
        defer { FirstLaunch.clearLeftoverSecrets() }
        #if DEBUG
        // UI tests start from a blank install: no settings, no PIN.
        if ProcessInfo.processInfo.arguments.contains("-uiTestingReset") {
            if let domain = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: domain)
            }
            KeychainStore().set(nil, for: "pin.hash")
            UserDefaults.standard.removeObject(forKey: "ios.trustedCertificates")
            UserDefaults.standard.removeObject(forKey: CertificateTrust.acceptAllKey)
            KeychainStore().set(nil, for: KioskSettings.Key.basicAuthPassword)
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            AppContent(rebuild: { generation += 1 })
                .id(generation)
        }
    }
}

/// The app's state objects, created from the stored settings. A new identity (after a reset)
/// creates them again.
private struct AppContent: View {
    let rebuild: () -> Void
    @StateObject private var settings = KioskSettings()
    @StateObject private var guidedAccess = GuidedAccessMonitor()
    @StateObject private var certificates = CertificateTrust()
    @StateObject private var pinStore = PinStore()
    @StateObject private var cloud = CloudLink()

    var body: some View {
        RootView(pinStore: pinStore, factoryReset: factoryReset)
            .environmentObject(settings)
            .environmentObject(guidedAccess)
            .environmentObject(certificates)
            .environmentObject(cloud)
            .onAppear {
                // As on Android: enrolling erases the local settings (the cloud configures the
                // device), and leaving the cloud erases everything.
                cloud.enrolled = { FactoryReset.perform(keepingCloudKey: true) { rebuild() } }
                cloud.left = { FactoryReset.perform { rebuild() } }
            }
    }

    /// An enrolled device tells the cloud it leaves; leaving then erases everything.
    private func factoryReset() {
        Task {
            if cloud.isEnrolled {
                await cloud.leave()
            } else {
                FactoryReset.perform { rebuild() }
            }
        }
    }
}

/// What covers the kiosk page. The page stays loaded underneath.
enum AdminRoute: Identifiable {
    /// First setup, or no PIN yet: the operator must choose one.
    case createPIN(thenSettings: Bool)
    /// Once, after the first setup: how to get back to the settings.
    case welcome
    case unlock
    case settings
    /// The settings on the Cloud tab (from the welcome screen).
    case cloudSettings

    /// One identity for every step: going from the PIN to the settings swaps the content of the
    /// same full-screen cover. A new identity would dismiss and present again, and on iPad the
    /// second presentation is dropped while the first one is still animating out.
    var id: String { "admin" }

    var isCloud: Bool {
        if case .cloudSettings = self { return true }
        return false
    }
}

struct RootView: View {
    @EnvironmentObject private var settings: KioskSettings
    @EnvironmentObject private var guidedAccess: GuidedAccessMonitor
    @EnvironmentObject private var certificates: CertificateTrust
    @EnvironmentObject private var cloud: CloudLink
    @ObservedObject var pinStore: PinStore
    let factoryReset: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @State private var route: AdminRoute?

    var body: some View {
        Group {
            if settings.hasContent {
                // In dashboard mode the main page may be unset: the tiles are the pages.
                KioskScreen(url: settings.startURL ?? URL(string: "about:blank")!, paused: route != nil,
                            openAdmin: openAdmin)
            } else {
                SetupView(pinStore: pinStore, onQrApplied: { route = .welcome },
                          openCloud: { route = .cloudSettings })
            }
        }
        .fullScreenCover(item: $route) { route in
            admin(route)
                .environmentObject(settings)
                .environmentObject(guidedAccess)
                .environmentObject(certificates)
                .environmentObject(cloud)
                .persistentSystemOverlays(.hidden)
        }
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            applyBrightness()
            OrientationLock.apply(settings.screenOrientation)
            requirePINIfMissing()
            cloud.kioskMode = { [guidedAccess] in guidedAccess.isEnabled }
            cloud.settings = settings
            cloud.setPIN = { [pinStore] pin in
                pinStore.setPIN(pin)
                pinStore.endAuthorization()
            }
            cloud.start()
        }
        .onChange(of: settings.screenOrientation) { OrientationLock.apply($0) }
        .onChange(of: settings.hasContent) { _ in requirePINIfMissing() }
        // iOS restores the system brightness when the device is unlocked: apply it again.
        .onChange(of: scenePhase) { if $0 == .active { applyBrightness() } }
        // No heartbeat in the background (iOS suspends the app); one at once when it is back.
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                cloud.start()
                Task { await cloud.beat() }
            } else if phase == .background {
                cloud.stop()
            }
        }
        .onChange(of: settings.brightnessManagement) { _ in applyBrightness() }
        .onChange(of: settings.defaultBrightness) { _ in applyBrightness() }
    }

    @ViewBuilder
    private func admin(_ route: AdminRoute) -> some View {
        switch route {
        case .createPIN(let thenSettings):
            // Mandatory: there is no default PIN, so this screen cannot be dismissed.
            PinView(mode: .create, pinStore: pinStore, maxAttempts: settings.pinMaxAttempts,
                    onSuccess: { self.route = thenSettings ? .settings : .welcome }, onCancel: nil)
        case .welcome:
            WelcomeView(
                startKiosk: {
                    // From now on the gesture asks for the PIN, as explained on this screen.
                    pinStore.endAuthorization()
                    self.route = nil
                },
                openSettings: { self.route = .settings },
                enrollInCloud: { self.route = .cloudSettings }
            )
        case .unlock:
            PinView(mode: .unlock, pinStore: pinStore, maxAttempts: settings.pinMaxAttempts,
                    onSuccess: { self.route = .settings }, onCancel: { self.route = nil })
        case .settings, .cloudSettings:
            SettingsView(pinStore: pinStore, factoryReset: factoryReset, close: {
                pinStore.endAuthorization()
                self.route = nil
            }, startTab: route.isCloud ? .cloud : .general)
        }
    }

    /// The secret gesture: PIN (unless just entered), then settings.
    private func openAdmin() {
        // In a Guided Access session where the operator turned off "FreeKiosk Settings",
        // the gesture does nothing: ending the session (triple-click + passcode) comes first.
        guard route == nil, guidedAccess.adminAccessAllowed else { return }
        if !pinStore.hasPIN {
            route = .createPIN(thenSettings: true)
        } else {
            route = pinStore.isAuthorized ? .settings : .unlock
        }
    }

    private func requirePINIfMissing() {
        if settings.hasContent, !pinStore.hasPIN, route == nil {
            route = .createPIN(thenSettings: false)
        }
    }

    private func applyBrightness() {
        guard settings.brightnessManagement else { return }
        let screens = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }
        for screen in screens {
            screen.brightness = CGFloat(settings.defaultBrightness)
        }
    }
}
