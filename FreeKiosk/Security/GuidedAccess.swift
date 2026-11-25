import SwiftUI
import UIKit

/// Guided Access state, shared with the whole app (it becomes `app.kiosk_mode` in the heartbeat).
///
/// On an unsupervised iPad the app cannot start Guided Access: the person on site does it
/// (triple-click). The app reads the state, shows it, and adds its own option to the Guided Access
/// Options sheet: whether the secret gesture may open the settings during a session.
@MainActor
final class GuidedAccessMonitor: ObservableObject {
    /// Our custom restriction, listed in the Guided Access Options sheet.
    nonisolated static let settingsRestriction = "com.freekiosk.ios.restriction.settings-access"

    @Published private(set) var isEnabled = UIAccessibility.isGuidedAccessEnabled
    @Published private(set) var settingsAccessAllowed = true

    private var observers: [NSObjectProtocol] = []

    init() {
        refresh()
        let center = NotificationCenter.default
        for name in [UIAccessibility.guidedAccessStatusDidChangeNotification, Self.restrictionDidChange] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
    }

    func refresh() {
        isEnabled = UIAccessibility.isGuidedAccessEnabled
        settingsAccessAllowed = UIAccessibility.guidedAccessRestrictionState(forIdentifier: Self.settingsRestriction) != .deny
    }

    /// Whether the secret gesture may open the admin access. Outside Guided Access it always may;
    /// in a session, unless the operator turned off "FreeKiosk Settings" in the Options sheet.
    nonisolated static func adminAccessAllowed(guidedAccessOn: Bool, settingsAccessAllowed: Bool) -> Bool {
        !guidedAccessOn || settingsAccessAllowed
    }

    var adminAccessAllowed: Bool {
        Self.adminAccessAllowed(guidedAccessOn: isEnabled, settingsAccessAllowed: settingsAccessAllowed)
    }

    nonisolated static let restrictionDidChange = Notification.Name("FreeKioskGuidedAccessRestrictionDidChange")
}

/// App delegate: only here because iOS asks the application delegate for custom Guided Access
/// restrictions (`UIGuidedAccessRestrictionDelegate`).
final class AppDelegate: NSObject, UIApplicationDelegate, UIGuidedAccessRestrictionDelegate {
    var guidedAccessRestrictionIdentifiers: [String]? {
        [GuidedAccessMonitor.settingsRestriction]
    }

    func textForGuidedAccessRestriction(withIdentifier restrictionIdentifier: String) -> String? {
        String(localized: "FreeKiosk Settings")
    }

    func detailTextForGuidedAccessRestriction(withIdentifier restrictionIdentifier: String) -> String? {
        String(localized: "Allow the secret tap gesture and PIN to open the kiosk settings")
    }

    func guidedAccessRestriction(
        withIdentifier restrictionIdentifier: String,
        didChange newRestrictionState: UIAccessibility.GuidedAccessRestrictionState
    ) {
        NotificationCenter.default.post(name: GuidedAccessMonitor.restrictionDidChange, object: nil)
    }
}

/// Step-by-step setup of Guided Access, shown in the Security tab.
struct GuidedAccessGuide: View {
    static let steps: [(title: LocalizedStringResource, detail: LocalizedStringResource)] = [
        ("Turn on Guided Access",
         "Settings > Accessibility > Guided Access, then turn Guided Access on."),
        ("Set a passcode",
         "In the same screen, Passcode Settings > Set Guided Access Passcode. Only this passcode ends the session: keep it with the FreeKiosk PIN."),
        ("Keep the screen on",
         "Still in Guided Access settings, set Display Auto-Lock to the longest value offered (Never if available)."),
        ("Start the session",
         "Open FreeKiosk, then triple-click the side button (or the Home button)."),
        ("Lock the buttons",
         "In Options, turn off Side Button and Volume Buttons, keep Touch on, check FreeKiosk Settings, then tap Start."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: Spacing.md) {
                    Text("\(index + 1)")
                        .font(.system(size: FontSizes.md, weight: .bold))
                        .foregroundStyle(Colors.textOnPrimary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Colors.primary))
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(step.title).textStyle(Typography.labelSmall)
                        Text(step.detail).textStyle(Typography.hint)
                    }
                }
            }
            Text("To end the session: triple-click, then enter the Guided Access passcode.")
                .textStyle(Typography.hint)
                .padding(.top, Spacing.xs)
        }
    }
}
