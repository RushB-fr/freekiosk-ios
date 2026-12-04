import SwiftUI
import UIKit

/// Shown once, right after the first setup (URL + PIN): explains how to get back to the settings,
/// lets the operator practise the secret gesture, and recommends Guided Access.
struct WelcomeView: View {
    @EnvironmentObject private var settings: KioskSettings
    let startKiosk: () -> Void
    let openSettings: () -> Void
    /// Opens the Cloud tab of the settings.
    let enrollInCloud: () -> Void
    @EnvironmentObject private var cloud: CloudLink

    @State private var showsGuide = false
    private let device = UIDevice.current.model // "iPhone" or "iPad"

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(Colors.success)
                    .padding(.bottom, Spacing.md)
                Text("Your Kiosk Is Ready")
                    .textStyle(Typography.title)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, Spacing.sm)
                Text("Visitors only see the page. Here is how you get back to the settings.")
                    .textStyle(Typography.bodyLarge)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, Spacing.xxl)

                SettingsSection(title: "Open the Settings", icon: "hand.tap.fill") {
                    Step(number: 1, title: "Tap \(settings.returnTapCount) times quickly",
                         detail: "At the same spot, anywhere on the page, within \(seconds) seconds.")
                    Step(number: 2, title: "Enter your PIN",
                         detail: "The settings open. Nothing changes for the page until you tap Save.")
                    TapPractice(count: settings.returnTapCount,
                                timeout: TimeInterval(settings.returnTapTimeout) / 1000)
                        .padding(.top, Spacing.sm)
                }

                SettingsSection(title: "If the Page Does Not Load", icon: "gearshape.fill") {
                    Text("An error screen shows a gear button in the bottom corner: tap it \(settings.returnTapCount) times to reach the settings.")
                        .textStyle(Typography.body)
                }

                SettingsSection(title: "Lock This \(device)", icon: "lock.fill") {
                    Text("Without Guided Access, a visitor can leave the app with a swipe from the bottom edge. Guided Access keeps the \(device) on FreeKiosk.")
                        .textStyle(Typography.body)
                    Button(showsGuide ? "Hide the Steps" : "Show Me How") {
                        withAnimation { showsGuide.toggle() }
                    }
                    .font(Typography.label.font)
                    .foregroundStyle(Colors.primary)
                    .padding(.top, Spacing.sm)
                    if showsGuide {
                        GuidedAccessGuide().padding(.top, Spacing.md)
                    }
                }

                if !cloud.isEnrolled {
                    SettingsSection(title: "Manage Several Devices", icon: "cloud.fill") {
                        Text("FreeKiosk Cloud lets you change settings and send commands to all your devices from one dashboard. It is optional: nothing is sent anywhere until you enroll.")
                            .textStyle(Typography.body)
                        HStack(spacing: Spacing.lg) {
                            Button("Enroll This Device", action: enrollInCloud)
                                .accessibilityIdentifier("welcomeEnrollCloud")
                            if let url = URL(string: "https://freekiosk.app/cloud/") {
                                Link("Learn More", destination: url)
                            }
                        }
                        .font(Typography.label.font)
                        .foregroundStyle(Colors.primary)
                        .padding(.top, Spacing.sm)
                    }
                }

                Button(action: startKiosk) {
                    Label("Start the Kiosk", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary)
                .padding(.top, Spacing.sm)
                Button("Open Settings First", action: openSettings)
                    .font(Typography.label.font)
                    .foregroundStyle(Colors.primary)
                    .padding(.vertical, Spacing.md)
            }
            .padding(.horizontal, Spacing.screenHorizontal)
            .padding(.vertical, Spacing.xxxl)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Colors.background.ignoresSafeArea())
    }

    private var seconds: String {
        (Double(settings.returnTapTimeout) / 1000).formatted(.number.precision(.fractionLength(0...1)))
    }
}

private struct Step: View {
    let number: Int
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.md) {
            Text("\(number)")
                .font(.system(size: FontSizes.md, weight: .bold))
                .foregroundStyle(Colors.textOnPrimary)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Colors.primary))
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(title).textStyle(Typography.label)
                Text(detail).textStyle(Typography.hint)
            }
        }
        .padding(.bottom, Spacing.md)
    }
}

/// A zone to try the gesture, with the same rules as the kiosk (`TapSequence`).
private struct TapPractice: View {
    let count: Int
    let timeout: TimeInterval

    @State private var sequence: TapSequence
    @State private var taps = 0
    @State private var succeeded = false
    @State private var resetTask: Task<Void, Never>?

    init(count: Int, timeout: TimeInterval) {
        self.count = count
        self.timeout = timeout
        _sequence = State(initialValue: TapSequence(count: count, timeout: timeout))
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Spacing.inputRadius)
                .fill(succeeded ? Colors.cardSuccess : Colors.cardInfo)
            RoundedRectangle(cornerRadius: Spacing.inputRadius)
                .strokeBorder(succeeded ? Colors.success : Colors.info, style: StrokeStyle(lineWidth: 1, dash: [6]))
            VStack(spacing: Spacing.sm) {
                Image(systemName: succeeded ? "checkmark.circle.fill" : "hand.tap")
                    .font(.system(size: 32))
                    .foregroundStyle(succeeded ? Colors.success : Colors.primary)
                Text(label)
                    .textStyle(TextStyle(size: FontSizes.lg, weight: .semibold,
                                         color: succeeded ? Colors.successDark : Colors.primaryDark))
                    .multilineTextAlignment(.center)
            }
            .padding(Spacing.lg)
        }
        .frame(height: 150)
        .contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .local) { register($0) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("tapPractice")
    }

    private var label: LocalizedStringKey {
        if succeeded { return "That's it! This opens the PIN screen on the kiosk." }
        if taps == 0 { return "Try it here: tap \(count) times" }
        return "\(taps) / \(count)"
    }

    private func register(_ point: CGPoint) {
        succeeded = false
        if sequence.register(point, at: ProcessInfo.processInfo.systemUptime) {
            taps = 0
            succeeded = true
            resetTask?.cancel()
        } else {
            taps = sequence.taps
            // Show the count going back to zero once the time allowed has passed.
            resetTask?.cancel()
            resetTask = Task {
                try? await Task.sleep(for: .seconds(timeout))
                if !Task.isCancelled { taps = 0 }
            }
        }
    }
}
