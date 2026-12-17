import XCTest

/// Tests de interfaz del bloque N en iOS (navegación, menús y animaciones; docs/NAVEGACION.md). Los equivalentes de
/// `NavegacionHojasTest` y `MenuPropioTest` de Android. Las capturas van a /tmp/jiyu-uitests como en Bloque3UITests.
///
/// Las «a mitad» no se pueden sacar tocando: XCTest espera a que acabe la animación antes de seguir. Por eso la app,
/// con `-camaraLenta 0.05` (20 veces más lenta) y `-abrirSolo <qué>`, abre la hoja ella sola a los 4 s, y el test va
/// haciendo fotos seguidas (`zoom-<nombre>-NN.png`); en la hoja iOS | Android se elige la de la mitad. El zoom del
/// sistema (iOS 18) no hace caso a la capa: lo frena `-UIAnimationDragCoefficient 20`, el «Slow Animations» del simulador.
final class BloqueNUITests: XCTestCase {
    private var app: XCUIApplication!
    private static let out = URL(fileURLWithPath: "/tmp/jiyu-uitests", isDirectory: true)

    override func tearDown() {
        volcarSiFalla(app)
        super.tearDown()
    }

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(at: Self.out, withIntermediateDirectories: true)
        app = XCUIApplication()
        addUIInterruptionMonitor(withDescription: "Notificaciones") { alert in
            for t in ["Don’t Allow", "Don't Allow", "No permitir"] where alert.buttons[t].exists { alert.buttons[t].tap(); return true }
            return false
        }
    }

    private func launch(_ scenario: String, _ extra: [String] = []) {
        app.launchArguments = ["-screenshotScenario", scenario, "-language", "es", "-AppleLanguages", "(es)", "-AppleLocale", "es_ES"] + extra
        app.launch()
    }
    private func any(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
    private func id(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier].firstMatch }
    private func captura(_ nombre: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: Self.out.appendingPathComponent("paridad-\(nombre).png"))
    }

    /// Fotos seguidas durante `segundos` (una cada ~0,4 s), sin esperar a la app.
    private func rafaga(_ nombre: String, segundos: Double) {
        let fin = Date().addingTimeInterval(segundos)
        var n = 0
        while Date() < fin {
            let png = XCUIScreen.main.screenshot().pngRepresentation
            try? png.write(to: Self.out.appendingPathComponent(String(format: "zoom-%@-%02d.png", nombre, n)))
            n += 1
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTAssertGreaterThan(n, 8, "La ráfaga de \(nombre) sacó muy pocas fotos (\(n))")
    }

    // MARK: El Jam crece desde el + de Biblioteca (no desde el botón de Inicio, que ahí no se ve)

    func testElJamDesdeElMasCreceDesdeElMas() {
        launch("01_biblioteca_cristal", ["-camaraLenta", "0.05", "-UIAnimationDragCoefficient", "20", "-abrirSolo", "jamMas", "-fotoMitad", "YES"])
        // 4 s hasta que se abre y unos 10 s de zoom a cámara lenta.
        rafaga("jam-mas", segundos: 16)
        // Al final, la hoja del Jam está abierta (con la cámara lenta, el texto tarda en llegar).
        XCTAssertTrue(any("Jam").waitForExistence(timeout: 30), "La hoja del Jam no se abrió desde el +")
        captura("bn-jam-desde-mas")
    }

    /// Sin origen (un enlace o un QR), sube como una hoja normal: nunca un zoom desde un botón que no se ve.
    func testElJamSinOrigenSubeComoHoja() {
        launch("01_biblioteca_cristal", ["-camaraLenta", "0.05", "-UIAnimationDragCoefficient", "20", "-abrirSolo", "jamSinOrigen", "-fotoMitad", "YES"])
        rafaga("jam-sin-origen", segundos: 14)
        XCTAssertTrue(any("Jam").waitForExistence(timeout: 30), "La hoja del Jam no se abrió sin origen")
    }

    // MARK: Zoom a mitad en oscuro: el reproductor crece desde el mini

    func testElReproductorCreceDesdeElMiniEnOscuro() {
        launch("02_biblioteca_cristal_oscuro", ["-camaraLenta", "0.05", "-UIAnimationDragCoefficient", "20", "-abrirSolo", "reproductor", "-fotoMitad", "YES"])
        rafaga("reproductor-oscuro", segundos: 16)
        captura("bn-reproductor-oscuro")
    }

    // MARK: Menú de canción (cuatro y «Ver más»), arrastrar una canción desde su menú e «ir a»

    /// Biblioteca › Playlists › «Viaje a la playa» (5 canciones), sin el aviso de ordenar.
    private func abrirViajeALaPlaya() {
        let fila = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Playlists")).firstMatch
        XCTAssertTrue(fila.waitForExistence(timeout: 20), "No está la fila «Playlists»")
        fila.tap()
        let lista = any("Viaje a la playa")
        XCTAssertTrue(lista.waitForExistence(timeout: 10), "No está «Viaje a la playa»")
        lista.tap()
        XCTAssertTrue(any("Levitating").waitForExistence(timeout: 10), "No se abrió «Viaje a la playa»")
        // El aviso de cómo se ordena sale la primera vez (DECISIONS 132): se cierra.
        if id("cerrarAvisoOrdenar").waitForExistence(timeout: 2) { id("cerrarAvisoOrdenar").tap(); sleep(1) }
    }

    private func registro(_ ident: String) -> String {
        let e = id(ident)
        return e.exists ? e.label : "sin registro (\(ident))"
    }

    /// El menú de una canción lleva siempre las cuatro (Reproducir a continuación, Añadir a la cola, favoritos y Añadir
    /// a playlist) y «Ver más», que despliega el resto en el mismo menú; «Ir al artista» pide abrir su perfil (irA).
    /// Como `MenusDosTest` de Android.
    func testElMenuDeUnaCancionLlevaCuatroYVerMas() {
        launch("01_biblioteca_cristal")
        abrirViajeALaPlaya()
        any("Levitating").press(forDuration: 1.2)
        let mas = app.buttons["Ver más"]
        XCTAssertTrue(mas.waitForExistence(timeout: 5), "Mantener pulsada una canción no abre su menú con «Ver más»")
        for t in ["Reproducir a continuación", "Añadir a la cola", "Añadir a playlist"] {
            XCTAssertTrue(app.buttons[t].exists, "Al menú de canción le falta «\(t)»")
        }
        XCTAssertTrue(app.buttons["Añadir a favoritos"].exists || app.buttons["Quitar de favoritos"].exists, "Falta favoritos")
        for t in ["Ir al álbum", "Compartir", "Ordenar"] {
            XCTAssertFalse(app.buttons[t].exists, "«\(t)» va dentro de «Ver más» (o ya no está), no a la vista")
        }
        captura("bn-menu-cancion")
        mas.tap()
        let artista = app.buttons["Ir al artista"]
        XCTAssertTrue(artista.waitForExistence(timeout: 5), "«Ver más» no despliega «Ir al artista»")
        XCTAssertTrue(app.buttons["Ir al álbum"].exists && app.buttons["Compartir"].exists, "«Ver más» no despliega el resto")
        captura("bn-menu-cancion-ver-mas")
        artista.tap()
        sleep(2)
        let ir = registro("ira-registro")
        XCTAssertTrue(ir.contains("artista"), "«Ir al artista» no pide abrir el artista (irA); registro: \(ir)")
        captura("bn-ir-al-artista")
    }

    /// El menú de una canción, congelado a mitad de crecer (`-menuProgreso 0.5`), en claro y en oscuro.
    func testElMenuDeCancionAMitad() {
        for (escenario, nombre) in [("01_biblioteca_cristal", "claro"), ("02_biblioteca_cristal_oscuro", "oscuro")] {
            launch(escenario, ["-menuProgreso", "0.5"])
            abrirViajeALaPlaya()
            any("Levitating").press(forDuration: 1.2)
            sleep(1)
            captura("bn-menu-mitad-\(nombre)")
            app.terminate()
        }
    }

    /// Mantener pulsada una canción y, sin soltar, moverla: el menú se cierra, la fila flota bajo el dedo, se entra en
    /// la edición y al soltar queda en su sitio nuevo. «Hecho» sale. La app hace la foto a mitad (`-fotoMitad`).
    func testUnaCancionSeArrastraDesdeSuMenu() {
        launch("01_biblioteca_cristal", ["-fotoMitad", "YES"])
        abrirViajeALaPlaya()
        // Las dos primeras, que se ven sin desplazar (la cabecera de la playlist es alta).
        let de = any("Levitating"), a = any("Quevedo")
        XCTAssertTrue(de.exists && a.exists, "No se ven «Levitating» y «Quevedo»")
        let antes = de.frame.minY < a.frame.minY
        XCTAssertTrue(antes, "Al empezar, «Levitating» va antes que «Quevedo»")
        let desde = de.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let hasta = a.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        desde.press(forDuration: 0.9, thenDragTo: hasta, withVelocity: .slow, thenHoldForDuration: 1.2)
        sleep(1)
        let log = registro("orden-canciones")
        try? log.write(to: Self.out.appendingPathComponent("bn-arrastre-registro.txt"), atomically: true, encoding: .utf8)
        captura("bn-arrastre-soltada")
        XCTAssertFalse(app.buttons["Ver más"].exists, "El menú sigue abierto tras arrastrar; \(log)")
        XCTAssertTrue(log.contains("coge") && log.contains("suelta"), "La canción no se cogió y soltó desde el menú; \(log)")
        XCTAssertGreaterThan(de.frame.minY, a.frame.minY, "Arrastrar «Levitating» hasta «Quevedo» no la deja debajo; \(log)")
        let hecho = app.buttons["Hecho"].firstMatch
        XCTAssertTrue(hecho.exists, "Arrastrando se entra en la edición, con «Hecho»")
        hecho.tap()
        XCTAssertTrue(hecho.waitForNonExistence(timeout: 5), "«Hecho» no sale de la edición")
    }
}
