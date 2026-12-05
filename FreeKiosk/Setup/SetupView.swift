import SwiftUI

/// First-launch screen: asks for the page to display.
/// Layout follows the Android PIN screen (`PinInput.tsx`): centred title, subtitle, input, button.
struct SetupView: View {
    @EnvironmentObject private var settings: KioskSettings
    @EnvironmentObject private var cloud: CloudLink
    @EnvironmentObject private var certificates: CertificateTrust
    let pinStore: PinStore
    /// Called when a setup QR code that carries a PIN was applied: the PIN step is already done.
    let onQrApplied: () -> Void
    @State private var scanning = false
    @State private var qrError: String?
    @State private var scanned: SetupQr?
    @State private var saveFailed = false
    /// A Cloud enrollment code was scanned: asked to confirm before enrolling.
    @State private var enrollment: EnrollmentCode?
    @State private var enrolling = false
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

                if EnrollmentScanner.isAvailable || Self.testPayload != nil {
                    Button("Scan QR Code") {
                        qrError = nil
                        // UI tests have no camera: they hand over the text a scan would have read.
                        if let payload = Self.testPayload { handle(payload) } else { scanning = true }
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
        .alert("Enroll in Cloud Management", isPresented: Binding(get: { enrollment != nil }, set: { if !$0 { enrollment = nil } })) {
            Button("Cancel", role: .cancel) {}
            Button("Enroll") { enroll() }
        } message: {
            Text("This device will be enrolled in \(enrollment?.server ?? CloudLink.defaultServer) and configured from there.\n\nContinue?")
        }
        .fullScreenCover(isPresented: $scanning) {
            SetupQrScanner(found: { raw in
                scanning = false
                handle(raw)
            }, cancel: { scanning = false })
        }
    }

    /// The text of a scanned code: checked, then shown for confirmation. Nothing is saved yet.
    private func handle(_ raw: String) {
        switch SetupQr.parse(raw) {
        case .success(let qr): scanned = qr
        case .failure(.notQr):
            // Not a setup code: a Cloud enrollment code works here too (token, url|token, JSON).
            if let code = EnrollmentCode(raw), code.isPlausible { enrollment = code }
            else { qrError = SetupQr.Failure.notQr.message }
        case .failure(let failure): qrError = failure.message
        }
    }

    /// Enrolling erases the local settings and the Cloud configures the device (as in the settings).
    private func enroll() {
        guard let code = enrollment, !enrolling else { return }
        enrolling = true
        qrError = nil
        Task {
            qrError = await cloud.enroll(server: code.server ?? CloudLink.defaultServer, token: code.token)
            enrolling = false
        }
    }

    /// The text a scan returns in UI tests (`-uiTestingSetupQr qr:<text>`); debug builds only.
    /// The `qr:` prefix keeps the system from reading a JSON argument as a property list.
    private static var testPayload: String? {
        #if DEBUG
        UserDefaults.standard.string(forKey: "uiTestingSetupQr").map { String($0.dropFirst(3)) }
        #else
        nil
        #endif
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
        qr.settings.apply(to: settings, certificates: certificates)
        settings.setURL(qr.url.absoluteString)
        if qr.pin != nil { onQrApplied() }
    }

    private func start() {
        showsError = !settings.setURL(urlText)
    }
}
