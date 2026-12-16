import XCTest

/// SONDA 3 desechable del bloque N: no comprueba nada salvo que la pantalla abre; deja capturas y el registro.
/// La prueba que vale es la del iPhone (el .ipa de la sonda).
final class SondaBNUITests: XCTestCase {
    private let carpeta = "/tmp/jiyu-uitests"
    private func abre() -> XCUIApplication {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: carpeta, withIntermediateDirectories: true)
        let app = XCUIApplication()
        app.launchArguments = ["-sondaBN", "YES", "-language", "es", "-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "fila-E1").firstMatch.waitForExistence(timeout: 20))
        return app
    }
    private func foto(_ n: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(carpeta)/\(n).png"))
    }
    private func nota(_ n: String, _ t: String) {
        try? t.write(toFile: "\(carpeta)/\(n).txt", atomically: true, encoding: .utf8)
    }
    private func fila(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func test1Sonda3() {
        let app = abre()
        foto("3-0-inicio")
        // E: mantener (sale el menú propio), foto, y otra vez mantener y arrastrar a la tercera.
        fila(app, "fila-E1").press(forDuration: 0.8)
        sleep(1); foto("3-E-menu")
        nota("3-E-menu", "menu=\(fila(app, "menu-propio").exists) registro=\(fila(app, "registro").label)")
        if fila(app, "menu-propio").exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap(); sleep(1) }
        nota("3-E-cerrado", "menu=\(fila(app, "menu-propio").exists) registro=\(fila(app, "registro").label)")
        fila(app, "fila-E1").press(forDuration: 0.8, thenDragTo: fila(app, "fila-E3"), withVelocity: .slow, thenHoldForDuration: 0.6)
        sleep(2); foto("3-E-tras-arrastrar")
        nota("3-E", "registro=\(fila(app, "registro").label)")
        // D: lo mismo con el menú del sistema.
        fila(app, "fila-D1").press(forDuration: 1.3, thenDragTo: fila(app, "fila-D3"), withVelocity: .slow, thenHoldForDuration: 1.0)
        sleep(2); foto("3-D-tras-arrastrar")
        nota("3-D", "registro=\(fila(app, "registro").label)")
    }
}
