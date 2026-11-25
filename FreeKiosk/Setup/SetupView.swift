import SwiftUI

/// First-launch screen: asks for the page to display.
/// Layout follows the Android PIN screen (`PinInput.tsx`): centred title, subtitle, input, button.
struct SetupView: View {
    @EnvironmentObject private var settings: KioskSettings
    @State private var urlText = ""
    @State private var showsError = false
    /// Compact height (iPhone in landscape): no logo, the form needs the room.
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        ZStack {
            Colors.background.ignoresSafeArea()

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
            }
            .padding(Spacing.screenVertical)
            .frame(maxWidth: 480)
            }
        }
    }

    private func start() {
        showsError = !settings.setURL(urlText)
    }
}
