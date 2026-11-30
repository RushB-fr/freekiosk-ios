import XCTest
@testable import FreeKiosk

/// Answers every request of the session with the next queued response, and records the requests.
final class StubProtocol: URLProtocol {
    nonisolated(unsafe) static var responses: [(Int, String)] = []
    nonisolated(unsafe) static var requests: [URLRequest] = []
    nonisolated(unsafe) static var bodies: [[String: Any]] = []

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requests.append(request)
        if let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let read = stream.read(&buffer, maxLength: buffer.count)
                if read <= 0 { break }
                data.append(buffer, count: read)
            }
            stream.close()
            Self.bodies.append((try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:])
        } else {
            Self.bodies.append([:])
        }
        let (status, body) = Self.responses.isEmpty ? (500, "{}") : Self.responses.removeFirst()
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@MainActor
final class CloudLinkTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!
    private var secrets: InMemorySecretStore!
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() async throws {
        suite = "CloudLinkTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        secrets = InMemorySecretStore()
        StubProtocol.responses = []
        StubProtocol.requests = []
        StubProtocol.bodies = []
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func link() -> CloudLink {
        CloudLink(secrets: secrets, defaults: defaults, client: CloudClient(session: StubProtocol.session()),
                  now: { [unowned self] in clock })
    }

    private let enrolled = #"{"device_id":"d2b1d1a1-a772-4a33-8f3b-6f475ed0e63a","api_key":"fk_test","organization_name":"Acme"}"#

    func testServerAddressIsNormalized() {
        XCTAssertEqual(CloudClient.normalizedServer(" dev.freekiosk.app/ ")?.absoluteString, "https://dev.freekiosk.app")
        XCTAssertEqual(CloudClient.normalizedServer("http://192.168.1.10:8000")?.absoluteString, "http://192.168.1.10:8000")
        XCTAssertNil(CloudClient.normalizedServer(""))
    }

    func testEnrollSendsIOSAndKeepsTheKeyInTheKeychain() async throws {
        StubProtocol.responses = [(201, enrolled), (200, #"{"status":"ok","pending_commands":0}"#)]
        let cloud = link()
        let error = await cloud.enroll(server: "dev.freekiosk.app", token: " a1b2c3 ")
        XCTAssertNil(error)
        cloud.stop()

        let request = try XCTUnwrap(StubProtocol.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "https://dev.freekiosk.app/api/v1/devices/enroll/")
        let body = try XCTUnwrap(StubProtocol.bodies.first)
        XCTAssertEqual(body["token"] as? String, "A1B2C3")
        let info = try XCTUnwrap(body["device_info"] as? [String: Any])
        XCTAssertEqual(info["platform"] as? String, "ios")
        XCTAssertEqual(info["manufacturer"] as? String, "Apple")
        XCTAssertNotNil(info["os_version"] as? String)
        XCTAssertNil(info["android_version"], "iOS sends os_version instead")

        XCTAssertEqual(cloud.credentials?.organizationName, "Acme")
        let stored = try XCTUnwrap(CloudCredentials.load(from: secrets))
        XCTAssertEqual(stored.apiKey, "fk_test")
        XCTAssertEqual(stored.cloudURL.absoluteString, "https://dev.freekiosk.app")
    }

    func testEnrollingHandsOverToTheAppOnceTheKeyIsStored() async {
        StubProtocol.responses = [(201, enrolled)]
        let cloud = link()
        var handedOver = false
        cloud.enrolled = { handedOver = CloudCredentials.load(from: self.secrets) != nil }
        let error = await cloud.enroll(server: "dev.freekiosk.app", token: "A1B2C3")
        XCTAssertNil(error)
        XCTAssertTrue(handedOver, "the app erases its settings once the key is safe")
        XCTAssertEqual(StubProtocol.requests.count, 1, "no heartbeat before the app starts again")
    }

    func testEveryWayOutTellsTheApp() async {
        let key = CloudCredentials(deviceID: "dev1", apiKey: "fk_k", cloudURL: URL(string: "https://dev.freekiosk.app")!,
                                   organizationName: "Acme")
        var left = 0

        key.save(to: secrets)
        StubProtocol.responses = [(200, "{}")]
        let leaving = link()
        leaving.left = { left += 1 }
        await leaving.leave()
        XCTAssertEqual(left, 1, "leaving on request")

        key.save(to: secrets)
        StubProtocol.responses = [(200, #"{"status":"ok","pending_commands":0,"force_unenroll":true}"#)]
        let dropped = link()
        dropped.left = { left += 1 }
        await dropped.beat(force: true)
        XCTAssertEqual(left, 2, "force_unenroll")

        key.save(to: secrets)
        let refused = link()
        refused.left = { left += 1 }
        for _ in 0..<5 {
            StubProtocol.responses = [(401, "{}")]
            await refused.beat(force: true)
            clock += 60
        }
        clock += 30 * 60
        StubProtocol.responses = [(401, "{}")]
        await refused.beat(force: true)
        XCTAssertEqual(left, 3, "a refusal that lasts")
    }

    func testEnrollShowsTheCloudMessage() async {
        StubProtocol.responses = [(400, #"{"error":"Invalid enrollment token."}"#)]
        let cloud = link()
        let error = await cloud.enroll(server: "https://dev.freekiosk.app", token: "BAD")
        XCTAssertEqual(error, "Invalid enrollment token.")
        XCTAssertNil(cloud.credentials)
    }

    func testHeartbeatReportsThePlatformAndThePage() async throws {
        CloudCredentials(deviceID: "dev1", apiKey: "fk_k", cloudURL: URL(string: "https://dev.freekiosk.app")!,
                         organizationName: "Acme").save(to: secrets)
        StubProtocol.responses = [(200, #"{"status":"ok","pending_commands":0}"#)]
        let cloud = link()
        cloud.currentURL = "https://example.com/menu"
        cloud.kioskMode = { true }
        await cloud.beat(force: true)

        let request = try XCTUnwrap(StubProtocol.requests.first)
        XCTAssertEqual(request.url?.absoluteString, "https://dev.freekiosk.app/api/v1/devices/dev1/heartbeat/")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fk_k")
        let body = try XCTUnwrap(StubProtocol.bodies.first)
        let system = try XCTUnwrap(body["system"] as? [String: Any])
        XCTAssertEqual(system["platform"] as? String, "ios")
        let app = try XCTUnwrap(body["app"] as? [String: Any])
        XCTAssertEqual(app["current_url"] as? String, "https://example.com/menu")
        XCTAssertEqual(app["kiosk_mode"] as? Bool, true)
        XCTAssertFalse((app["capabilities"] as? [String] ?? []).contains("reboot"), "only what iOS can do")
        XCTAssertEqual(cloud.status, .connected(clock))
    }

    func testARefusedKeyIsKeptUntilTheRefusalLasts() async {
        CloudCredentials(deviceID: "dev1", apiKey: "fk_k", cloudURL: URL(string: "https://dev.freekiosk.app")!,
                         organizationName: "Acme").save(to: secrets)
        let cloud = link()
        for _ in 0..<5 {
            StubProtocol.responses = [(401, "{}")]
            await cloud.beat(force: true)
            clock += 60
        }
        XCTAssertTrue(cloud.isEnrolled, "5 refusals within 5 minutes: kept")

        clock += 30 * 60
        StubProtocol.responses = [(401, "{}")]
        await cloud.beat(force: true)
        XCTAssertFalse(cloud.isEnrolled, "refused for over 30 minutes: unenrolled")
        XCTAssertNil(CloudCredentials.load(from: secrets))
    }

    func testAnAcceptedHeartbeatClearsAPastRefusal() async {
        CloudCredentials(deviceID: "dev1", apiKey: "fk_k", cloudURL: URL(string: "https://dev.freekiosk.app")!,
                         organizationName: "Acme").save(to: secrets)
        let cloud = link()
        StubProtocol.responses = [(401, "{}"), (200, "{}")]
        await cloud.beat(force: true)
        await cloud.beat(force: true)
        XCTAssertFalse(cloud.refusalIsPersistent(), "the count started again from zero")
    }

    func testForceUnenrollFromTheCloud() async {
        CloudCredentials(deviceID: "dev1", apiKey: "fk_k", cloudURL: URL(string: "https://dev.freekiosk.app")!,
                         organizationName: "Acme").save(to: secrets)
        StubProtocol.responses = [(200, #"{"status":"ok","pending_commands":0,"force_unenroll":true}"#)]
        let cloud = link()
        await cloud.beat(force: true)
        XCTAssertFalse(cloud.isEnrolled)
    }
}

@MainActor
final class CloudConfigSyncTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!
    private var secrets: InMemorySecretStore!

    override func setUp() async throws {
        suite = "CloudConfigSyncTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        secrets = InMemorySecretStore()
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    /// A config written by the Android app's exportConfig (trimmed), as the cloud stores it.
    private let android: [String: Any] = [
        "general": ["displayMode": "webview", "url": "https://ha.local/lobby", "autoReload": true,
                    "printEnabled": true, "dashboardMode": false,
                    "inactivityReturn": ["enabled": true, "delay": 120, "resetOnNav": true,
                                         "clearCache": false, "scrollTop": true]],
        "display": ["brightnessManagement": true, "defaultBrightness": 0.8, "screenOrientation": "landscape",
                    "zoom": ["level": 125, "mode": "fit", "disableUserZoom": true],
                    "screensaver": ["enabled": true, "inactivityEnabled": true, "inactivityDelay": 300000,
                                    "brightness": 0.1, "type": "video", "url": "", "videoItems": []],
                    "statusBar": ["enabled": true]],
        "security": ["kioskEnabled": true, "returnTapCount": 7, "pinMaxAttempts": 4,
                     "urlFilter": ["enabled": true, "mode": "whitelist", "list": ["ha.local"], "showFeedback": false]],
        "advanced": ["restApi": ["enabled": true, "port": 8080]],
    ]

    func testAppliesAnAndroidConfig() {
        let settings = KioskSettings(defaults: defaults, secrets: secrets)
        CloudConfig.apply(android, to: settings)
        XCTAssertEqual(settings.startURL?.absoluteString, "https://ha.local/lobby")
        XCTAssertTrue(settings.autoReload)
        XCTAssertEqual(settings.inactivityDelay, 120)
        XCTAssertEqual(settings.zoomLevel, 125)
        XCTAssertEqual(settings.zoomMode, .fit)
        XCTAssertTrue(settings.disableUserZoom)
        XCTAssertEqual(settings.screenOrientation, .landscape)
        XCTAssertTrue(settings.screensaverEnabled)
        XCTAssertEqual(settings.screensaverType, .dim, "video is Android only: unchanged")
        XCTAssertEqual(settings.returnTapCount, 7)
        XCTAssertEqual(settings.pinMaxAttempts, 4)
        XCTAssertEqual(settings.urlFilterMode, .whitelist)
        XCTAssertEqual(settings.defaultBrightness, 0.8)
    }

    func testKeysTheAppDoesNotUseAreSentBack() throws {
        let settings = KioskSettings(defaults: defaults, secrets: secrets)
        CloudConfig.apply(android, to: settings)
        settings.zoomLevel = 150
        let out = CloudConfig.outgoing(settings, base: android)
        let general = try XCTUnwrap(out["general"] as? [String: Any])
        XCTAssertEqual(general["printEnabled"] as? Bool, true, "Android-only, kept")
        let display = try XCTUnwrap(out["display"] as? [String: Any])
        XCTAssertNotNil(display["statusBar"], "Android-only, kept")
        XCTAssertEqual((display["zoom"] as? [String: Any])?["level"] as? Int, 150, "the device's own value wins")
        XCTAssertEqual((display["screensaver"] as? [String: Any])?["videoItems"] as? [String], [],
                       "nested Android-only keys kept too")
        XCTAssertEqual((out["advanced"] as? [String: Any])?["restApi"] as? [String: AnyHashable],
                       ["enabled": true, "port": 8080])
        XCTAssertTrue(JSONSerialization.isValidJSONObject(out))
    }

    func testAWrongTypeIsIgnored() {
        let settings = KioskSettings(defaults: defaults, secrets: secrets)
        CloudConfig.apply(["general": ["autoReload": 1, "inactivityReturn": ["delay": true]]], to: settings)
        XCTAssertFalse(settings.autoReload, "1 is not a boolean")
        XCTAssertEqual(settings.inactivityDelay, 60, "true is not a number")
    }

    /// Android's rule (CloudSyncService.sendHeartbeat): the device never bumps the version; a local
    /// edit only moves `config_updated_at`, and the cloud settles who wins (newer version first,
    /// then the later timestamp).
    func testALocalEditMovesTheTimestampNotTheVersion() throws {
        var clock = Date(timeIntervalSince1970: 1_800_000_000)
        let settings = KioskSettings(defaults: defaults, secrets: secrets)
        settings.setURL("https://old.example")
        let cloud = CloudLink(secrets: secrets, defaults: defaults, client: CloudClient(session: StubProtocol.session()),
                              now: { clock })
        cloud.settings = settings
        cloud.receive(CloudClient.HeartbeatReply(["sync_action": "apply", "config": android, "config_version": 4]))
        let applied = try XCTUnwrap(cloud.configPayload()["config_updated_at"] as? String)

        clock += 60
        XCTAssertEqual(cloud.configPayload()["config_updated_at"] as? String, applied, "nothing changed")

        clock += 60
        settings.setURL("https://edited.example")
        let edited = cloud.configPayload()
        XCTAssertEqual(edited["config_version"] as? Int, 4)
        XCTAssertNotEqual(edited["config_updated_at"] as? String, applied)
        XCTAssertEqual(((edited["config"] as? [String: Any])?["general"] as? [String: Any])?["url"] as? String,
                       "https://edited.example")
    }

    func testHeartbeatAdoptsAPushedConfigAndItsVersion() throws {
        let settings = KioskSettings(defaults: defaults, secrets: secrets)
        settings.setURL("https://old.example")
        let cloud = CloudLink(secrets: secrets, defaults: defaults, client: CloudClient(session: StubProtocol.session()))
        cloud.settings = settings
        var pushedPIN: String?
        cloud.setPIN = { pushedPIN = $0 }

        let first = cloud.configPayload()
        XCTAssertEqual(first["config_version"] as? Int, 0)
        XCTAssertNotNil(first["config_updated_at"] as? String)
        let sensitive = try XCTUnwrap(first["sensitive_config"] as? [String: Any])
        XCTAssertTrue(sensitive["pin"] is NSNull, "the PIN never leaves the device")

        cloud.receive(CloudClient.HeartbeatReply([
            "sync_action": "apply", "config": android, "config_version": 13,
            "sensitive_config": ["pin": "246810", "httpBasicAuthPassword": "s3cret"],
        ]))
        XCTAssertEqual(settings.startURL?.absoluteString, "https://ha.local/lobby")
        XCTAssertEqual(settings.basicAuthPassword, "s3cret")
        XCTAssertEqual(pushedPIN, "246810")
        let next = cloud.configPayload()
        XCTAssertEqual(next["config_version"] as? Int, 13)
        XCTAssertEqual(((next["config"] as? [String: Any])?["general"] as? [String: Any])?["printEnabled"] as? Bool, true)
    }
}

@MainActor
final class CloudCommandTests: XCTestCase {
    func testRunsEachCommandOnceAndReportsTheOutcome() async throws {
        let suite = "CloudCommandTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let secrets = InMemorySecretStore()
        let credentials = CloudCredentials(deviceID: "dev1", apiKey: "fk_k",
                                           cloudURL: URL(string: "https://dev.freekiosk.app")!, organizationName: "Acme")
        credentials.save(to: secrets)
        StubProtocol.requests = []
        StubProtocol.bodies = []
        let list = #"{"commands":[{"id":"c1","type":"reload","params":{}},{"id":"c2","type":"reboot","params":{}},"#
            + #"{"id":"c3","type":"toast","params":{"message":"Hi","duration":2000}},"#
            + #"{"id":"c4","type":"reload","params":{},"expires_at":"2020-01-01T00:00:00.000000Z"}]}"#
        StubProtocol.responses = [(200, list), (200, "{}"), (200, "{}"), (200, "{}"), (200, list)]

        let cloud = CloudLink(secrets: secrets, defaults: defaults, client: CloudClient(session: StubProtocol.session()))
        var ran: [String] = []
        cloud.execute = { command in
            ran.append("\(command.type)\(command.params["message"].map { ":" + $0 } ?? "")")
            return command.type == "reboot" ? .unsupported(command.type) : .success("ok")
        }
        await cloud.poll(credentials)
        XCTAssertEqual(ran, ["reload", "reboot", "toast:Hi"], "the expired one is skipped")

        let reports = StubProtocol.requests.dropFirst().map { $0.url?.path ?? "" }
        // URL.path drops the trailing slash of ".../result/".
        XCTAssertEqual(reports, ["/api/v1/commands/c1/result", "/api/v1/commands/c2/result", "/api/v1/commands/c3/result"])
        let reboot = StubProtocol.bodies[2]
        XCTAssertEqual(reboot["status"] as? String, "error")
        XCTAssertEqual(reboot["error_message"] as? String, "reboot is not supported on iOS")
        XCTAssertEqual(StubProtocol.bodies[1]["status"] as? String, "success")

        await cloud.poll(credentials)
        XCTAssertEqual(ran.count, 3, "fetched again, not run again")
    }
}

final class EnrollmentCodeTests: XCTestCase {
    func testReadsTheCodesTheAndroidAppReads() {
        XCTAssertEqual(EnrollmentCode("808228"), EnrollmentCode(rawServer: nil, token: "808228"), "the dashboard's QR")
        XCTAssertEqual(EnrollmentCode(#"{"url":"https://dev.freekiosk.app","token":"A1B2C3"}"#),
                       EnrollmentCode(rawServer: "https://dev.freekiosk.app", token: "A1B2C3"))
        XCTAssertEqual(EnrollmentCode(#"{"token":123456}"#), EnrollmentCode(rawServer: nil, token: "123456"))
        XCTAssertEqual(EnrollmentCode("https://cloud.example|XYZ789"),
                       EnrollmentCode(rawServer: "https://cloud.example", token: "XYZ789"))
        XCTAssertNil(EnrollmentCode("   "))
    }
}

private extension EnrollmentCode {
    init(rawServer: String?, token: String) {
        self.init("x")!
        server = rawServer
        self.token = token
    }
}
