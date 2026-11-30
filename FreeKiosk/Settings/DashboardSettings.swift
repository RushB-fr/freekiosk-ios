import SwiftUI

/// Dashboard tab, as on Android (`DashboardTab.tsx`): icon size, tile pages, start tile, and the
/// tile list with its editor.
struct DashboardTab: View {
    @Binding var draft: SettingsDraft
    /// The tile in the editor: a new one (not in the list yet) or a copy of an existing one.
    @State private var editing: DashboardTile?
    @State private var deleting: DashboardTile?

    var body: some View {
        if !draft.dashboardMode {
            SettingsInfoBox(kind: .warning, text: "Enable Dashboard mode in General tab to configure tiles.")
                .padding(.bottom, Spacing.lg)
        } else {
            SettingsSection(title: "Dashboard Tiles", icon: "square.grid.2x2") {
                ForEach(Array(draft.dashboardTiles.enumerated()), id: \.element.id) { index, tile in
                    row(tile, index: index)
                    Divider()
                }
                if let editing {
                    TileEditor(tile: editing, isNew: !draft.dashboardTiles.contains { $0.id == editing.id },
                               save: save, cancel: { self.editing = nil })
                } else {
                    Button {
                        editing = DashboardTile(label: "", url: "", order: draft.dashboardTiles.count)
                    } label: {
                        Label("Add Tile", systemImage: "plus").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("addTile")
                    .padding(.top, Spacing.md)
                }
            }
            SettingsSection(title: "Icon Size", icon: "square.grid.3x3") {
                SettingsRadioGroup(options: DashboardIconSize.allCases.map { ($0, $0.title) },
                                   selection: $draft.dashboardIconSize)
            }
            SettingsSection(title: "Tile Pages", icon: "hand.draw") {
                SettingsSwitch(label: "Auto-hide navigation bar",
                               hint: "On a tile page, hide the navigation bar so the page fills the screen. Swipe down with two fingers to show it, and up to hide it again.",
                               isOn: $draft.dashboardNavAutoHide)
                if draft.dashboardNavAutoHide {
                    SettingsSlider(label: "Hide after (seconds)",
                                   hint: "How long the bar stays visible after it is shown or last touched.",
                                   range: 1...30, presets: [2, 4, 8, 15], format: { "\(Int($0)) s" },
                                   value: Binding(get: { Double(draft.dashboardNavAutoHideSeconds) },
                                                  set: { draft.dashboardNavAutoHideSeconds = Int($0) }))
                }
                SettingsSwitch(label: "Swipe between tiles",
                               hint: "On a tile page, swipe left with two fingers for the next tile and right for the previous one.",
                               isOn: $draft.dashboardSwipeBetweenTiles)
            }
            SettingsSection(title: "Start On", icon: "house") {
                SettingsRadioGroup(
                    hint: "What the kiosk shows when it starts or you return from Settings: the tile grid, or one of your tiles.",
                    options: [("", "Tile grid")] + draft.dashboardTiles.map { ($0.id, LocalizedStringKey($0.label)) },
                    selection: $draft.dashboardStartTile)
            }
        }
    }

    private func row(_ tile: DashboardTile, index: Int) -> some View {
        HStack(spacing: Spacing.sm) {
            VStack(spacing: 2) {
                iconButton("arrow.up", label: "Move up", enabled: index > 0) { move(index, by: -1) }
                iconButton("arrow.down", label: "Move down", enabled: index < draft.dashboardTiles.count - 1) {
                    move(index, by: 1)
                }
            }
            TileIcon(tile: tile, size: 36, letterSize: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: tile.label).textStyle(Typography.label).lineLimit(1)
                Text(verbatim: tile.url).textStyle(Typography.hint).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            iconButton("pencil", label: "Edit Tile", color: Colors.primary, enabled: editing == nil) { editing = tile }
            iconButton("trash", label: "Delete Tile", color: Colors.error, enabled: true) { deleting = tile }
        }
        .padding(.vertical, Spacing.xs)
        .alert("Delete Tile", isPresented: Binding(get: { deleting?.id == tile.id }, set: { if !$0 { deleting = nil } })) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { delete(tile) }
        } message: {
            Text("Remove \"\(tile.label)\"?")
        }
    }

    private func iconButton(_ icon: String, label: LocalizedStringKey, color: Color = Colors.textSecondary,
                            enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(color)
                .opacity(enabled ? 1 : 0.3)
                .frame(width: 32, height: 28)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private func move(_ index: Int, by offset: Int) {
        let target = index + offset
        guard draft.dashboardTiles.indices.contains(target) else { return }
        draft.dashboardTiles.swapAt(index, target)
    }

    private func delete(_ tile: DashboardTile) {
        draft.dashboardTiles.removeAll { $0.id == tile.id }
        if draft.dashboardStartTile == tile.id { draft.dashboardStartTile = "" }
        if editing?.id == tile.id { editing = nil }
    }

    private func save(_ tile: DashboardTile) {
        if let index = draft.dashboardTiles.firstIndex(where: { $0.id == tile.id }) {
            draft.dashboardTiles[index] = tile
        } else {
            draft.dashboardTiles.append(tile)
        }
        editing = nil
    }
}

/// New or edited tile: label, address, icon and colour, with a preview.
private struct TileEditor: View {
    @State var tile: DashboardTile
    let isNew: Bool
    let save: (DashboardTile) -> Void
    let cancel: () -> Void

    @State private var labelError: LocalizedStringKey?
    @State private var urlError: LocalizedStringKey?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(isNew ? "New Tile" : "Edit Tile")
                .textStyle(Typography.sectionTitle)
                .padding(.vertical, Spacing.md)
            SettingsInput(label: "Label", placeholder: "My Dashboard", error: labelError, text: $tile.label)
                .accessibilityIdentifier("tileLabel")
            SettingsInput(label: "URL", placeholder: "https://example.com", error: urlError, keyboard: .URL,
                          text: $tile.url)
                .accessibilityIdentifier("tileURL")
            SettingsModeSelector(label: "Icon Mode",
                                 options: [(.favicon, "Favicon", "globe"), (.image, "Image URL", "photo"),
                                           (.letter, "Letter", "textformat")],
                                 selection: $tile.iconMode)
            if tile.iconMode == .image {
                SettingsInput(label: "Image URL", placeholder: "https://example.com/icon.png", keyboard: .URL,
                              text: Binding(get: { tile.iconValue ?? "" }, set: { tile.iconValue = $0 }))
            }
            Text("Icon Color").textStyle(Typography.label).padding(.bottom, Spacing.sm)
            colors
            Text("Preview").textStyle(Typography.label).padding(.top, Spacing.md).padding(.bottom, Spacing.sm)
            HStack {
                Spacer()
                VStack(spacing: 6) {
                    TileIcon(tile: tile, size: 56, letterSize: 24)
                    Text(verbatim: tile.label.isEmpty ? "?" : tile.label)
                        .font(.system(size: 12)).foregroundStyle(.white).lineLimit(2)
                }
                .frame(width: 96)
                .padding(Spacing.md)
                .background(RoundedRectangle(cornerRadius: Spacing.inputRadius).fill(Color.black.opacity(0.95)))
                Spacer()
            }
            HStack(spacing: Spacing.sm) {
                Button("Cancel", action: cancel)
                    .font(Typography.label.font)
                    .foregroundStyle(Colors.primary)
                    .frame(maxWidth: .infinity, minHeight: Spacing.inputHeight)
                    .overlay(RoundedRectangle(cornerRadius: Spacing.inputRadius).stroke(Colors.primary, lineWidth: 1))
                Button(action: submit) {
                    Text(isNew ? "Add" : "Update").frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary)
                .accessibilityIdentifier("saveTile")
            }
            .padding(.top, Spacing.lg)
        }
        .padding(.top, Spacing.sm)
        .onChange(of: tile.label) { _ in labelError = nil }
        .onChange(of: tile.url) { _ in urlError = nil }
    }

    private var colors: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 36), spacing: Spacing.sm)], alignment: .leading,
                  spacing: Spacing.sm) {
            Button { tile.iconColor = nil } label: {
                Text("Auto")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Colors.textSecondary)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Colors.surfaceVariant))
                    .overlay(Circle().stroke(tile.iconColor == nil ? Colors.primary : Colors.border,
                                             lineWidth: tile.iconColor == nil ? 3 : 1))
            }
            .buttonStyle(.plain)
            ForEach(Dashboard.palette, id: \.self) { hex in
                let selected = tile.iconColor?.uppercased() == hex
                Button { tile.iconColor = hex } label: {
                    Circle()
                        .fill(Color(hex: UInt32(hex.dropFirst(), radix: 16) ?? 0))
                        .frame(width: 36, height: 36)
                        .overlay(Circle().stroke(Colors.textPrimary, lineWidth: selected ? 3 : 0))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: hex))
            }
        }
        .padding(.bottom, Spacing.sm)
    }

    private func submit() {
        let label = tile.label.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = tile.url.trimmingCharacters(in: .whitespacesAndNewlines)
        labelError = label.isEmpty ? "Please enter a label" : nil
        if raw.isEmpty {
            urlError = "Please enter a URL"
        } else if raw.contains("://"), !["http", "https"].contains(raw.components(separatedBy: "://")[0].lowercased()) {
            urlError = "This type of URL is not allowed. Use http:// or https://"
        } else if KioskSettings.normalizedURL(raw) == nil {
            urlError = "Please enter a valid URL"
        } else {
            urlError = nil
        }
        guard labelError == nil, urlError == nil, let url = KioskSettings.normalizedURL(raw) else { return }
        var saved = tile
        saved.label = label
        saved.url = url.absoluteString
        if saved.iconMode != .image { saved.iconValue = nil }
        save(saved)
    }
}
