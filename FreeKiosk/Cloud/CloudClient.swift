import Foundation

/// What the app keeps after enrolling: who it is for the cloud, and where the cloud is.
/// Stored in the Keychain as one item, never in the settings or a backup.
struct CloudCredentials: Codable, Equatable {
    var deviceID: String
    var apiKey: String
    var cloudURL: URL
    var organizationName: String

    static let secretKey = "cloud.credentials"

    static func load(from secrets: SecretStore) -> CloudCredentials? {
        secrets.data(for: secretKey).flatMap { try? JSONDecoder().decode(CloudCredentials.self, from: $0) }
    }

    @discardableResult
    func save(to secrets: SecretStore) -> Bool {
        guard let data = try? JSONEncoder().encode(self) else { return false }
        return secrets.set(data, for: Self.secretKey)
    }
}

/// The device API of FreeKiosk Cloud (`freekiosk-cloud/ANDROID_INTEGRATION.md`): the same
/// endpoints and JSON as the Android app, with `platform: "ios"`.
struct CloudClient {
    enum Failure: Error, Equatable {
        /// The cloud answered with an error message (bad token, device limit...).
        case refused(String)
        /// 401 or 403 on an authenticated call: the key may have been revoked.
        case unauthorized(Int)
        case http(Int)
        case unreachable
    }

    struct Enrollment: Decodable, Equatable {
        let deviceID: String
        let apiKey: String
        let organizationName: String

        enum CodingKeys: String, CodingKey {
            case deviceID = "device_id"
            case apiKey = "api_key"
            case organizationName = "organization_name"
        }
    }

    /// The heartbeat answer. Read field by field: the config inside is free-form JSON.
    struct HeartbeatReply {
        var pendingCommands = 0
        var forceUnenroll = false
        /// "apply" when the cloud has a newer config for the device.
        var syncAction = "none"
        var config: [String: Any]?
        var sensitiveConfig: [String: Any]?
        var configVersion = 0

        init(_ object: [String: Any] = [:]) {
            pendingCommands = (object["pending_commands"] as? NSNumber)?.intValue ?? 0
            forceUnenroll = (object["force_unenroll"] as? NSNumber)?.boolValue ?? false
            syncAction = object["sync_action"] as? String ?? "none"
            config = object["config"] as? [String: Any]
            sensitiveConfig = object["sensitive_config"] as? [String: Any]
            configVersion = (object["config_version"] as? NSNumber)?.intValue ?? 0
        }
    }

    var session: URLSession = .shared
    var timeout: TimeInterval = 15

    /// `https://cloud.freekiosk.app`, typed by the operator: trimmed, https assumed, no trailing slash.
    static func normalizedServer(_ raw: String) -> URL? {
        guard let url = KioskSettings.normalizedURL(raw),
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        while components.path.hasSuffix("/") { components.path.removeLast() }
        components.query = nil
        components.fragment = nil
        return components.url
    }

    func enroll(server: URL, token: String, deviceInfo: [String: Any]) async throws -> Enrollment {
        let body: [String: Any] = ["token": token.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
                                   "device_info": deviceInfo]
        let (data, status) = try await send("POST", server.appendingPathComponent("api/v1/devices/enroll/"), body: body)
        guard (200..<300).contains(status) else { throw Self.refusal(data, status: status) }
        do {
            return try JSONDecoder().decode(Enrollment.self, from: data)
        } catch {
            throw Failure.http(status)
        }
    }

    func heartbeat(_ credentials: CloudCredentials, payload: [String: Any]) async throws -> HeartbeatReply {
        let url = credentials.cloudURL.appendingPathComponent("api/v1/devices/\(credentials.deviceID)/heartbeat/")
        let (data, status) = try await send("POST", url, body: payload, apiKey: credentials.apiKey)
        if status == 401 || status == 403 { throw Failure.unauthorized(status) }
        guard (200..<300).contains(status) else { throw Failure.http(status) }
        return HeartbeatReply((try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:])
    }

    /// Tells the cloud the device leaves, so it no longer counts it. Best effort: three tries,
    /// as on Android; a 4xx means there is nothing more to do.
    func unenroll(_ credentials: CloudCredentials) async {
        let url = credentials.cloudURL.appendingPathComponent("api/v1/devices/\(credentials.deviceID)/unenroll/")
        for attempt in 1...3 {
            if let (_, status) = try? await send("POST", url, body: nil, apiKey: credentials.apiKey, timeout: 8),
               status < 500 { return }
            if attempt < 3 { try? await Task.sleep(for: .milliseconds(1500)) }
        }
    }

    func send(_ method: String, _ url: URL, body: [String: Any]?, apiKey: String? = nil,
                      timeout: TimeInterval? = nil) async throws -> (Data, Int) {
        var request = URLRequest(url: url, timeoutInterval: timeout ?? self.timeout)
        request.httpMethod = method
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        if let apiKey { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        do {
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch {
            throw Failure.unreachable
        }
    }

    /// The cloud's `{"error": "..."}` message, shown to the operator as is.
    static func refusal(_ data: Data, status: Int) -> Failure {
        let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        if let message = object?["error"] as? String ?? object?["detail"] as? String, !message.isEmpty {
            return .refused(message)
        }
        return .http(status)
    }
}
