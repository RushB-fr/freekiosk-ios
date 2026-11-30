import SwiftUI

/// A tile of the dashboard mode: a page opened from the tile grid. Same JSON as the Android app
/// (`src/types/dashboard.ts`), so tiles travel through backups and the cloud config unchanged.
struct DashboardTile: Codable, Equatable, Identifiable {
    enum IconMode: String, Codable, CaseIterable {
        /// The site's own icon (`/favicon.ico`), the letter when it has none.
        case favicon
        /// An image address (`iconValue`).
        case image
        /// The first letter of the label on a coloured circle.
        case letter
    }

    var id: String
    var label: String
    var url: String
    var iconMode: IconMode
    var iconValue: String?
    /// `#RRGGBB`; nil or invalid means the colour derived from the label.
    var iconColor: String?
    var order: Int

    init(id: String = String(Int(Date().timeIntervalSince1970 * 1000)), label: String, url: String,
         iconMode: IconMode = .favicon, iconValue: String? = nil, iconColor: String? = nil, order: Int) {
        self.id = id
        self.label = label
        self.url = url
        self.iconMode = iconMode
        self.iconValue = iconValue
        self.iconColor = iconColor
        self.order = order
    }

    // Lenient decoding: a tile written by another app version keeps working with missing fields.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id))
            ?? (try? c.decode(Int.self, forKey: .id)).map(String.init) ?? UUID().uuidString
        label = (try? c.decode(String.self, forKey: .label)) ?? ""
        url = (try? c.decode(String.self, forKey: .url)) ?? ""
        iconMode = (try? c.decode(IconMode.self, forKey: .iconMode)) ?? .letter
        iconValue = try? c.decode(String.self, forKey: .iconValue)
        iconColor = try? c.decode(String.self, forKey: .iconColor)
        order = (try? c.decode(Int.self, forKey: .order)) ?? 0
    }

    var pageURL: URL? { KioskSettings.normalizedURL(url) }

    /// The chosen colour when valid, else the one derived from the label.
    var color: Color {
        let hex = Dashboard.validHex(iconColor) ?? Dashboard.colorForLabel(label)
        return Color(hex: UInt32(hex.dropFirst(), radix: 16) ?? 0)
    }
}

/// Tile icon size (`general.dashboardIconSize`), with the Android dimensions.
enum DashboardIconSize: String, CaseIterable {
    case small, medium, large, xlarge

    struct Metrics {
        let tileWidth, icon, letter, label: CGFloat
    }

    var metrics: Metrics {
        switch self {
        case .small: Metrics(tileWidth: 64, icon: 44, letter: 20, label: 11)
        case .medium: Metrics(tileWidth: 80, icon: 56, letter: 24, label: 12)
        case .large: Metrics(tileWidth: 112, icon: 80, letter: 34, label: 15)
        case .xlarge: Metrics(tileWidth: 160, icon: 120, letter: 50, label: 19)
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        case .xlarge: "Extra large"
        }
    }
}

enum Dashboard {
    /// The Android palette (`dashboardColors.ts`), in the same order: a label gets the same colour on both apps.
    static let palette = [
        "#E53935", "#D81B60", "#8E24AA", "#5E35B1", "#3949AB", "#1E88E5", "#039BE5", "#00ACC1", "#00897B",
        "#43A047", "#7CB342", "#C0CA33", "#FDD835", "#FFB300", "#FB8C00", "#F4511E", "#6D4C41", "#546E7A",
    ]

    /// Same hash as Android (djb2 with JavaScript's 32-bit integer arithmetic, on UTF-16 code units).
    static func colorForLabel(_ label: String) -> String {
        guard !label.isEmpty else { return palette[0] }
        var hash: Int32 = 5381
        for unit in label.utf16 {
            hash = Int32(truncatingIfNeeded: Int64(hash << 5) + Int64(hash) + Int64(unit))
        }
        return palette[Int(abs(Int64(hash)) % Int64(palette.count))]
    }

    static func validHex(_ value: String?) -> String? {
        guard let value, value.count == 7, value.first == "#",
              value.dropFirst().allSatisfy(\.isHexDigit) else { return nil }
        return value
    }

    /// Tiles in their display order.
    static func ordered(_ tiles: [DashboardTile]) -> [DashboardTile] {
        tiles.enumerated().sorted { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }.map(\.element)
    }

    /// Tile after a sideways swipe: left is the next tile, right the previous one, wrapping around.
    static func nextTileIndex(_ current: Int, count: Int, swipeLeft: Bool) -> Int {
        guard count >= 2, current >= 0, current < count else { return current }
        return (current + (swipeLeft ? 1 : -1) + count) % count
    }

    /// Seconds the auto-hidden navigation bar stays up: 1 to 30, 4 by default.
    static let navAutoHideRange = 1...30
}
