import XCTest

/// First launch in every language besides English and French (covered by `AdminAccessUITests`):
/// the key texts are translated, and a screenshot of each screen is kept for review.
final class LocalizationUITests: XCTestCase {
    private struct Language {
        let code, locale, choosePIN, ready, start, loadingError, enterPIN: String
    }

    private static let languages = [
        Language(code: "de", locale: "de_DE", choosePIN: "PIN-Code wählen", ready: "Dein Kiosk ist bereit",
                 start: "Kiosk starten", loadingError: "Ladefehler", enterPIN: "PIN-Code eingeben"),
        Language(code: "es", locale: "es_ES", choosePIN: "Elige un código PIN", ready: "Tu quiosco está listo",
                 start: "Iniciar el quiosco", loadingError: "Error de carga", enterPIN: "Introduce el código PIN"),
        Language(code: "it", locale: "it_IT", choosePIN: "Scegli un codice PIN", ready: "Il tuo kiosk è pronto",
                 start: "Avvia il kiosk", loadingError: "Errore di caricamento", enterPIN: "Inserisci il codice PIN"),
        Language(code: "nl", locale: "nl_NL", choosePIN: "Kies een pincode", ready: "Je kiosk is klaar",
                 start: "Kiosk starten", loadingError: "Laadfout", enterPIN: "Voer pincode in"),
        Language(code: "pl", locale: "pl_PL", choosePIN: "Wybierz kod PIN", ready: "Twój kiosk jest gotowy",
                 start: "Uruchom kiosk", loadingError: "Błąd wczytywania", enterPIN: "Wprowadź kod PIN"),
        Language(code: "pt-BR", locale: "pt_BR", choosePIN: "Escolha um código PIN", ready: "Seu quiosque está pronto",
                 start: "Iniciar o quiosque", loadingError: "Erro ao carregar", enterPIN: "Digite o código PIN"),
        Language(code: "zh-Hans", locale: "zh_CN", choosePIN: "设置 PIN 码", ready: "自助终端已准备就绪",
                 start: "启动自助终端", loadingError: "加载错误", enterPIN: "输入 PIN 码"),
    ]

    func testGerman() { run("de") }
    func testSpanish() { run("es") }
    func testItalian() { run("it") }
    func testDutch() { run("nl") }
    func testPolish() { run("pl") }
    func testBrazilianPortuguese() { run("pt-BR") }
    func testSimplifiedChinese() { run("zh-Hans") }

    private func run(_ code: String) {
        run(Self.languages.first { $0.code == code }!)
    }

    private func run(_ language: Language) {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(\(language.code))", "-AppleLocale", language.locale,
                               "-uiTestingReset", "-general.url", "http://127.0.0.1:9/",
                               // 5 taps take about 1.5 s on a busy iPad simulator: same margin as testFrenchScreens.
                               "-security.returnTapTimeout", "5000"]
        app.launch()

        XCTAssertTrue(app.staticTexts[language.choosePIN].waitForExistence(timeout: 10), language.code)
        snapshot(app, "\(language.code)-1-pin")
        app.enterPIN("4821")
        app.enterPIN("4821")
        XCTAssertTrue(app.staticTexts[language.ready].waitForExistence(timeout: 5), language.code)
        snapshot(app, "\(language.code)-2-welcome")
        app.buttons[language.start].tap()

        XCTAssertTrue(app.staticTexts[language.loadingError].waitForExistence(timeout: 10), language.code)
        snapshot(app, "\(language.code)-3-error")
        let gear = app.buttons["settingsGear"]
        for _ in 0..<5 { gear.tap() }
        XCTAssertTrue(app.staticTexts[language.enterPIN].waitForExistence(timeout: 5), language.code)
        app.enterPIN("4821")
        sleep(2)
        snapshot(app, "\(language.code)-4-settings")
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
