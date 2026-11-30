import Foundation

/// A command from the dashboard (`GET /devices/{id}/commands/`).
struct CloudCommand: Equatable {
    let id: String
    let type: String
    let params: [String: String]
    let expiresAt: Date?

    init?(_ object: [String: Any]) {
        guard let id = object["id"] as? String, let type = object["type"] as? String else { return nil }
        self.id = id
        self.type = type
        let raw = object["params"] as? [String: Any] ?? [:]
        params = raw.compactMapValues { value in
            switch value {
            case let text as String: text
            case let number as NSNumber: number.stringValue
            default: nil
            }
        }
        expiresAt = (object["expires_at"] as? String).flatMap { ISO8601DateFormatter.cloud.date(from: $0) }
    }
}

/// What the device reports for a command (`POST /commands/{id}/result/`).
enum CommandOutcome: Equatable {
    case success(String)
    case failure(String)

    /// Commands iOS cannot carry out: answered with an error, never a fake success.
    static func unsupported(_ type: String) -> CommandOutcome {
        .failure("\(type) is not supported on iOS")
    }
}

extension ISO8601DateFormatter {
    /// The cloud's dates, with or without fractional seconds.
    static let cloud: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
}

extension CloudClient {
    func commands(_ credentials: CloudCredentials) async throws -> [CloudCommand] {
        let url = credentials.cloudURL.appendingPathComponent("api/v1/devices/\(credentials.deviceID)/commands/")
        let (data, status) = try await send("GET", url, body: nil, apiKey: credentials.apiKey)
        guard (200..<300).contains(status) else { throw Failure.http(status) }
        let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        return (object?["commands"] as? [[String: Any]] ?? []).compactMap(CloudCommand.init)
    }

    /// Returns false when the cloud should be asked again later (5xx, network).
    func report(_ outcome: CommandOutcome, for command: CloudCommand, _ credentials: CloudCredentials) async -> Bool {
        let url = credentials.cloudURL.appendingPathComponent("api/v1/commands/\(command.id)/result/")
        let body: [String: Any] = switch outcome {
        case .success(let message): ["status": "success", "result": ["message": message]]
        case .failure(let message): ["status": "error", "error_message": message]
        }
        guard let (_, status) = try? await send("POST", url, body: body, apiKey: credentials.apiKey) else { return false }
        return status < 500 // a 4xx will never be accepted (expired, unknown): done
    }

    /// `POST /devices/{id}/screenshot/`, multipart, as the Android app sends it.
    func uploadScreenshot(_ png: Data, _ credentials: CloudCredentials) async -> Bool {
        let url = credentials.cloudURL.appendingPathComponent("api/v1/devices/\(credentials.deviceID)/screenshot/")
        let boundary = "FreeKiosk-\(UUID().uuidString)"
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        field("captured_at", ISO8601DateFormatter().string(from: Date()))
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"image\"; filename=\"screenshot.png\"\r\nContent-Type: image/png\r\n\r\n".utf8))
        body.append(png)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(credentials.apiKey)", forHTTPHeaderField: "Authorization")
        guard let (_, response) = try? await session.upload(for: request, from: body) else { return false }
        return ((response as? HTTPURLResponse)?.statusCode ?? 0) < 300
    }
}
