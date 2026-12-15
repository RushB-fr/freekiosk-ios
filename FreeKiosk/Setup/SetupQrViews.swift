import SwiftUI

/// Full-screen camera for a setup QR code: the first code read is handed over as text.
struct SetupQrScanner: View {
    let found: (String) -> Void
    let cancel: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            QRCameraView(found: found)
                .ignoresSafeArea()
            VStack(spacing: Spacing.lg) {
                Text("Point the camera at a setup QR code (made on freekiosk.app/setup-qr/) or at a FreeKiosk Cloud enrollment QR code.")
                    .textStyle(TextStyle(size: FontSizes.md, weight: .semibold, color: .white))
                    .multilineTextAlignment(.center)
                    .padding(Spacing.md)
                    .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: Spacing.inputRadius))
                Button("Cancel", action: cancel)
                    .buttonStyle(.primary)
            }
            .padding(Spacing.xl)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

/// What a scanned code would apply, shown before anything is saved.
struct SetupQrSummary: View {
    let qr: SetupQr
    let saveFailed: Bool
    let apply: () -> Void
    let back: () -> Void

    private static func orientationLabel(_ o: ScreenOrientation) -> String {
        switch o {
        case .auto: String(localized: "Follow the device")
        case .portrait: String(localized: "Portrait")
        case .landscape: String(localized: "Landscape")
        case .reversePortrait: String(localized: "Portrait (upside down)")
        case .reverseLandscape: String(localized: "Landscape (reversed)")
        }
    }

    private static func onOff(_ value: Bool) -> String {
        value ? String(localized: "On") : String(localized: "Off")
    }

    /// "Label: value", the colon following the language (a space before it in French).
    private static func line(_ label: String, _ value: String) -> String {
        String(format: String(localized: "%@: %@"), label, value)
    }

    /// One line per version 2 setting the code carries, named as in the settings screen.
    private var settingsLines: [String] {
        let s = qr.settings
        var lines: [String] = []
        if let v = s.autoReload { lines.append(Self.line(String(localized: "Auto Reload"), Self.onOff(v))) }
        if let v = s.hideErrorUrl { lines.append(Self.line(String(localized: "Hide the URL on the error screen"), Self.onOff(v))) }
        if let v = s.alwaysLoadFromNetwork { lines.append(Self.line(String(localized: "Always Load from the Network"), Self.onOff(v))) }
        if let v = s.inactivityEnabled { lines.append(Self.line(String(localized: "Return to Start Page on Inactivity"), Self.onOff(v))) }
        if let v = s.inactivityDelay { lines.append(Self.line(String(localized: "Inactivity Delay"), "\(v) s")) }
        if let v = s.pullToRefresh { lines.append(Self.line(String(localized: "Pull Down to Refresh"), Self.onOff(v))) }
        if let v = s.disableOverscroll { lines.append(Self.line(String(localized: "Disable Overscroll Effect"), Self.onOff(v))) }
        if let v = s.zoomLevel { lines.append(Self.line(String(localized: "Zoom Level"), "\(v) %")) }
        if let v = s.zoomMode {
            lines.append(Self.line(String(localized: "Zoom Mode"), v == .fit ? String(localized: "Fit") : String(localized: "Standard")))
        }
        if let v = s.disableUserZoom { lines.append(Self.line(String(localized: "Disable User Zoom"), Self.onOff(v))) }
        if let v = s.returnTapCount { lines.append(Self.line(String(localized: "Taps to Open Settings"), "\(v)")) }
        if let v = s.returnTapTimeout { lines.append(Self.line(String(localized: "Time for the Taps"), "\(v) ms")) }
        if let v = s.pinMaxAttempts { lines.append(Self.line(String(localized: "Attempts Before Lockout"), "\(v)")) }
        if let v = s.acceptAllCertificates { lines.append(Self.line(String(localized: "Accept All Certificates"), Self.onOff(v))) }
        return lines
    }

    private var lines: [String] {
        var lines = [String(format: String(localized: "Page: %@"), qr.url.absoluteString)]
        if let o = qr.orientation {
            lines.append(String(format: String(localized: "Orientation: %@"), Self.orientationLabel(o)))
        }
        if let b = qr.brightness { lines.append(String(format: String(localized: "Brightness: %lld %%"), b)) }
        if qr.pin != nil { lines.append(String(localized: "PIN: included in the code")) }
        lines += settingsLines
        if let date = qr.expires {
            // ISO date of the local day, never a locale-formatted one.
            let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
            let day = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
            lines.append(String(format: String(localized: "Valid until %@"), day))
        }
        return lines
    }

    var body: some View {
        CenteredScrollView {
            VStack(spacing: Spacing.lg) {
                Text("Setup QR code").textStyle(Typography.title)
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(lines, id: \.self) { Text(verbatim: $0).textStyle(Typography.bodyLarge) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Spacing.lg)
                .background(Colors.surface, in: RoundedRectangle(cornerRadius: Spacing.inputRadius))

                if qr.carriesSecrets {
                    SettingsInfoBox(kind: .warning,
                                    text: "This code contains a PIN or an API key. Anyone who photographs it knows them: keep it out of sight.")
                }
                if qr.settings.acceptAllCertificates == true {
                    SettingsInfoBox(kind: .warning,
                                    text: "This code turns on Accept All Certificates: the device will accept any certificate, even the one of a fake site, without asking. Use it only on a network you control.")
                }
                if qr.pin == nil {
                    SettingsInfoBox(kind: .info, text: "This code has no PIN: you will choose one on this device.")
                }
                if !qr.unused.isEmpty {
                    SettingsInfoBox(kind: .info, text: LocalizedStringKey(
                        String(format: String(localized: "Not used on iPad and iPhone: %@."), qr.unused.joined(separator: ", "))))
                }
                if qr.brightness != nil {
                    SettingsInfoBox(kind: .info, text: "The brightness setting will be turned on.")
                }
                if saveFailed {
                    SettingsInfoBox(kind: .error, text: "The PIN could not be saved. Please try again.")
                }

                Button("Use this setup", action: apply).buttonStyle(.primary)
                Button("Cancel", action: back)
                    .buttonStyle(.plain)
                    .textStyle(TextStyle(size: FontSizes.lg, weight: .semibold, color: Colors.primary))
            }
            .padding(Spacing.screenVertical)
            .frame(maxWidth: 480)
        }
    }
}
