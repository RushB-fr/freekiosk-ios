import SwiftUI

/// Colour palette, mirrored from the Android app (`freekiosk/src/theme/colors.ts`).
/// Keep names and values in sync with that file so both apps look like one product.
enum Colors {
    // Primary brand colors (FreeKiosk Cloud blue)
    static let primary = Color(hex: 0x2B7FFF)
    static let primaryLight = Color(hex: 0xE8F1FF)
    static let primaryDark = Color(hex: 0x1E63D6)

    // Secondary accent
    static let secondary = Color(hex: 0x22C55E)
    static let secondaryLight = Color(hex: 0xE7F9EF)
    static let secondaryDark = Color(hex: 0x15803D)

    // Status colors
    static let success = Color(hex: 0x22C55E)
    static let successLight = Color(hex: 0xE7F9EF)
    static let successDark = Color(hex: 0x15803D)

    static let warning = Color(hex: 0xF59E0B)
    static let warningLight = Color(hex: 0xFFF6E0)
    static let warningDark = Color(hex: 0xB45309)

    static let error = Color(hex: 0xEF4444)
    static let errorLight = Color(hex: 0xFEE2E2)
    static let errorDark = Color(hex: 0xB91C1C)

    static let info = Color(hex: 0x2B7FFF)
    static let infoLight = Color(hex: 0xE8F1FF)
    static let infoDark = Color(hex: 0x1E63D6)

    // Neutral colors (soft blue-tinted, echoing cloud light theme)
    static let background = Color(hex: 0xF3F6FF)
    static let surface = Color(hex: 0xFFFFFF)
    static let surfaceVariant = Color(hex: 0xF8FAFF)

    // Text colors (navy content, like cloud base-content)
    static let textPrimary = Color(hex: 0x1B2A4D)
    static let textSecondary = Color(hex: 0x5A6B8C)
    static let textHint = Color(hex: 0x8B99B5)
    static let textDisabled = Color(hex: 0xC2CBDD)
    static let textOnPrimary = Color(hex: 0xFFFFFF)

    // Border colors (blue-tinted, subtle)
    static let border = Color(hex: 0xE2E8F5)
    static let borderLight = Color(hex: 0xEEF2FB)
    static let divider = Color(hex: 0xE2E8F5)

    // Specific UI elements
    static let switchTrackOff = Color(hex: 0xC2CBDD)
    static let switchTrackOn = Color(hex: 0x9DC2FF)
    static let switchThumbOff = Color(hex: 0xFFFFFF)

    // Shadows
    static let shadow = Color(hex: 0x0D1730)

    // Tab specific
    static let tabActive = Color(hex: 0x2B7FFF)
    static let tabInactive = Color(hex: 0x8B99B5)
    static let tabIndicator = Color(hex: 0x2B7FFF)

    // Card backgrounds by type
    static let cardDefault = Color(hex: 0xFFFFFF)
    static let cardInfo = Color(hex: 0xE8F1FF)
    static let cardWarning = Color(hex: 0xFFF6E0)
    static let cardError = Color(hex: 0xFEE2E2)
    static let cardSuccess = Color(hex: 0xE7F9EF)
}

extension Color {
    /// Builds an opaque sRGB colour from a `0xRRGGBB` literal, as written in the Android theme.
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
