import XCTest
@testable import FreeKiosk

@MainActor
final class DashboardTests: XCTestCase {
    private var suites: [String] = []

    private func freshSettings() throws -> KioskSettings {
        let name = "DashboardTests-\(UUID().uuidString)"
        suites.append(name)
        return KioskSettings(defaults: try XCTUnwrap(UserDefaults(suiteName: name)))
    }

    override func tearDown() async throws {
        for name in suites { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
    }

    /// Expected colours computed with the Android `getColorForLabel` (dashboardColors.ts) in Node.
    func testLabelColourMatchesAndroid() {
        XCTAssertEqual(Dashboard.colorForLabel("Home Assistant"), "#FB8C00")
        XCTAssertEqual(Dashboard.colorForLabel("Cuisine"), "#D81B60")
        XCTAssertEqual(Dashboard.colorForLabel("Météo 🌤"), "#D81B60")
        XCTAssertEqual(Dashboard.colorForLabel("A very long label for a tile that overflows 32 bits many times over"),
                       "#3949AB")
        XCTAssertEqual(Dashboard.colorForLabel("Z"), "#5E35B1")
        XCTAssertEqual(Dashboard.colorForLabel(""), "#E53935")
    }

    func testChosenColourMustBeAValidHex() {
        XCTAssertEqual(Dashboard.validHex("#1E88E5"), "#1E88E5")
        XCTAssertNil(Dashboard.validHex("1E88E5"))
        XCTAssertNil(Dashboard.validHex("#1E88E"))
        XCTAssertNil(Dashboard.validHex("#GGGGGG"))
        XCTAssertNil(Dashboard.validHex(nil))
    }

    func testSwipeWrapsAroundTheTiles() {
        XCTAssertEqual(Dashboard.nextTileIndex(0, count: 3, swipeLeft: true), 1)
        XCTAssertEqual(Dashboard.nextTileIndex(2, count: 3, swipeLeft: true), 0)
        XCTAssertEqual(Dashboard.nextTileIndex(0, count: 3, swipeLeft: false), 2)
        XCTAssertEqual(Dashboard.nextTileIndex(0, count: 1, swipeLeft: true), 0, "nowhere to go")
        XCTAssertEqual(Dashboard.nextTileIndex(5, count: 3, swipeLeft: true), 5, "unknown tile")
    }

    /// Tiles as the Android app stores them, with optional fields missing and an extra one.
    func testDecodesAndroidTiles() throws {
        let json = """
        [{"id":"1732000000000","label":"Cuisine","url":"https://ha.local/cuisine","iconMode":"letter","order":1},
         {"id":"1732000000001","label":"Salon","url":"http://ha.local/salon","iconMode":"image",
          "iconValue":"https://ha.local/salon.png","iconColor":"#43A047","order":0,"futureField":true}]
        """
        let tiles = try JSONDecoder().decode([DashboardTile].self, from: Data(json.utf8))
        XCTAssertEqual(Dashboard.ordered(tiles).map(\.label), ["Salon", "Cuisine"])
        XCTAssertEqual(tiles[1].iconValue, "https://ha.local/salon.png")
        XCTAssertEqual(tiles[1].iconColor, "#43A047")
        XCTAssertNil(tiles[0].iconColor)
        XCTAssertEqual(tiles[0].pageURL?.absoluteString, "https://ha.local/cuisine")
    }

    func testSettingsPersistAndExportLikeAndroid() throws {
        let name = "DashboardTests-\(UUID().uuidString)"
        suites.append(name)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let settings = KioskSettings(defaults: defaults)
        settings.dashboardMode = true
        settings.dashboardTiles = [DashboardTile(id: "a", label: "A", url: "https://a.example", order: 0)]
        settings.dashboardIconSize = .large
        settings.dashboardNavAutoHideSeconds = 99

        let reloaded = KioskSettings(defaults: defaults)
        XCTAssertTrue(reloaded.dashboardMode)
        XCTAssertEqual(reloaded.dashboardTiles.map(\.id), ["a"])
        XCTAssertEqual(reloaded.dashboardIconSize, .large)
        XCTAssertEqual(reloaded.dashboardNavAutoHideSeconds, 30, "clamped to 1-30 like Android")
        XCTAssertTrue(reloaded.hasContent, "the dashboard is shown without a main page")

        let general = try XCTUnwrap(reloaded.exportConfig()["general"] as? [String: Any])
        XCTAssertEqual(general["dashboardMode"] as? Bool, true)
        XCTAssertEqual(general["dashboardIconSize"] as? String, "large")
        XCTAssertEqual((general["dashboardTiles"] as? [[String: Any]])?.first?["url"] as? String, "https://a.example")
        XCTAssertEqual((general["dashboardNavAutoHide"] as? [String: Any])?["seconds"] as? Int, 30)
    }

    func testDashboardDoesNotNeedAMainPage() throws {
        let settings = try freshSettings()
        var draft = SettingsDraft(settings)
        draft.url = ""
        XCTAssertFalse(draft.apply(to: settings), "a single page needs its URL")
        draft.dashboardMode = true
        draft.dashboardTiles = [DashboardTile(id: "b", label: "B", url: "https://b.example", order: 5),
                                DashboardTile(id: "a", label: "A", url: "https://a.example", order: 9)]
        draft.dashboardStartTile = "gone"
        XCTAssertTrue(draft.apply(to: settings))
        XCTAssertTrue(settings.dashboardMode)
        XCTAssertNil(settings.startURL)
        XCTAssertEqual(settings.dashboardTiles.map(\.order), [0, 1], "renumbered in list order")
        XCTAssertEqual(settings.dashboardStartTile, "", "a start tile that no longer exists falls back to the grid")
    }

    /// The keys and text forms of an Android backup (`BackupService.ts`).
    func testImportsAndroidDashboardBackup() throws {
        let tiles = #"[{\"id\":\"t1\",\"label\":\"Salon\",\"url\":\"https://ha.local/salon\",\"iconMode\":\"favicon\",\"order\":0}]"#
        let android = """
        {"version":"1.0","exportDate":"2026-11-30T10:00:00.000Z","appVersion":"2.1.0","settings":{
          "@kiosk_dashboard_mode_enabled":"true",
          "@kiosk_dashboard_tiles":"\(tiles)",
          "@kiosk_dashboard_icon_size":"xlarge",
          "@kiosk_dashboard_nav_auto_hide":"true",
          "@kiosk_dashboard_nav_auto_hide_seconds":"8",
          "@kiosk_dashboard_swipe_between_tiles":"true",
          "@kiosk_dashboard_start_tile":"t1",
          "@kiosk_dashboard_keep_tiles_loaded":"true"}}
        """
        let settings = try freshSettings()
        let result = try KioskBackup.import(Data(android.utf8), into: settings)
        XCTAssertEqual(result.applied, 7)
        XCTAssertEqual(result.ignored, 1, "keep tiles loaded is not supported on iOS")
        XCTAssertTrue(settings.dashboardMode)
        XCTAssertEqual(settings.dashboardTiles.first?.label, "Salon")
        XCTAssertEqual(settings.dashboardIconSize, .xlarge)
        XCTAssertTrue(settings.dashboardNavAutoHide)
        XCTAssertEqual(settings.dashboardNavAutoHideSeconds, 8)
        XCTAssertTrue(settings.dashboardSwipeBetweenTiles)
        XCTAssertEqual(settings.dashboardStartTile, "t1")

        let exported = try XCTUnwrap(JSONSerialization.jsonObject(with: KioskBackup.export(settings)) as? [String: Any])
        let values = try XCTUnwrap(exported["settings"] as? [String: String])
        XCTAssertEqual(values["@kiosk_dashboard_mode_enabled"], "true")
        XCTAssertEqual(values["@kiosk_dashboard_icon_size"], "xlarge")
        XCTAssertEqual(values["@kiosk_dashboard_start_tile"], "t1")
    }
}
