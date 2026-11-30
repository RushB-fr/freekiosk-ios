import Foundation
import SwiftUI

/// The link to FreeKiosk Cloud: enrollment, a heartbeat every 30 s while the app is on screen,
/// and leaving. Same rules as the Android `CloudSyncService`.
///
/// iOS runs no code while the app is in the background: an iPad that leaves the app shows as
/// offline in the dashboard after 2 minutes. Under Guided Access the app is always on screen.
@MainActor
final class CloudLink: ObservableObject {
    static let defaultServer = "https://cloud.freekiosk.app"
    static let heartbeatInterval: TimeInterval = 30
    /// A refused key (401/403) unenrolls only once refused for 30 min and 5 heartbeats in a row:
    /// a restored server or a hiccup in front of it must not drop a whole fleet (Android #321).
    static let refusalGrace: TimeInterval = 30 * 60
    static let refusalMinAttempts = 5

    enum Status: Equatable {
        case idle
        case connected(Date)
        case failing(String)
    }

    @Published private(set) var credentials: CloudCredentials?
    @Published private(set) var status: Status = .idle

    /// The page on screen, reported in the heartbeat. Set by the kiosk.
    var currentURL = ""
    /// Guided Access on: the iOS kiosk lock, reported as `kiosk_mode`.
    var kioskMode: () -> Bool = { false }
    /// The settings synced with the cloud. Nil in tests that only check the link.
    weak var settings: KioskSettings?
    /// A PIN pushed by the cloud (one way: the device never sends its PIN).
    var setPIN: (String) -> Void = { _ in }
    /// Carries out a command on the kiosk; set by the kiosk screen. Nil: nothing can run yet.
    var execute: ((CloudCommand) async -> CommandOutcome)?
    /// Runs once the device is enrolled and its key stored. The app erases its local settings, as
    /// on Android, and starts again from the cloud's config. Nil (tests): the link just starts.
    var enrolled: (() -> Void)?
    /// Runs once the device has left the cloud, on request or because the cloud dropped it. The app
    /// erases everything, as on Android, and goes back to the first-launch setup.
    var left: (() -> Void)?
    /// Commands already handled, so one fetched twice runs once (as on Android).
    private var handled: Set<String> = []
    private var polling = false

    private let secrets: SecretStore
    private let defaults: UserDefaults
    private let client: CloudClient
    private let now: () -> Date
    private var loop: Task<Void, Never>?
    private var lastBeat: Date?

    private enum Key {
        static let refusalSince = "cloud.refusalSince"
        static let refusalAttempts = "cloud.refusalAttempts"
        static let configVersion = "cloud.configVersion"
        static let configUpdatedAt = "cloud.configUpdatedAt"
        static let configHash = "cloud.configHash"
        /// The last config the cloud sent, kept for the keys the iOS app does not use.
        static let baseConfig = "cloud.baseConfig"
    }

    init(secrets: SecretStore = KeychainStore(), defaults: UserDefaults = .standard,
         client: CloudClient = CloudClient(), now: @escaping () -> Date = Date.init) {
        self.secrets = secrets
        self.defaults = defaults
        self.client = client
        self.now = now
        credentials = CloudCredentials.load(from: secrets)
    }

    var isEnrolled: Bool { credentials != nil }

    // MARK: - Enrollment

    /// Enrolls with a token from the dashboard. Returns the error to show, or nil.
    func enroll(server raw: String, token: String) async -> String? {
        guard let server = CloudClient.normalizedServer(raw) else {
            return String(localized: "Please enter both the cloud URL and the enrollment token.")
        }
        guard !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return String(localized: "Please enter both the cloud URL and the enrollment token.")
        }
        do {
            let enrollment = try await client.enroll(server: server, token: token, deviceInfo: DeviceTelemetry.deviceInfo)
            let credentials = CloudCredentials(deviceID: enrollment.deviceID, apiKey: enrollment.apiKey,
                                               cloudURL: server, organizationName: enrollment.organizationName)
            // Keychain first: a device the cloud counts but that cannot store its key would never
            // come online. Tell the cloud at once so it drops it (Android #321).
            guard credentials.save(to: secrets) else {
                await client.unenroll(credentials)
                return String(localized: "The device could not store its cloud key. Try again.")
            }
            clearRefusal()
            self.credentials = credentials
            if let enrolled { enrolled() } else { start() }
            return nil
        } catch CloudClient.Failure.refused(let message) {
            return message
        } catch CloudClient.Failure.unreachable {
            return String(localized: "Cannot reach the server.")
        } catch {
            return String(localized: "Unknown error")
        }
    }

    /// Leaves the cloud: tells it (best effort), then forgets the key.
    func leave() async {
        if let credentials { await client.unenroll(credentials) }
        forget()
    }

    private func forget() {
        stop()
        secrets.set(nil, for: CloudCredentials.secretKey)
        clearRefusal()
        for key in [Key.configVersion, Key.configUpdatedAt, Key.configHash, Key.baseConfig] {
            defaults.removeObject(forKey: key)
        }
        credentials = nil
        status = .idle
        left?()
    }

    // MARK: - Heartbeat

    func start() {
        guard credentials != nil, loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.beat()
                try? await Task.sleep(for: .seconds(Self.heartbeatInterval))
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    /// One heartbeat. Skipped when the previous one is less than 20 s old (app back on screen).
    func beat(force: Bool = false) async {
        guard let credentials else { return }
        if !force, let lastBeat, now().timeIntervalSince(lastBeat) < 20 { return }
        lastBeat = now()
        var payload = DeviceTelemetry.heartbeat(currentURL: currentURL, kioskMode: kioskMode())
        payload.merge(configPayload()) { _, sync in sync }
        do {
            let reply = try await client.heartbeat(credentials, payload: payload)
            clearRefusal()
            if reply.forceUnenroll {
                forget()
                return
            }
            receive(reply)
            status = .connected(now())
            if reply.pendingCommands > 0 { await poll(credentials) }
        } catch CloudClient.Failure.unauthorized(let code) {
            if refusalIsPersistent() {
                forget()
            } else {
                status = .failing("HTTP \(code)")
            }
        } catch CloudClient.Failure.http(let code) {
            status = .failing("HTTP \(code)")
        } catch {
            status = .failing(String(localized: "Cannot reach the server."))
        }
    }

    // MARK: - Commands

    func poll(_ credentials: CloudCredentials) async {
        guard !polling, let execute else { return }
        polling = true
        defer { polling = false }
        guard let commands = try? await client.commands(credentials) else { return }
        for command in commands where !handled.contains(command.id) {
            handled.insert(command.id)
            if let expires = command.expiresAt, expires < now() { continue }
            let outcome: CommandOutcome
            if command.type == "screenshot" {
                outcome = await screenshot(credentials)
            } else {
                outcome = await execute(command)
            }
            _ = await client.report(outcome, for: command, credentials)
        }
    }

    /// Takes a PNG of the page on screen; set by the kiosk screen.
    var capture: (() async -> Data?)?

    private func screenshot(_ credentials: CloudCredentials) async -> CommandOutcome {
        guard let png = await capture?() else { return .failure("Screenshot failed") }
        return await client.uploadScreenshot(png, credentials)
            ? .success("Screenshot uploaded") : .failure("Screenshot upload failed")
    }

    // MARK: - Config sync

    private var configVersion: Int { defaults.integer(forKey: Key.configVersion) }

    /// `config`, `config_version`, `config_updated_at` and `sensitive_config` of the heartbeat.
    /// `config_updated_at` moves only when the config changed since the last heartbeat.
    func configPayload() -> [String: Any] {
        guard let settings else { return [:] }
        let base = defaults.data(forKey: Key.baseConfig)
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let config = CloudConfig.outgoing(settings, base: base)
        let canonical = (try? JSONSerialization.data(withJSONObject: config, options: [.sortedKeys]))
            .map { String(decoding: $0, as: UTF8.self) } ?? ""
        if canonical != defaults.string(forKey: Key.configHash) {
            defaults.set(canonical, forKey: Key.configHash)
            defaults.set(ISO8601DateFormatter().string(from: now()), forKey: Key.configUpdatedAt)
        }
        var payload: [String: Any] = [
            "config": config,
            "config_version": configVersion,
            // Secrets travel apart, as on Android; the PIN never leaves the device.
            "sensitive_config": ["pin": NSNull(), "httpBasicAuthPassword": settings.basicAuthPassword],
        ]
        if let updated = defaults.string(forKey: Key.configUpdatedAt) { payload["config_updated_at"] = updated }
        return payload
    }

    /// The cloud's answer: a newer config is applied, and its version adopted.
    func receive(_ reply: CloudClient.HeartbeatReply) {
        if reply.syncAction == "apply", let config = reply.config, let settings {
            CloudConfig.apply(config, to: settings)
            if let sensitive = reply.sensitiveConfig {
                if let password = sensitive["httpBasicAuthPassword"] as? String {
                    _ = settings.setBasicAuthPassword(password)
                }
                if let pin = sensitive["pin"] as? String, PinStore.isValidFormat(pin) { setPIN(pin) }
            }
            defaults.set(try? JSONSerialization.data(withJSONObject: config), forKey: Key.baseConfig)
            defaults.set(reply.configVersion, forKey: Key.configVersion)
            // As on Android: applied now, and sent again with the version adopted.
            defaults.set(ISO8601DateFormatter().string(from: now()), forKey: Key.configUpdatedAt)
            defaults.removeObject(forKey: Key.configHash)
        } else if reply.configVersion > configVersion {
            defaults.set(reply.configVersion, forKey: Key.configVersion)
        }
    }

    /// Records one refused heartbeat; true once refusals have lasted long enough to unenroll.
    func refusalIsPersistent() -> Bool {
        let since = defaults.object(forKey: Key.refusalSince) as? Date ?? now()
        let attempts = defaults.integer(forKey: Key.refusalAttempts) + 1
        defaults.set(since, forKey: Key.refusalSince)
        defaults.set(attempts, forKey: Key.refusalAttempts)
        return attempts >= Self.refusalMinAttempts && now().timeIntervalSince(since) >= Self.refusalGrace
    }

    private func clearRefusal() {
        defaults.removeObject(forKey: Key.refusalSince)
        defaults.removeObject(forKey: Key.refusalAttempts)
    }
}
