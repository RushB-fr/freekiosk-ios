import Foundation

/// Configuration backup and restore in the Android app's file format (`BackupService.ts`):
/// `{ version, exportDate, appVersion, settings }`, where `settings` holds the Android storage keys
/// (`@kiosk_url`...) with text values. A backup from either app imports into the other; keys this app
/// does not support are ignored. The PIN is never exported nor imported, as on Android.
enum KioskBackup {
    static let formatVersion = "1.0"

    struct File: Codable {
        var version: String
        var exportDate: String
        var appVersion: String
        /// Not in the Android format: tells which app wrote the file.
        var platform: String?
        var settings: [String: String]
    }

    struct ImportResult: Equatable {
        var applied: Int
        var ignored: Int
        /// The file held a PIN: it was not imported, the current PIN stays.
        var hadPIN: Bool
    }

    enum ImportError: Error, Equatable {
        case invalidFile
    }

    /// Android storage key ↔ setting, with the text form Android stores.
    @MainActor
    private struct Field {
        let key: String
        let read: (KioskSettings) -> String?
        let write: (KioskSettings, String) -> Bool
    }

    @MainActor
    private static func bool(_ key: String, _ path: ReferenceWritableKeyPath<KioskSettings, Bool>) -> Field {
        Field(key: key, read: { $0[keyPath: path] ? "true" : "false" }, write: { settings, text in
            switch text.lowercased() {
            case "true", "1", "yes": settings[keyPath: path] = true
            case "false", "0", "no": settings[keyPath: path] = false
            default: return false
            }
            return true
        })
    }

    @MainActor
    private static func int(_ key: String, _ path: ReferenceWritableKeyPath<KioskSettings, Int>) -> Field {
        Field(key: key, read: { String($0[keyPath: path]) }, write: { settings, text in
            guard let value = Double(text.trimmingCharacters(in: .whitespaces)) else { return false }
            settings[keyPath: path] = Int(value)
            return true
        })
    }

    @MainActor
    private static func double(_ key: String, _ path: ReferenceWritableKeyPath<KioskSettings, Double>) -> Field {
        Field(key: key, read: { String($0[keyPath: path]) }, write: { settings, text in
            guard let value = Double(text.trimmingCharacters(in: .whitespaces)) else { return false }
            settings[keyPath: path] = value
            return true
        })
    }

    /// Android stores lists as JSON text (`["a","b"]`).
    @MainActor
    private static func stringList(_ key: String, _ path: ReferenceWritableKeyPath<KioskSettings, [String]>) -> Field {
        Field(key: key, read: { settings in
            (try? JSONSerialization.data(withJSONObject: settings[keyPath: path])).flatMap { String(data: $0, encoding: .utf8) }
        }, write: { settings, text in
            guard let list = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String] else { return false }
            settings[keyPath: path] = list
            return true
        })
    }

    @MainActor
    private static var fields: [Field] {
        [
            Field(key: "@kiosk_url", read: { $0.startURL?.absoluteString }, write: { $0.setURL($1) }),
            bool("@kiosk_auto_reload", \.autoReload),
            int("@kiosk_webview_zoom_level", \.zoomLevel),
            Field(key: "@kiosk_webview_zoom_mode", read: { $0.zoomMode.rawValue }, write: { settings, text in
                guard let mode = ZoomMode(rawValue: text) else { return false }
                settings.zoomMode = mode
                return true
            }),
            bool("@kiosk_disable_user_zoom", \.disableUserZoom),
            bool("@kiosk_disable_overscroll", \.disableOverscroll),
            Field(key: "@kiosk_custom_user_agent", read: { $0.customUserAgent },
                  write: { $0.customUserAgent = $1; return true }),
            bool("@brightness_management_enabled", \.brightnessManagement),
            double("@default_brightness", \.defaultBrightness),
            int("@kiosk_return_tap_count", \.returnTapCount),
            int("@kiosk_return_tap_timeout", \.returnTapTimeout),
            int("@kiosk_pin_max_attempts", \.pinMaxAttempts),
            bool("@kiosk_hide_error_url", \.hideErrorUrl),
            bool("@kiosk_always_load_from_network", \.alwaysLoadFromNetwork),
            bool("@kiosk_pull_to_refresh", \.pullToRefresh),
            bool("@kiosk_session_reset_button_enabled", \.sessionResetButtonEnabled),
            bool("@kiosk_webview_back_button_enabled", \.backButtonEnabled),
            double("@kiosk_webview_back_button_x_percent", \.backButtonX),
            double("@kiosk_webview_back_button_y_percent", \.backButtonY),
            bool("@kiosk_inactivity_return_enabled", \.inactivityEnabled),
            int("@kiosk_inactivity_return_delay", \.inactivityDelay),
            bool("@kiosk_inactivity_return_reset_on_nav", \.inactivityResetOnNav),
            bool("@kiosk_inactivity_return_clear_cache", \.inactivityClearCache),
            bool("@kiosk_inactivity_return_scroll_top", \.inactivityScrollTop),
            bool("@kiosk_url_rotation_enabled", \.rotationEnabled),
            stringList("@kiosk_url_rotation_list", \.rotationList),
            int("@kiosk_url_rotation_interval", \.rotationInterval),
            bool("@kiosk_url_rotation_pause_on_touch", \.rotationPauseOnTouch),
            int("@kiosk_url_rotation_resume_delay", \.rotationResumeDelay),
            bool("@kiosk_url_planner_enabled", \.plannerEnabled),
            Field(key: "@kiosk_url_planner_events", read: { settings in
                (try? JSONEncoder().encode(settings.plannerEvents)).flatMap { String(data: $0, encoding: .utf8) }
            }, write: { settings, text in
                guard let events = try? JSONDecoder().decode([ScheduledEvent].self, from: Data(text.utf8)) else { return false }
                settings.plannerEvents = events
                return true
            }),
            bool("@screensaver_enabled", \.screensaverEnabled),
            bool("@screensaver_inactivity_enabled", \.screensaverInactivityEnabled),
            int("@screensaver_inactivity_delay", \.screensaverInactivityDelay),
            double("@screensaver_brightness", \.screensaverBrightness),
            Field(key: "@screensaver_type", read: { $0.screensaverType.rawValue }, write: { settings, text in
                guard let type = ScreensaverType(rawValue: text) else { return false } // "video": not on iOS
                settings.screensaverType = type
                return true
            }),
            Field(key: "@screensaver_url", read: { $0.screensaverURL }, write: { $0.screensaverURL = $1; return true }),
            bool("@kiosk_url_filter_enabled", \.urlFilterEnabled),
            Field(key: "@kiosk_url_filter_mode", read: { $0.urlFilterMode.rawValue }, write: { settings, text in
                guard let mode = UrlFilter.Mode(rawValue: text) else { return false }
                settings.urlFilterMode = mode
                return true
            }),
            stringList("@kiosk_url_filter_list", \.urlFilterList),
            bool("@kiosk_url_filter_show_feedback", \.urlFilterShowFeedback),
            Field(key: "@kiosk_http_basic_auth_username", read: { $0.basicAuthUsername },
                  write: { $0.basicAuthUsername = $1; return true }),
            Field(key: "@kiosk_screen_orientation", read: { $0.screenOrientation.rawValue }, write: { settings, text in
                guard let orientation = ScreenOrientation(rawValue: text) else { return false }
                settings.screenOrientation = orientation
                return true
            }),
            bool("@kiosk_dashboard_mode_enabled", \.dashboardMode),
            Field(key: "@kiosk_dashboard_tiles", read: { settings in
                (try? JSONEncoder().encode(settings.dashboardTiles)).flatMap { String(data: $0, encoding: .utf8) }
            }, write: { settings, text in
                guard let tiles = try? JSONDecoder().decode([DashboardTile].self, from: Data(text.utf8)) else { return false }
                settings.dashboardTiles = tiles
                return true
            }),
            Field(key: "@kiosk_dashboard_icon_size", read: { $0.dashboardIconSize.rawValue }, write: { settings, text in
                guard let size = DashboardIconSize(rawValue: text) else { return false }
                settings.dashboardIconSize = size
                return true
            }),
            bool("@kiosk_dashboard_nav_auto_hide", \.dashboardNavAutoHide),
            int("@kiosk_dashboard_nav_auto_hide_seconds", \.dashboardNavAutoHideSeconds),
            bool("@kiosk_dashboard_swipe_between_tiles", \.dashboardSwipeBetweenTiles),
            Field(key: "@kiosk_dashboard_start_tile", read: { $0.dashboardStartTile },
                  write: { $0.dashboardStartTile = $1; return true }),
        ]
    }

    /// Android stores the PIN under this key; it is never written nor read here.
    static let pinKey = "@kiosk_pin"

    @MainActor
    static func export(_ settings: KioskSettings, date: Date = Date()) throws -> Data {
        var values: [String: String] = [:]
        for field in fields {
            if let value = field.read(settings) { values[field.key] = value }
        }
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        let file = File(version: formatVersion, exportDate: ISO8601DateFormatter().string(from: date),
                        appVersion: appVersion, platform: "ios", settings: values)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(file)
    }

    /// `freekiosk-backup-2026-11-25T18-30-00.json`, as on Android.
    static func fileName(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH-mm-ss"
        return "freekiosk-backup-\(formatter.string(from: date)).json"
    }

    /// Applies a backup from either app. Values Android stores as JSON text are accepted too.
    @MainActor
    static func `import`(_ data: Data, into settings: KioskSettings) throws -> ImportResult {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["version"] != nil,
              let raw = object["settings"] as? [String: Any]
        else { throw ImportError.invalidFile }

        let values = raw.compactMapValues { value -> String? in
            switch value {
            case let text as String: text
            case let number as NSNumber:
                CFGetTypeID(number) == CFBooleanGetTypeID() ? (number.boolValue ? "true" : "false") : number.stringValue
            default: nil
            }
        }
        var applied = 0
        var known: Set<String> = [pinKey]
        for field in fields {
            known.insert(field.key)
            guard let text = values[field.key], field.write(settings, text) else { continue }
            applied += 1
        }
        let ignored = raw.keys.filter { !known.contains($0) }.count
        return ImportResult(applied: applied, ignored: ignored, hadPIN: raw[pinKey] != nil)
    }
}
