import SwiftUI

/// Filled brand button, as on the Android PIN and settings screens.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.button.font)
            .foregroundStyle(Typography.button.color)
            .padding(.vertical, Spacing.buttonPadding)
            .padding(.horizontal, 50)
            .frame(minWidth: 200)
            .background(
                RoundedRectangle(cornerRadius: Spacing.buttonRadius)
                    .fill(isEnabled ? Colors.primary : Colors.textDisabled)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

/// Text field with the brand border, as on the Android PIN screen. Red border on error.
struct InputFieldStyle: TextFieldStyle {
    var hasError = false

    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .font(.system(size: FontSizes.lg))
            .foregroundStyle(Colors.textPrimary)
            .padding(.horizontal, Spacing.inputPadding)
            .frame(height: Spacing.inputHeight)
            .background(
                RoundedRectangle(cornerRadius: Spacing.inputRadius)
                    .fill(Colors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Spacing.inputRadius)
                    .stroke(hasError ? Colors.error : Colors.primary, lineWidth: 2)
            )
    }
}

/// The FreeKiosk logo (blue tablet with an open padlock), same asset as the Android app.
/// The asset has a white background: shown as an app-icon tile, like the Android launcher icon.
struct BrandLogo: View {
    var size: CGFloat = 64

    var body: some View {
        Image("Logo")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .shadow(color: Colors.shadow.opacity(0.10), radius: size * 0.12, y: size * 0.04)
            .accessibilityLabel("FreeKiosk")
    }
}

/// Centres its content vertically, and scrolls when it does not fit (iPhone in landscape, keyboard
/// open): forms must never be cut off.
struct CenteredScrollView<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                content
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geometry.size.height)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }
}
