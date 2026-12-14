import XCTest

/// SONDA desechable del bloque N: no comprueba nada salvo que la pantalla abre; deja capturas y el registro.
final class SondaBNUITests: XCTestCase {
    private let carpeta = "/tmp/jiyu-uitests"
    private func abre() -> XCUIApplication {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: carpeta, withIntermediateDirectories: true)
        let app = XCUIApplication()
        app.launchArguments = ["-sondaBN", "YES", "-language", "es", "-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        app.launch()
        XCTAssertTrue(app.buttons["fila-Uno"].waitForExistence(timeout: 20))
        return app
    }
    private func foto(_ n: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(carpeta)/\(n).png"))
    }
    private func nota(_ n: String, _ t: String) {
        try? t.write(toFile: "\(carpeta)/\(n).txt", atomically: true, encoding: .utf8)
    }

    func test1MenuYArrastre() {
        let app = abre()
        let uno = app.buttons["fila-Uno"], cuatro = app.buttons["fila-Cuatro"]
        uno.press(forDuration: 1.3)
        sleep(1); foto("1a-menu")
        nota("1a", "menu=\(app.buttons["Ver más"].exists) registro=\(app.staticTexts["registro"].label)")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92)).tap()
        sleep(1)
        uno.press(forDuration: 1.3, thenDragTo: cuatro, withVelocity: .slow, thenHoldForDuration: 1.0)
        sleep(2); foto("1b-tras-arrastrar")
        nota("1b", "menu=\(app.buttons["Ver más"].exists) registro=\(app.staticTexts["registro"].label)")
    }

    func test2Zoom() {
        let app = abre()
        foto("2a-antes")
        for vuelta in 1...2 {
            app.buttons["abrir"].tap()
            sleep(2); foto("2b-hoja-\(vuelta)")
            if vuelta == 1 {
                app.buttons["Cerrar"].tap()
            } else {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
                    .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
            }
            sleep(2); foto("2c-cerrada-\(vuelta)")
            let b = app.buttons["abrir"]
            nota("2c-\(vuelta)", "existe=\(b.exists) tocable=\(b.exists && b.isHittable) marco=\(b.exists ? "\(b.frame)" : "-")")
        }
    }
}
