import XCTest

/// SONDA: capturas del menú propio de iOS (opción E) en claro, oscuro y Neón, con el cristal de iOS 26 y el material de
/// iOS 16–25, «Ver más» abierto y a mitad de crecer. Sólo deja capturas en /tmp/jiyu-uitests.
final class SondaMenuUITests: XCTestCase {
    private let carpeta = "/tmp/jiyu-uitests"
    private func foto(_ extra: [String], _ nombre: String) {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: carpeta, withIntermediateDirectories: true)
        let app = XCUIApplication()
        app.launchArguments = ["-sondaMenu", "YES", "-language", "es", "-AppleLanguages", "(es)", "-AppleLocale", "es_ES"] + extra
        app.launch()
        _ = app.staticTexts["Flowers"].firstMatch.waitForExistence(timeout: 20)
        sleep(2)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(carpeta)/menu-\(nombre).png"))
        app.terminate()
    }

    func test1Galeria() {
        let temas: [(String, [String])] = [
            ("claro", ["-theme", "glass", "-appearance", "light"]),
            ("oscuro", ["-theme", "glass", "-appearance", "dark"]),
            ("neon", ["-theme", "neon", "-appearance", "dark"]),
        ]
        for (n, t) in temas {
            foto(t, "\(n)-ios26")
            foto(t + ["-menuMaterial", "YES"], "\(n)-ios16a25")
        }
        foto(temas[0].1 + ["-menuMas", "YES"], "claro-ios26-ver-mas")
        foto(temas[1].1 + ["-menuMas", "YES"], "oscuro-ios26-ver-mas")
        foto(temas[0].1 + ["-menuProgreso", "0.5"], "claro-ios26-creciendo-mitad")
        foto(temas[1].1 + ["-menuProgreso", "0.5"], "oscuro-ios26-creciendo-mitad")
    }
}
