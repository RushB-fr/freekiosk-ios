import XCTest
@testable import FreeKiosk

/// The cases of the Android `setupQr.test.ts`: both apps must accept and refuse the same codes.
final class SetupQrTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-12-03T12:00:00Z")!

    private func code(_ extra: [String: Any] = [:]) -> String {
        var object: [String: Any] = ["freekiosk": 1, "url": "https://example.com"]
        object.merge(extra) { _, new in new }
        return String(data: try! JSONSerialization.data(withJSONObject: object), encoding: .utf8)!
    }

    private func parse(_ raw: String) -> Result<SetupQr, SetupQr.Failure> { SetupQr.parse(raw, now: now) }

    private func failure(_ raw: String, file: StaticString = #filePath, line: UInt = #line) -> SetupQr.Failure? {
        if case .failure(let f) = parse(raw) { return f }
        XCTFail("expected a failure", file: file, line: line)
        return nil
    }

    func testTheSmallestCodeIsAVersionAndAPage() throws {
        let qr = try parse(code()).get()
        XCTAssertEqual(qr.url.absoluteString, "https://example.com")
        XCTAssertNil(qr.pin)
        XCTAssertTrue(qr.unused.isEmpty)
    }

    func testNormalisesThePageAddress() throws {
        XCTAssertEqual(try parse(code(["url": "example.com/dashboard"])).get().url.absoluteString,
                       "https://example.com/dashboard")
    }

    func testReadsEveryOptionalField() throws {
        let qr = try parse(code([
            "kiosk": true, "autoLaunch": false, "orientation": "reverse_landscape", "brightness": 60.4,
            "statusBar": true, "pin": "1234", "apiKey": "abcdefgh12345678", "expires": "2026-12-31T22:59:59Z",
        ])).get()
        XCTAssertEqual(qr.orientation, .reverseLandscape)
        XCTAssertEqual(qr.brightness, 60)
        XCTAssertEqual(qr.pin, "1234")
        XCTAssertEqual(qr.expires, ISO8601DateFormatter().date(from: "2026-12-31T22:59:59Z"))
        // iOS has nothing to apply these to: they are reported, not used.
        XCTAssertEqual(Set(qr.unused), ["kiosk", "autoLaunch", "statusBar", "apiKey"])
        XCTAssertTrue(qr.carriesSecrets)
    }

    func testIgnoresFieldsItDoesNotKnow() throws {
        XCTAssertNoThrow(try parse(code(["somethingNew": 42, "nested": ["a": 1]])).get())
    }

    func testRefusesTextThatIsNotAFreeKioskCode() {
        for raw in ["", "hello", "[]", "null", "42", "{\"url\":\"https://example.com\"}", "https://example.com"] {
            XCTAssertEqual(failure(raw), .notQr, raw)
        }
    }

    func testRefusesAPayloadLargerThanAnyRealCode() {
        XCTAssertEqual(failure(code(["pad": String(repeating: "x", count: SetupQr.maxLength)])), .notQr)
    }

    func testRefusesAVersionItDoesNotKnow() {
        XCTAssertEqual(failure("{\"freekiosk\":2,\"url\":\"https://example.com\"}"), .version)
        XCTAssertEqual(failure("{\"freekiosk\":\"1\",\"url\":\"https://example.com\"}"), .version)
        XCTAssertEqual(failure("{\"freekiosk\":true,\"url\":\"https://example.com\"}"), .version)
    }

    func testExpiry() {
        XCTAssertEqual(failure(code(["expires": "2026-12-03T11:59:59Z"])), .expired)
        XCTAssertNoThrow(try parse(code(["expires": "2026-12-03T12:00:00Z"])).get())
        XCTAssertEqual(failure(code(["expires": "next week"])), .invalidField("expires"))
        XCTAssertEqual(failure(code(["expires": 20261231])), .invalidField("expires"))
    }

    func testRefusesAMissingEmptyOrBlockedPageAddress() {
        XCTAssertEqual(failure("{\"freekiosk\":1}"), .invalidURL)
        XCTAssertEqual(failure(code(["url": ""])), .invalidURL)
        XCTAssertEqual(failure(code(["url": "javascript:alert(1)"])), .invalidURL)
        XCTAssertEqual(failure(code(["url": "ftp://example.com"])), .invalidURL)
        XCTAssertEqual(failure(code(["url": "has a space.com"])), .invalidURL)
        XCTAssertEqual(failure(code(["url": 42])), .invalidURL)
    }

    func testRefusesAFieldOfTheWrongTypeOrOutsideItsRangeAndNamesIt() {
        let bad: [(String, Any)] = [
            ("kiosk", "yes"), ("autoLaunch", 1), ("statusBar", NSNull()), ("orientation", "diagonal"),
            ("brightness", 101), ("brightness", -1), ("brightness", "50"), ("brightness", true),
            ("pin", "12"), ("pin", "1234567"), ("pin", "abcd"), ("pin", 1234),
            ("apiKey", "short"), ("apiKey", "has a space in it"), ("apiKey", String(repeating: "x", count: 129)),
        ]
        for (field, value) in bad {
            XCTAssertEqual(failure(code([field: value])), .invalidField(field), "\(field)=\(value)")
        }
    }

    func testCarriesSecrets() throws {
        XCTAssertTrue(try parse(code(["pin": "1234"])).get().carriesSecrets)
        XCTAssertTrue(try parse(code(["apiKey": "abcdefgh12345678"])).get().carriesSecrets)
        XCTAssertFalse(try parse(code(["kiosk": true])).get().carriesSecrets)
    }
}
