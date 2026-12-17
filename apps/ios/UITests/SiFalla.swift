import XCTest

/// Si un test falla, deja en /tmp/jiyu-uitests/fallo-<test>.png y .txt lo que se veía y el árbol de la pantalla, para
/// saber por qué sin repetirlo (el registro de xcodebuild no lo trae).
extension XCTestCase {
    func volcarSiFalla(_ app: XCUIApplication?) {
        guard let app, let run = testRun, run.failureCount + run.unexpectedExceptionCount > 0, app.state == .runningForeground else { return }
        let carpeta = URL(fileURLWithPath: "/tmp/jiyu-uitests", isDirectory: true)
        try? FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let nombre = "fallo-" + name.replacingOccurrences(of: "-[LibreMusicUITests.", with: "")
            .replacingOccurrences(of: "]", with: "").replacingOccurrences(of: " ", with: "-")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: carpeta.appendingPathComponent(nombre + ".png"))
        try? app.debugDescription.write(to: carpeta.appendingPathComponent(nombre + ".txt"), atomically: true, encoding: .utf8)
    }
}
