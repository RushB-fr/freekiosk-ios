import SwiftUI

/// First-launch screen: asks for the page to display.
/// Layout follows the Android PIN screen (`PinInput.tsx`): centred title, subtitle, input, button.
struct SetupView: View {
    @EnvironmentObject private var settings: KioskSettings
    let pinStore: PinStore
    /// Called when a setup QR code that carries a PIN was applied: the PIN step is already done.
    let onQrApplied: () -> Void
    @State private var scanning = false
    @State private var qrError: String?
    @State private var scanned: SetupQr?
    @State private var saveFailed = false
    @State private var urlText = ""
    @State private var showsError = false
    /// Compact height (iPhone in landscape): no logo, the form needs the room.
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        ZStack {
            Colors.background.ignoresSafeArea()

            if let qr = scanned {
                SetupQrSummary(qr: qr, saveFailed: saveFailed, apply: { apply(qr) },
                               back: { scanned = nil; saveFailed = false })
            } else {
            CenteredScrollView {
            VStack(spacing: 0) {
                if verticalSizeClass != .compact {
                    BrandLogo(size: 96)
                        .padding(.bottom, Spacing.lg)
                }
                Text("FreeKiosk")
                    .textStyle(Typography.title)
                    .padding(.bottom, Spacing.sm)
                Text("Enter the address of the page to display.")
                    .textStyle(Typography.bodyLarge)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, Spacing.xxxl)

                TextField("https://example.com", text: $urlText)
                    .textFieldStyle(InputFieldStyle(hasError: showsError))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit(start)
                    .onChange(of: urlText) { _ in showsError = false }

                Text("Enter a valid http or https address.")
                    .textStyle(TextStyle(size: FontSizes.md, weight: .semibold, color: Colors.error))
                    .padding(.top, Spacing.sm)
                    .opacity(showsError ? 1 : 0)
                    .accessibilityHidden(!showsError)

                Button("Start", action: start)
                    .buttonStyle(.primary)
                    .disabled(urlText.trimmingCharacters(in: .whitespaces).isEmpty)
                    .padding(.top, Spacing.lg)

                if EnrollmentScanner.isAvailable {
                    Button("Scan a setup QR code") {
                        qrError = nil
                        scanning = true
                    }
                    .buttonStyle(.plain)
                    .textStyle(TextStyle(size: FontSizes.lg, weight: .semibold, color: Colors.primary))
                    .padding(.top, Spacing.xl)
                }
                if let qrError {
                    Text(verbatim: qrError)
                        .textStyle(TextStyle(size: FontSizes.md, weight: .semibold, color: Colors.error))
                        .multilineTextAlignment(.center)
                        .padding(.top, Spacing.sm)
                }
            }
            .padding(Spacing.screenVertical)
            .frame(maxWidth: 480)
            }
            }
        }
        .fullScreenCover(isPresented: $scanning) {
            SetupQrScanner(found: { raw in
                scanning = false
                switch SetupQr.parse(raw) {
                case .success(let qr): scanned = qr
                case .failure(let failure): qrError = failure.message
                }
            }, cancel: { scanning = false })
        }
    }

    /// Saves what the code sets. The page goes last: it is what leaves this screen.
    private func apply(_ qr: SetupQr) {
        if let pin = qr.pin {
            guard pinStore.setPIN(pin) else { saveFailed = true; return }
            pinStore.endAuthorization()
        }
        if let orientation = qr.orientation { settings.screenOrientation = orientation }
        if let brightness = qr.brightness {
            settings.defaultBrightness = Double(brightness) / 100
            settings.brightnessManagement = true
        }
        settings.setURL(qr.url.absoluteString)
        if qr.pin != nil { onQrApplied() }
    }

    private func start() {
        showsError = !settings.setURL(urlText)
    }
}
