import SwiftUI

/// PIN screen, laid out like the Android `PinInput.tsx`: centred title, large masked field with the
/// brand border, Validate button, attempts warning and lockout box.
///
/// `.create` asks for a new PIN twice (first setup and "Change PIN"). `.unlock` checks it.
struct PinView: View {
    enum Mode { case create, unlock }

    let mode: Mode
    @ObservedObject var pinStore: PinStore
    let maxAttempts: Int
    let onSuccess: () -> Void
    /// Nil when the screen cannot be dismissed (first setup: a PIN is mandatory).
    let onCancel: (() -> Void)?

    @State private var pin = ""
    @State private var firstEntry: String?
    @State private var message: LocalizedStringKey?
    @State private var lockedUntil: Date?
    @FocusState private var focused: Bool
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Compact height (iPhone in landscape): no logo, the form needs the room.
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var title: LocalizedStringKey {
        switch mode {
        case .unlock: "Enter PIN Code"
        case .create: firstEntry == nil ? "Choose a PIN Code" : "Confirm the PIN Code"
        }
    }

    private var subtitle: LocalizedStringKey {
        switch mode {
        case .unlock: "The settings are protected by the administrator PIN."
        case .create: "4 to 12 digits. It protects the kiosk settings: keep it somewhere safe."
        }
    }

    var body: some View {
        ZStack {
            Colors.background.ignoresSafeArea()
            CenteredScrollView {
            VStack(spacing: 0) {
                if let lockedUntil {
                    LockoutBox(until: lockedUntil) { self.lockedUntil = pinStore.lockedUntil }
                } else {
                    form
                }
                if let onCancel {
                    Button("Back to Kiosk", action: onCancel)
                        .font(Typography.label.font)
                        .foregroundStyle(Colors.primary)
                        .padding(.top, Spacing.xxl)
                }
            }
            .padding(Spacing.screenVertical)
            .frame(maxWidth: 420)
            }
        }
        // On iPad the keyboard never reaches the centred form: keep it still, so the Validate
        // button does not move under the finger while the keyboard animates.
        .ignoresSafeArea(.keyboard, edges: sizeClass == .regular ? .bottom : [])
        .onAppear {
            lockedUntil = mode == .unlock ? pinStore.lockedUntil : nil
            focused = true
        }
    }

    private var form: some View {
        VStack(spacing: 0) {
            if verticalSizeClass != .compact {
                BrandLogo(size: 64)
                    .padding(.bottom, Spacing.lg)
            }
            Text(title)
                .textStyle(TextStyle(size: FontSizes.xxxl, weight: .bold, color: Colors.textPrimary))
                .padding(.bottom, Spacing.md)
            Text(subtitle)
                .textStyle(Typography.body)
                .multilineTextAlignment(.center)
                .padding(.bottom, Spacing.xxxl)

            if let message {
                Text(message)
                    .font(.system(size: FontSizes.md, weight: .semibold))
                    .foregroundStyle(Colors.warningDark)
                    .multilineTextAlignment(.center)
                    .padding(Spacing.md)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: Spacing.inputRadius).fill(Colors.warningLight))
                    .overlay(RoundedRectangle(cornerRadius: Spacing.inputRadius).stroke(Colors.warning, lineWidth: 1))
                    .padding(.bottom, Spacing.xl)
            }

            SecureField("", text: $pin)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($focused)
                .accessibilityIdentifier("pinField")
                .font(.system(size: FontSizes.xxxl, weight: .regular))
                .tracking(10)
                .multilineTextAlignment(.center)
                .foregroundStyle(Colors.textPrimary)
                .frame(height: 60)
                .background(RoundedRectangle(cornerRadius: Spacing.inputRadius).fill(Colors.surface))
                .overlay(RoundedRectangle(cornerRadius: Spacing.inputRadius).stroke(Colors.primary, lineWidth: 2))
                .onChange(of: pin) { pin = String($0.filter(\.isNumber).prefix(PinStore.lengthRange.upperBound)) }
                .submitLabel(.done)
                .onSubmit { if pin.count >= PinStore.lengthRange.lowerBound { validate() } }
                .padding(.bottom, Spacing.xl)

            Button("Validate", action: validate)
                .buttonStyle(.primary)
                .accessibilityIdentifier("validatePIN")
                .disabled(pin.count < PinStore.lengthRange.lowerBound)
        }
    }

    private func validate() {
        switch mode {
        case .unlock:
            switch pinStore.verify(pin, maxAttempts: maxAttempts) {
            case .accepted:
                onSuccess()
            case .rejected(let remaining):
                message = remaining == 1
                    ? "Incorrect PIN. 1 attempt remaining"
                    : "Incorrect PIN. \(remaining) attempts remaining"
            case .lockedOut(let until):
                lockedUntil = until
            }
        case .create:
            guard PinStore.isValidFormat(pin) else {
                message = "The PIN must have 4 to 12 digits."
                break
            }
            if let firstEntry {
                if firstEntry == pin {
                    if pinStore.setPIN(pin) {
                        onSuccess()
                    } else {
                        self.firstEntry = nil
                        message = "The PIN could not be saved on this device. Try again."
                    }
                } else {
                    self.firstEntry = nil
                    message = "The two PINs differ. Choose the PIN again."
                }
            } else {
                firstEntry = pin
                message = nil
            }
        }
        pin = ""
    }
}

/// Red box with the remaining lockout time (Android `lockoutContainer`).
private struct LockoutBox: View {
    let until: Date
    let expired: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, Int(until.timeIntervalSince(context.date)))
            VStack(spacing: 0) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Colors.error)
                    .padding(.bottom, Spacing.xl)
                Text("Too Many Failed Attempts")
                    .textStyle(TextStyle(size: 22, weight: .bold, color: Colors.error))
                    .multilineTextAlignment(.center)
                    .padding(.bottom, Spacing.md)
                Text("The PIN screen is locked. Retry in:")
                    .textStyle(Typography.bodyLarge)
                    .padding(.bottom, Spacing.xl)
                Text(String(format: "%02d:%02d", remaining / 60, remaining % 60))
                    .textStyle(TextStyle(size: 32, weight: .bold, color: Colors.error, monospaced: true))
            }
            .padding(30)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: Spacing.inputRadius).fill(Colors.surface))
            .overlay(RoundedRectangle(cornerRadius: Spacing.inputRadius).stroke(Colors.error, lineWidth: 2))
            .onChange(of: remaining == 0) { if $0 { expired() } }
        }
    }
}
