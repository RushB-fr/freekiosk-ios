import CoreGraphics

/// Spacing and sizes, mirrored from the Android app (`freekiosk/src/theme/spacing.ts`).
/// Android density-independent pixels map one to one to iOS points.
enum Spacing {
    // Base unit
    static let unit: CGFloat = 4

    // Standard spacing
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24
    static let xxxl: CGFloat = 32

    // Screen padding
    static let screenHorizontal: CGFloat = 16
    static let screenVertical: CGFloat = 20

    // Section spacing
    static let sectionMargin: CGFloat = 16
    static let sectionPadding: CGFloat = 16

    // Card
    static let cardPadding: CGFloat = 16
    static let cardMargin: CGFloat = 12
    static let cardRadius: CGFloat = 16

    // Input
    static let inputHeight: CGFloat = 50
    static let inputPadding: CGFloat = 15
    static let inputRadius: CGFloat = 12

    // Button
    static let buttonPadding: CGFloat = 15
    static let buttonRadius: CGFloat = 12

    // Tab
    static let tabHeight: CGFloat = 48
    static let tabIndicatorHeight: CGFloat = 3

    // List items
    static let listItemPadding: CGFloat = 16
    static let listItemMinHeight: CGFloat = 56

    // Icons
    static let iconSize: CGFloat = 24
    static let iconSizeSm: CGFloat = 20
    static let iconSizeLg: CGFloat = 28
}
