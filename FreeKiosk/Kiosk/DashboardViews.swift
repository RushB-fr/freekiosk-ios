import SwiftUI

/// The tile grid of the dashboard mode (Android `DashboardGrid.tsx`): one tile per page, in rows
/// that fill the width, on a dark background.
struct DashboardGrid: View {
    let tiles: [DashboardTile]
    let iconSize: DashboardIconSize
    let open: (DashboardTile) -> Void

    private static let gap: CGFloat = 16

    var body: some View {
        GeometryReader { geometry in
            let metrics = iconSize.metrics
            let columns = max(1, Int((geometry.size.width - Self.gap) / (metrics.tileWidth + Self.gap)))
            ScrollView {
                if tiles.isEmpty {
                    Text("Configure your first tile in the Dashboard tab.")
                        .font(.system(size: 16))
                        .foregroundStyle(.white.opacity(0.6))
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 60)
                        .padding(.horizontal, Self.gap)
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(metrics.tileWidth), spacing: Self.gap,
                                                                 alignment: .top), count: columns),
                              alignment: .leading, spacing: Self.gap) {
                        ForEach(tiles) { tile in
                            Button { open(tile) } label: {
                                TileView(tile: tile, metrics: metrics)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(Self.gap)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .background(Color.black.opacity(0.95).ignoresSafeArea())
    }
}

private struct TileView: View {
    let tile: DashboardTile
    let metrics: DashboardIconSize.Metrics

    var body: some View {
        VStack(spacing: 6) {
            TileIcon(tile: tile, size: metrics.icon, letterSize: metrics.letter)
            Text(tile.label)
                .font(.system(size: metrics.label))
                .lineSpacing(metrics.label * 0.35)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .frame(width: metrics.tileWidth)
        .contentShape(Rectangle())
        // VoiceOver reads the label once, not the letter of the icon first.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: tile.label))
    }
}

/// The tile icon: the site's icon, an image, or the first letter on a coloured circle.
struct TileIcon: View {
    let tile: DashboardTile
    let size: CGFloat
    let letterSize: CGFloat

    var body: some View {
        if let url = imageURL {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                        .frame(width: size, height: size)
                        .background(tile.iconColor == nil ? Color.white.opacity(0.1) : tile.color)
                        .clipShape(Circle())
                } else if phase.error != nil {
                    letter
                } else {
                    Circle().fill(Color.white.opacity(0.1)).frame(width: size, height: size)
                }
            }
        } else {
            letter
        }
    }

    /// Android asks Google's favicon service; the iOS app asks the site itself, which also works for
    /// a server on the local network and does not tell a third party which pages the kiosk shows.
    private var imageURL: URL? {
        switch tile.iconMode {
        case .favicon:
            guard let page = tile.pageURL, var components = URLComponents(url: page, resolvingAgainstBaseURL: false)
            else { return nil }
            components.path = "/favicon.ico"
            components.query = nil
            components.fragment = nil
            return components.url
        case .image:
            return tile.iconValue.flatMap(KioskSettings.normalizedURL)
        case .letter:
            return nil
        }
    }

    private var letter: some View {
        Text(tile.label.first.map { String($0).uppercased() } ?? "?")
            .font(.system(size: letterSize, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(tile.color))
    }
}

/// Navigation bar of the dashboard mode (Android `StatusBar` line 2): back, forward, reload, the
/// tile grid, and the page title.
struct DashboardNavBar: View {
    let onTilePage: Bool
    let canGoBack: Bool
    let canGoForward: Bool
    let title: String
    let back: () -> Void
    let forward: () -> Void
    let reload: () -> Void
    let home: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            button("arrow.left", label: "Back", id: "dashboardBack", enabled: onTilePage && canGoBack, action: back)
            button("arrow.right", label: "Forward", id: "dashboardForward", enabled: onTilePage && canGoForward,
                   action: forward)
            if onTilePage {
                button("arrow.clockwise", label: "Reload", id: "dashboardReload", enabled: true, action: reload)
            }
            button("house.fill", label: "Tile grid", id: "dashboardHome", enabled: onTilePage, action: home)
            Text(onTilePage && !title.isEmpty ? title : "Dashboard")
                .font(.system(size: 14))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.leading, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .frame(height: 40)
        .background(Color.black.opacity(0.88))
    }

    private func button(_ icon: String, label: LocalizedStringKey, id: String, enabled: Bool,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.white)
                .opacity(enabled ? 1 : 0.3)
                .frame(width: 40, height: 40)
        }
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}
