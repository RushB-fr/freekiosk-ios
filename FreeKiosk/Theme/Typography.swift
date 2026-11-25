import SwiftUI

/// Type scale, mirrored from the Android app (`freekiosk/src/theme/typography.ts`).
/// Both apps use the platform system font at the same sizes and weights.
enum FontSizes {
    static let xs: CGFloat = 10
    static let sm: CGFloat = 12
    static let md: CGFloat = 14
    static let lg: CGFloat = 16
    static let xl: CGFloat = 18
    static let xxl: CGFloat = 20
    static let xxxl: CGFloat = 24
    static let title: CGFloat = 28
}

/// A text style: font plus default colour, like an Android `Typography` entry.
struct TextStyle {
    let size: CGFloat
    let weight: Font.Weight
    let color: Color
    var tracking: CGFloat = 0
    var uppercase = false
    var monospaced = false

    var font: Font {
        .system(size: size, weight: weight, design: monospaced ? .monospaced : .default)
    }
}

enum Typography {
    // Titles
    static let title = TextStyle(size: FontSizes.title, weight: .bold, color: Colors.textPrimary)

    // Section headers
    static let sectionTitle = TextStyle(size: FontSizes.xl, weight: .semibold, color: Colors.textPrimary)

    // Labels
    static let label = TextStyle(size: FontSizes.lg, weight: .semibold, color: Colors.textPrimary)
    static let labelSmall = TextStyle(size: FontSizes.md, weight: .semibold, color: Colors.textPrimary)

    // Body text
    static let body = TextStyle(size: FontSizes.md, weight: .regular, color: Colors.textSecondary)
    static let bodyLarge = TextStyle(size: FontSizes.lg, weight: .regular, color: Colors.textSecondary)

    // Hints and captions
    static let hint = TextStyle(size: FontSizes.sm, weight: .regular, color: Colors.textHint)
    static let caption = TextStyle(size: FontSizes.xs, weight: .regular, color: Colors.textHint)

    // Buttons
    static let button = TextStyle(size: FontSizes.xl, weight: .bold, color: Colors.textOnPrimary)
    static let buttonSmall = TextStyle(size: FontSizes.md, weight: .semibold, color: Colors.textOnPrimary)

    // Tab labels
    static let tab = TextStyle(size: FontSizes.sm, weight: .medium, color: Colors.tabInactive,
                               tracking: 0.5, uppercase: true)

    // Values (sliders, etc.)
    static let value = TextStyle(size: FontSizes.xxl, weight: .bold, color: Colors.primary)

    // Monospace for codes/fingerprints
    static let mono = TextStyle(size: FontSizes.sm, weight: .regular, color: Colors.textSecondary,
                                monospaced: true)
}

extension View {
    /// Applies a theme text style (font, colour, tracking) to this view's text.
    func textStyle(_ style: TextStyle) -> some View {
        font(style.font)
            .foregroundStyle(style.color)
            .tracking(style.tracking)
            .textCase(style.uppercase ? .uppercase : nil)
    }
}
