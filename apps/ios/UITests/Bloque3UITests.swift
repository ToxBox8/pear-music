import XCTest

/// Tests de interfaz del bloque 3 en iOS (orden 13, 3-12-2026), en el simulador y sin red (`-screenshotScenario`).
/// Son los equivalentes de `CabeceraInicioTest`, `EncuestasUiTest`, `ImportarMusicaTest` y `MusicaPropiaShotTest` de
/// Android: la cabecera de Inicio (3-C), «Tu perfil», las encuestas (3-D), «Música propia» (3-E) y la hoja «Importar
/// música» (3-E bis). Nunca se han corrido antes de esta CI: si algo falla es un fallo del test o de la pantalla, y el
/// registro dice cuál. Las capturas con nombre de paridad van a /tmp/jiyu-uitests como en CuentaUITests.
final class Bloque3UITests: XCTestCase {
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
        // Por si el sistema pregunta por las notificaciones: no tapa los toques de los tests.
        addUIInterruptionMonitor(withDescription: "Notificaciones") { alert in
            for t in ["Don’t Allow", "Don't Allow", "No permitir"] where alert.buttons[t].exists { alert.buttons[t].tap(); return true }
            return false
        }
    }

    private func launch(_ scenario: String, ready: String? = nil, readyId: String? = nil) {
        app.launchArguments = ["-screenshotScenario", scenario, "-language", "es", "-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        app.launch()
        if let ready { XCTAssertTrue(any(ready).waitForExistence(timeout: 20), "«\(ready)» no salió en \(scenario)") }
        if let readyId { XCTAssertTrue(id(readyId).waitForExistence(timeout: 20), "«\(readyId)» no salió en \(scenario)") }
    }
    private func any(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
    private func id(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier].firstMatch }
    private func captura(_ nombre: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: Self.out.appendingPathComponent("paridad-\(nombre).png"))
    }
    private func atras() { app.navigationBars.buttons.element(boundBy: 0).tap() }

    // MARK: Cabecera de Inicio y «Tu perfil» (3-C)

    /// Bloque N (DECISIONS 128): el ⋯ de Inicio lleva Ajustes y Cuenta; Pulsos, sólo desde «Tu perfil».
    func testCabeceraDeInicioNoTieneEngranajeYElMenuTieneDosEntradas() {
        launch("73_inicio_cabecera", readyId: "menuInicio")
        XCTAssertTrue(id("botonPerfil").exists, "Tu círculo está en la cabecera")
        XCTAssertFalse(app.buttons["Ajustes"].exists, "Ya no hay engranaje de Ajustes en la cabecera")
        id("menuInicio").tap()
        for t in ["Ajustes", "Cuenta"] {
            XCTAssertTrue(app.buttons[t].waitForExistence(timeout: 5), "El menú ⋯ tiene «\(t)»")
        }
        XCTAssertFalse(app.buttons["Pulsos"].exists, "Pulsos ya no está en el ⋯ de Inicio: sólo desde «Tu perfil»")
        XCTAssertLessThan(app.buttons["Ajustes"].frame.minY, app.buttons["Cuenta"].frame.minY, "Ajustes, encima de Cuenta")
        captura("74_inicio_menu")
    }

    func testMenuInicioAbreCuentaYAtrasVuelveAInicio() {
        launch("73_inicio_cabecera", readyId: "menuInicio")
        id("menuInicio").tap()
        app.buttons["Cuenta"].tap()
        XCTAssertTrue(any("Tus dispositivos").waitForExistence(timeout: 10), "Se ve Cuenta")
        atras()
        XCTAssertTrue(id("menuInicio").waitForExistence(timeout: 5), "Atrás vuelve a Inicio")
    }

    func testElCirculoAbreTuPerfilConCuentaYElSaldoAbrePulsos() {
        launch("73_inicio_cabecera", readyId: "botonPerfil")
        id("botonPerfil").tap()
        XCTAssertTrue(id("perfilConCuenta").waitForExistence(timeout: 10), "Tu perfil con cuenta")
        XCTAssertTrue(id("perfilSaldo").exists, "con el saldo")
        XCTAssertLessThan(id("perfilCuenta").frame.minY, id("perfilSaldo").frame.minY, "Cuenta, encima de Pulsos (DECISIONS 126)")
        XCTAssertTrue(id("estadisticasPerfil").exists, "y Estadísticas (3-E bis)")
        id("perfilSaldo").tap()
        XCTAssertTrue(any("Pulsos").waitForExistence(timeout: 10), "El saldo abre Pulsos")
        atras()
        XCTAssertTrue(id("perfilConCuenta").waitForExistence(timeout: 5), "Atrás vuelve al perfil")
    }

    func testTuPerfilSinCuentaExplicaYOfreceCrearla() {
        launch("76_perfil_sin_cuenta", readyId: "perfilSinCuenta")
        XCTAssertTrue(id("crearCuentaPerfil").exists, "«Crear cuenta»")
        XCTAssertTrue(id("yaTengoCuenta").exists, "y «Ya tengo cuenta»")
        XCTAssertTrue(id("estadisticasPerfil").exists, "Estadísticas también sin cuenta")
        captura("92_perfil_sin_cuenta")
    }

    // MARK: Encuestas (3-D)

    func testLaEncuestaSeAbreConSuLineaAnonimaYSuBotonDeEnviar() {
        launch("81_encuesta", readyId: "encuesta")
        // La línea anónima va arriba (la lista no pinta lo que se sale por arriba): se mira antes de bajar.
        XCTAssertTrue(any("Tus respuestas no van unidas a tu cuenta").exists, "La línea anónima, también al responder")
        captura("81_encuesta")
        // El botón está al final de la lista: se baja hasta que sale. El escenario 81 es «a medias» (las obligatorias
        // contestadas), así que «Enviar» está ENCENDIDO.
        let enviar = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Enviar")).firstMatch
        for _ in 0..<5 where !enviar.exists { app.swipeUp() }
        XCTAssertTrue(enviar.waitForExistence(timeout: 10), "Hay botón de enviar")
        XCTAssertTrue(enviar.isEnabled, "Con las obligatorias contestadas, «Enviar» está encendido")
    }

    /// F-6 de la revisión: iOS vuelve a tener una prueba de que `.disabled(!lista || enviando)` apaga «Enviar». El
    /// escenario 81b es la misma encuesta sin contestar nada.
    func testEnviarEmpiezaApagadoSinLasObligatorias() {
        launch("81b_encuesta_vacia", readyId: "encuesta")
        let enviar = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Enviar")).firstMatch
        for _ in 0..<6 where !enviar.exists { app.swipeUp() }
        XCTAssertTrue(enviar.waitForExistence(timeout: 10), "Hay botón de enviar")
        XCTAssertFalse(enviar.isEnabled, "Sin contestar las obligatorias, «Enviar» está apagado")
        // El pie con el porqué queda justo debajo del botón, tapado por la barra: se baja un poco más.
        app.swipeUp()
        XCTAssertTrue(any("Contesta las preguntas que no dicen «opcional»").waitForExistence(timeout: 5), "Y dice por qué")
    }

    func testLasGraciasDanLosPulsosYVuelven() {
        launch("82_encuesta_gracias", readyId: "graciasEncuesta")
        XCTAssertTrue(any("pulsos más").exists, "Dice los pulsos ganados")
        XCTAssertTrue(app.buttons["Hecho"].waitForExistence(timeout: 10), "Se puede volver con «Hecho»")
        captura("82_encuesta_gracias")
    }

    // MARK: Música propia (3-E)

    func testMusicaPropiaSinNingunaAquiExplicaDondeEstan() {
        launch("84b_musica_propia_ninguna_aqui", ready: "No está en este dispositivo")
        captura("84b_musica_propia_ninguna_aqui")
    }

    func testUnaPlaylistMezcladaMarcaLaQueNoEstaAqui() {
        launch("85_playlist_mezclada_otro_dispositivo", ready: "No está en este dispositivo")
        captura("86_no_esta_aqui")
    }

    func testBibliotecaMusicaPropiaTieneSuFila() {
        launch("83_biblioteca_musica_propia", ready: "Música propia")
        captura("83_biblioteca_musica_propia")
        // 83b (F-13): el + de Biblioteca con «Importar música». No se puede sacar con `-screenshotScenario`: es un menú.
        let mas = app.buttons["Añadir playlist"].firstMatch
        if mas.waitForExistence(timeout: 5) {
            mas.tap()
            if any("Importar música").waitForExistence(timeout: 5) { captura("83b_biblioteca_anadir") }
        }
    }

    /// 89 y 91 (F-13): el menú de una canción propia y «Cambiar portada» de una cualquiera. Son menús: no hay escenario
    /// para ellos. En iOS «Cambiar portada» sólo está en el menú (diferencia aceptada). Si el menú no sale, el test falla.
    func testElMenuDeUnaCancionPropiaYElCambiarPortada() {
        launch("84_musica_propia", ready: "Maqueta del garaje")
        abrirMenu("Maqueta del garaje", "89_menu_cancion_propia")
        XCTAssertTrue(app.buttons["Quitar de la biblioteca"].exists, "El menú de una propia")
        XCTAssertFalse(app.buttons["Añadir al Jam"].exists, "Una propia no va al Jam")
        app.terminate()

        // «Flowers» es la primera de Favoritos: las de más abajo quedan tapadas por el mini reproductor, y la pulsación
        // abría el menú del reproductor.
        launch("06_playlist", ready: "Flowers")
        abrirMenu("Flowers", "91_menu_cancion")
        app.buttons["Cambiar portada"].tap()
        XCTAssertTrue(any("Portada de «Flowers»").waitForExistence(timeout: 5), "«Cambiar portada» pregunta")
        captura("91_cambiar_portada")
    }

    /// Mantiene pulsada la fila de una canción, captura lo que haya y exige que sea su menú y que la canción no empiece a
    /// sonar (DECISIONS 121: antes, si el menú no llegaba a salir, soltar la reproducía). Si falla, deja el árbol de la
    /// pantalla junto a la captura para saber qué pasó.
    private func abrirMenu(_ titulo: String, _ nombre: String) {
        let fila = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", titulo)).firstMatch
        XCTAssertTrue(fila.waitForExistence(timeout: 10), "La fila de «\(titulo)»")
        sleep(1) // la pantalla se abre sola 300 ms después de arrancar: que esté quieta antes de pulsar
        // Sonando, la fila lleva encima el altavoz o la pausa, y el mini reproductor dice su título.
        let marcaSonando = { fila.images["pause.fill"].exists || fila.images["speaker.wave.2.fill"].exists }
        let titulos = { self.app.staticTexts.matching(NSPredicate(format: "label == %@", titulo)).count }
        XCTAssertFalse(marcaSonando(), "«\(titulo)» no suena antes de pulsarla")
        let antes = titulos()
        fila.press(forDuration: 2.0) // 2 s: el simulador de la CI va lento
        // Bloque N: el menú de canción lleva cuatro opciones y «Ver más», donde están «Cambiar portada» y el resto.
        let menu = app.descendants(matching: .any)["menuAbierto"]
        if menu.waitForExistence(timeout: 8), menu.buttons["Ver más"].exists { menu.buttons["Ver más"].tap() }
        let sale = app.buttons["Cambiar portada"].waitForExistence(timeout: 5)
        captura(nombre)
        let suena = marcaSonando() || titulos() > antes
        if !sale || suena {
            try? app.debugDescription.write(to: Self.out.appendingPathComponent("paridad-\(nombre)-arbol.txt"), atomically: true, encoding: .utf8)
            // Lo que vio la app al pulsar, soltar y en la acción (DECISIONS 123), junto a la captura.
            let registro = app.descendants(matching: .any)["registro-pulsaciones"].firstMatch
            let texto = registro.exists ? registro.label : "sin registro"
            try? texto.write(to: Self.out.appendingPathComponent("paridad-\(nombre)-registro.txt"), atomically: true, encoding: .utf8)
            let adjunto = XCTAttachment(string: texto)
            adjunto.name = "registro-pulsaciones-\(nombre)"
            adjunto.lifetime = .keepAlways
            add(adjunto)
        }
        XCTAssertFalse(suena, "Mantener pulsada «\(titulo)» la pone a sonar")
        XCTAssertTrue(sale, "Mantener pulsada «\(titulo)» no abre su menú")
    }

    /// F-10 de la revisión: una carátula de 8000×8000 se reduce a 700 px con ImageIO (sin decodificarla entera) y la app
    /// sigue viva. El escenario fabrica la imagen, la reduce y lo dice en un aviso.
    func testUnaCaratulaEnormeSeReduceSinMorir() {
        launch("ui_caratula_enorme", ready: "Carátula enorme")
        let resultado = any("from 8000×8000")
        XCTAssertTrue(resultado.waitForExistence(timeout: 20), "El aviso dice qué ha salido")
        XCTAssertTrue(resultado.label.contains("OK"), "La carátula de 8000×8000 sale a 700 px o menos: \(resultado.label)")
    }

    func testUnResumenAlAnadirYElAvisoDeSinEspacio() {
        // El resumen es un aviso del sistema (`AppAlert`), no la cápsula del progreso.
        launch("87_resumen_anadir", ready: "canciones añadidas")
        captura("87_resumen_anadir")
        app.terminate()
        launch("87b_sin_espacio", ready: "No hay espacio suficiente")
        captura("87b_sin_espacio")
    }

    // MARK: Importar música (3-E bis)

    func testLaHojaTieneTodasLasOpcionesYCadaGuiaVuelveALaLista() {
        launch("90_importar_musica", readyId: "origen-dispositivo")
        // Bloque N: arriba Spotify, Apple Music, YouTube Music y este dispositivo, en ese orden; lo demás, plegado.
        let arriba = ["spotify", "appleMusic", "youTube", "dispositivo"]
        for o in arriba { XCTAssertTrue(id("origen-\(o)").exists, "Falta la opción «\(o)»") }
        let ys = arriba.map { id("origen-\($0)").frame.minY }
        XCTAssertEqual(ys, ys.sorted(), "Arriba no van en el orden de Android: \(ys)")
        XCTAssertFalse(id("exportarCopia").exists, "«Exportar copia» ya está en Tus datos, no aquí")
        let mas = id("masOpcionesImportar")
        XCTAssertTrue(mas.exists, "Falta «Más opciones»")
        if !id("origen-simpMusic").exists { mas.tap() }
        for o in ["simpMusic", "csv", "copia"] {
            XCTAssertTrue(id("origen-\(o)").waitForExistence(timeout: 5), "En «Más opciones» falta «\(o)»")
        }
        captura("90_importar_musica")
        id("guia-spotify").tap()
        XCTAssertTrue(id("hacerloAhora").waitForExistence(timeout: 5), "El ⓘ abre su guía con «Hacerlo ahora»")
        atras()
        XCTAssertTrue(id("origen-spotify").waitForExistence(timeout: 5), "Atrás vuelve a la lista")
    }

    func testLaGuiaDeYouTubeYSuEnlace() {
        launch("90d_guia_youtube", readyId: "hacerloAhora")
        captura("90d_guia_youtube")
        app.terminate()
        launch("90e_enlace_youtube", ready: "Pegar")
        captura("90e_enlace_youtube")
    }

    func testElResumenCierraConListoYElErrorVaEnSuTarjeta() {
        launch("90f_importar_resumen", readyId: "resultadoHoja")
        XCTAssertFalse(id("origen-dispositivo").exists, "Sin la lista mientras se ve el resumen")
        captura("90f_importar_resumen")
        id("listoImportar").tap()
        XCTAssertTrue(app.sheets.firstMatch.waitForNonExistence(timeout: 5) || !id("resultadoHoja").exists, "«Listo» cierra la hoja")
        app.terminate()
        launch("90g_importar_error", readyId: "errorImportar")
        XCTAssertTrue(any("mezcla").exists, "El error dice qué pasa")
        captura("90g_importar_error")
    }

    func testMoverAConElTemaDeLaApp() {
        launch("46_mover_a", ready: "Mover a…")
        XCTAssertTrue(any("Nueva carpeta").exists, "«Nueva carpeta» sigue en la hoja")
        captura("46_mover_a")
    }
}
