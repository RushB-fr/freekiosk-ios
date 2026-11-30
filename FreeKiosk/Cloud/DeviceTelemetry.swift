import Foundation
import UIKit

/// What the device reports to the cloud about itself (enrollment `device_info`, heartbeat
/// `system`, `battery`, `network`, `display`). Only what iOS lets an app read: no Wi-Fi name
/// (it needs an entitlement and the location permission), no signal strength, no Android ID.
@MainActor
enum DeviceTelemetry {
    /// What the iOS app can do from the cloud, in the cloud's vocabulary. Volume, screen off,
    /// reboot and app installs are not possible on iOS and are never declared.
    static let capabilities = ["brightness", "reload", "screenshot", "audio", "tts", "toast", "url"]

    static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    /// "iPad17,2": the hardware model, more useful to support than "iPad". The simulator reports
    /// the model it simulates.
    static var modelIdentifier: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    static var deviceInfo: [String: Any] {
        [
            "manufacturer": "Apple",
            "model": modelIdentifier,
            "platform": "ios",
            "os_version": UIDevice.current.systemVersion,
            "app_version": appVersion,
            "capabilities": capabilities,
            "form_factor": "tablet",
        ]
    }

    /// The heartbeat body, apart from the configuration.
    static func heartbeat(currentURL: String, kioskMode: Bool) -> [String: Any] {
        var payload: [String: Any] = [
            "timestamp": ISO8601DateFormatter().string(from: Date()),
            "display": ["screen_on": true, "brightness": Int((brightness * 100).rounded())],
            "app": [
                "current_url": currentURL,
                // Guided Access: the iOS way of keeping visitors in the app.
                "kiosk_mode": kioskMode,
                "device_owner": false,
                "capabilities": capabilities,
            ],
            "system": system,
        ]
        if let battery { payload["battery"] = battery }
        var network: [String: Any] = [:]
        if let ip = wifiAddress { network["ip_address"] = ip }
        if !network.isEmpty { payload["network"] = network }
        return payload
    }

    private static var system: [String: Any] {
        var system: [String: Any] = [
            "app_version": appVersion,
            "model": modelIdentifier,
            "manufacturer": "Apple",
            "platform": "ios",
            "os_version": UIDevice.current.systemVersion,
            "form_factor": "tablet",
            "uptime_seconds": Int(ProcessInfo.processInfo.systemUptime),
            "timezone": TimeZone.current.identifier,
            "utc_offset_minutes": TimeZone.current.secondsFromGMT() / 60,
        ]
        if let free = freeStorageMB { system["free_storage_mb"] = free }
        return system
    }

    private static var brightness: CGFloat {
        let screens = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }
        return screens.first?.brightness ?? 0
    }

    /// Nil when iOS cannot tell (the simulator): the cloud then shows no battery rather than 0 %.
    private static var battery: [String: Any]? {
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true
        guard device.batteryState != .unknown, device.batteryLevel >= 0 else { return nil }
        return ["level": Int((device.batteryLevel * 100).rounded()),
                "charging": device.batteryState == .charging || device.batteryState == .full]
    }

    private static var freeStorageMB: Int? {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage.map { Int($0 / 1_048_576) }
    }

    /// IPv4 address of the Wi-Fi interface (en0), as Android reports its own.
    private static var wifiAddress: String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return nil }
        defer { freeifaddrs(list) }
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = pointer?.pointee {
            defer { pointer = entry.ifa_next }
            guard let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  String(cString: entry.ifa_name) == "en0" else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count),
                           nil, 0, NI_NUMERICHOST) == 0 {
                return String(cString: host)
            }
        }
        return nil
    }
}
