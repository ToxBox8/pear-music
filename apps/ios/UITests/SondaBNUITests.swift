import XCTest

/// SONDA desechable del bloque N: no comprueba nada salvo que la pantalla abre; deja capturas y el registro.
/// En el simulador el arrastre tras el menú no es fiable: la prueba que vale es la del iPhone (el .ipa de la sonda).
final class SondaBNUITests: XCTestCase {
    private let carpeta = "/tmp/jiyu-uitests"
    private func abre() -> XCUIApplication {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: carpeta, withIntermediateDirectories: true)
        let app = XCUIApplication()
        app.launchArguments = ["-sondaBN", "YES", "-language", "es", "-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        app.launch()
        XCTAssertTrue(app.buttons["fila-A1"].waitForExistence(timeout: 20))
        return app
    }
    private func foto(_ n: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(carpeta)/\(n).png"))
    }
    private func nota(_ n: String, _ t: String) {
        try? t.write(toFile: "\(carpeta)/\(n).txt", atomically: true, encoding: .utf8)
    }

    /// Mismo gesto en los tres grupos: mantener 1,3 s y arrastrar a la tercera fila.
    func test1MenuYArrastre() {
        let app = abre()
        for g in ["A", "B", "C"] {
            let uno = app.buttons["fila-\(g)1"], tres = app.buttons["fila-\(g)3"]
            if !uno.isHittable { app.swipeUp() }
            uno.press(forDuration: 1.3, thenDragTo: tres, withVelocity: .slow, thenHoldForDuration: 1.0)
            sleep(2); foto("1-\(g)-tras-arrastrar")
            nota("1-\(g)", "menu=\(app.buttons["Ver más"].exists) registro=\(app.staticTexts["registro"].label)")
            if app.buttons["Ver más"].exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap(); sleep(1) }
        }
    }
}
