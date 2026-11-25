import XCTest

extension XCUIApplication {
    /// Types `pin` in the PIN screen and validates. Waits for the keyboard first: typing before the
    /// field has the keyboard focus fails ("Keyboard Focus") on a busy simulator.
    func enterPIN(_ pin: String, file: StaticString = #filePath, line: UInt = #line) {
        let field = secureTextFields["pinField"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "PIN screen", file: file, line: line)
        for _ in 0..<3 {
            field.tap()
            if keyboards.firstMatch.waitForExistence(timeout: 3) { break }
        }
        field.typeText(pin)
        buttons["validatePIN"].tap()
    }
}
