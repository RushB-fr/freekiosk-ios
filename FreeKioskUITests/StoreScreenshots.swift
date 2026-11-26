import XCTest

/// App Store screenshots, on demand only: set STORE_SCREENSHOTS_DIR (and STORE_LANGUAGE = en / fr)
/// through TEST_RUNNER_ variables. Uses a neutral demo page, never a customer's.
final class StoreScreenshots: XCTestCase {
    private static let demo: [String: String] = [
        "en": "Welcome|Please check in at the screen below|Check in|Today|Meeting room A · 10:00 Design review|Meeting room B · 14:30 Team weekly",
        "fr": "Bienvenue|Merci de vous enregistrer ci-dessous|S'enregistrer|Aujourd'hui|Salle A · 10:00 Revue de conception|Salle B · 14:30 Point d'équipe",
    ]

    private static func page(_ lang: String) -> String {
        let t = (demo[lang] ?? demo["en"]!).split(separator: "|").map(String.init)
        return """
        <!doctype html><html lang="\(lang)"><meta name="viewport" content="width=device-width, initial-scale=1">
        <body style="margin:0;font-family:-apple-system;background:linear-gradient(160deg,#1b2a4d,#2b7fff);color:#fff;
        min-height:100vh;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center">
        <div style="font-size:15vmin;font-weight:700">\(t[0])</div>
        <div style="font-size:4.5vmin;opacity:.85;margin:2vmin 0 6vmin">\(t[1])</div>
        <div style="background:#fff;color:#1b2a4d;font-size:5vmin;font-weight:700;padding:3vmin 10vmin;border-radius:3vmin">\(t[2])</div>
        <div style="margin-top:8vmin;font-size:3.5vmin;opacity:.9;line-height:1.8"><b>\(t[3])</b><br>\(t[4])<br>\(t[5])</div>
        </body></html>
        """
    }

    func testStoreScreenshots() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["STORE_SCREENSHOTS_DIR"] else { throw XCTSkip("set STORE_SCREENSHOTS_DIR to take them") }
        let lang = env["STORE_LANGUAGE"] ?? "en"
        let server = try TestServer(pages: ["/": (Self.page(lang), false)])
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(lang))", "-AppleLocale", lang == "fr" ? "fr_FR" : "en_US",
                               "-uiTestingReset", "-general.url", server.url("/")]
        app.launch()
        func shot(_ name: String) {
            sleep(2)
            try? app.screenshot().pngRepresentation
                .write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(lang)-\(name).png"))
        }
        app.enterPIN("4821")
        app.enterPIN("4821")
        XCTAssertTrue(app.scrollViews.firstMatch.waitForExistence(timeout: 10))
        shot("2-welcome")
        let start = app.buttons.matching(NSPredicate(format: "label IN %@", ["Start the Kiosk", "Démarrer le kiosque"])).firstMatch
        if !start.waitForExistence(timeout: 10) {
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(lang)-fail.png"))
            XCTFail("no start button:\n\(app.debugDescription)")
            return
        }
        start.tap()
        sleep(3)
        shot("1-kiosk")
        // Settings: a second blank install, through "Open Settings First". A tidy demo address is shown
        // there (the page itself is never loaded).
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(\(lang))", "-AppleLocale", lang == "fr" ? "fr_FR" : "en_US",
                               "-uiTestingReset", "-general.url", "https://lobby.example.com",
                               "-general.screensaver.enabled", "YES", "-general.urlRotation.enabled", "YES"]
        app.launch()
        app.enterPIN("4821")
        app.enterPIN("4821")
        let first = app.buttons.matching(NSPredicate(format: "label IN %@", ["Open Settings First", "Ouvrir d'abord les réglages"])).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        shot("3-general")
        app.buttons.matching(NSPredicate(format: "label IN %@", ["Display", "Affichage"])).firstMatch.tap()
        shot("4-display")
        app.buttons.matching(NSPredicate(format: "label IN %@", ["Security", "Sécurité"])).firstMatch.tap()
        shot("5-security")
    }
}
