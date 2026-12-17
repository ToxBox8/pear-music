import XCTest

/// Tests de interfaz de la Biblioteca en el simulador (CI: job «uitests» de ios.yml; `scripts/uitests.sh`).
/// Abren la app con los datos de ejemplo de las capturas (`-screenshotScenario`, sin red ni library.json) y hacen
/// lo mismo que una persona: tocar, escribir, mantener pulsado y arrastrar. Cada paso deja una captura y, al
/// final, un `.txt` con lo que se ve, en `/tmp/jiyu-uitests` (la CI lo sube como artefacto).
/// Nacen de la revisión del bloque 1 (docs/revision/v3-bloque-1.md): en el iPhone no se podían crear playlists ni
/// ordenar «Tu música», y ningún test lo veía porque iOS no tenía tests de interfaz.
final class BibliotecaUITests: XCTestCase {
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

    /// `ready`: un texto que tiene que verse cuando la pantalla del escenario ya está.
    private func launch(_ scenario: String, ready: String = "Tu música") {
        app.launchArguments = ["-screenshotScenario", scenario, "-language", "es", "-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        app.launch()
        XCTAssertTrue(any(ready).waitForExistence(timeout: 20), "La pantalla del escenario \(scenario) no llegó a salir")
    }

    // MARK: Ayudas

    /// El primer elemento, del tipo que sea, cuyo texto contiene `text`.
    private func any(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func button(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func shot(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? png.write(to: Self.out.appendingPathComponent("\(self.name.filter { $0.isLetter || $0.isNumber })-\(name).png"))
    }

    private func note(_ name: String, _ text: String) {
        try? text.write(to: Self.out.appendingPathComponent("\(self.name.filter { $0.isLetter || $0.isNumber })-\(name).txt"),
                        atomically: true, encoding: .utf8)
    }

    /// Los textos dados, de arriba abajo según su posición en pantalla.
    private func vertical(_ labels: [String]) -> [String] {
        labels.filter { any($0).exists }.sorted { any($0).frame.minY < any($1).frame.minY }
    }

    /// Las celdas de una cuadrícula en orden de lectura (fila a fila, de izquierda a derecha).
    private func reading(_ labels: [String]) -> [String] {
        labels.filter { any($0).exists }.sorted {
            let a = any($0).frame, b = any($1).frame
            return abs(a.minY - b.minY) > 40 ? a.minY < b.minY : a.minX < b.minX
        }
    }

    /// Una opción del menú abierto (no de la pantalla de detrás, donde el lápiz también se llama «Ordenar»).
    private func enMenu(_ t: String) -> XCUIElement {
        app.descendants(matching: .any)["menuAbierto"].buttons[t]
    }

    private func openPlaylists() {
        let row = button("Playlists")
        XCTAssertTrue(row.waitForExistence(timeout: 5), "No está la fila «Playlists» de Tu música")
        row.tap()
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 5), "No se abrió Tu música › Playlists")
    }

    /// Vuelve a la pantalla anterior: con el botón de la barra si lo hay; si no, deslizando desde el borde.
    private func back() {
        let bar = app.navigationBars.buttons.element(boundBy: 0)
        if bar.exists && bar.isHittable { bar.tap() } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
        }
        sleep(1)
    }

    /// Escribe el nombre en el aviso y pulsa «Crear». Comprueba de paso que «Crear» está apagado con el nombre vacío.
    private func typeName(_ name: String, pressCreate: Bool = true) {
        let field = app.textFields.firstMatch
        let appeared = field.waitForExistence(timeout: 5)
        XCTAssertTrue(appeared, "No salió dónde escribir el nombre")
        guard appeared else { return }
        let create = app.buttons["Crear"]
        XCTAssertTrue(create.waitForExistence(timeout: 3), "No hay botón «Crear»")
        XCTAssertFalse(create.isEnabled, "«Crear» tiene que estar apagado con el nombre vacío")
        field.tap()
        field.typeText(name)
        XCTAssertTrue(create.isEnabled, "«Crear» está apagado con el nombre escrito")
        if pressCreate { create.tap() }
    }

    /// La playlist recién creada se abre: se ve su nombre y, vacía, sólo «Añadir canciones» (DECISIONS 129).
    private func assertOpened(_ name: String) {
        let empty = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Añadir canciones")).firstMatch
            .waitForExistence(timeout: 5)
        shot("abierta")
        XCTAssertTrue(empty && any(name).exists, "Al crear «\(name)» no se abre la playlist")
    }

    // MARK: a) Crear una playlist (pieza 1: se abre al crearla)

    /// Biblioteca › + › Nueva playlist › nombre › Crear. Se abre, y al volver sale en Tu música › Playlists.
    func testCrearPlaylistDesdeElMas() {
        launch("01_biblioteca_cristal")
        let plus = app.buttons["Añadir playlist"]
        XCTAssertTrue(plus.waitForExistence(timeout: 5), "No está el botón +")
        plus.tap()
        shot("1-menu")
        let item = app.buttons["Nueva playlist"]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "El menú del + no tiene «Nueva playlist»")
        item.tap()
        typeName("Prueba UI")
        assertOpened("Prueba UI")
        back()
        openPlaylists()
        let created = any("Prueba UI").waitForExistence(timeout: 5)
        shot("5-playlists")
        note("arbol", app.debugDescription)
        XCTAssertTrue(created, "La playlist «Prueba UI» no sale en Tu música › Playlists")
    }

    /// Lo que hace casi todo el mundo: escribir el nombre y pulsar Intro en el teclado, sin tocar «Crear».
    func testCrearPlaylistConIntro() {
        launch("01_biblioteca_cristal")
        app.buttons["Añadir playlist"].tap()
        let item = app.buttons["Nueva playlist"]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "El menú del + no tiene «Nueva playlist»")
        item.tap()
        typeName("Con intro", pressCreate: false)
        app.textFields.firstMatch.typeText("\n")
        sleep(2)
        shot("1-despues-de-intro")
        // Si el aviso sigue abierto, Intro no hizo nada: tampoco vale (hay que poder crear sin soltar el teclado).
        XCTAssertFalse(app.buttons["Crear"].exists, "Intro no cierra el aviso de «Nueva playlist»")
        if app.buttons["Cancelar"].exists { app.buttons["Cancelar"].tap() }
        assertOpened("Con intro")
    }

    /// En Tu música › Playlists: + › Nueva playlist. Se abre, y al volver está en la cuadrícula.
    func testCrearPlaylistDesdePlaylists() {
        launch("01_biblioteca_cristal")
        openPlaylists()
        let plus = app.buttons["Nueva playlist o carpeta"]
        XCTAssertTrue(plus.waitForExistence(timeout: 5), "Playlists no tiene el botón +")
        plus.tap()
        let item = app.buttons["Nueva playlist"]
        let offered = item.waitForExistence(timeout: 5)
        shot("1-menu")
        XCTAssertTrue(offered, "El + de Playlists no ofrece «Nueva playlist»")
        guard offered else { return }
        item.tap()
        typeName("Desde Playlists")
        assertOpened("Desde Playlists")
        back()
        let created = any("Desde Playlists").waitForExistence(timeout: 5)
        shot("2-despues")
        XCTAssertTrue(created, "La playlist «Desde Playlists» no sale en la cuadrícula")
    }

    /// Dentro de una carpeta: + › Nueva playlist aquí.
    func testCrearPlaylistDentroDeUnaCarpeta() {
        launch("45_carpeta", ready: "Gimnasio")
        XCTAssertTrue(app.navigationBars["Gimnasio"].waitForExistence(timeout: 10), "No se abrió la carpeta Gimnasio")
        let plus = app.buttons["Nueva playlist o carpeta"]
        XCTAssertTrue(plus.waitForExistence(timeout: 5), "La carpeta no tiene el botón +")
        plus.tap()
        let item = app.buttons["Nueva playlist aquí"]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "El + no tiene «Nueva playlist aquí»")
        item.tap()
        typeName("Prueba dentro")
        assertOpened("Prueba dentro")
        back()
        let created = any("Prueba dentro").waitForExistence(timeout: 5)
        shot("2-despues")
        note("arbol", app.debugDescription)
        XCTAssertTrue(created, "La playlist «Prueba dentro» no sale en la carpeta")
    }

    /// Tu música › Playlists: + › Nueva carpeta. La carpeta aparece en la cuadrícula (y no se abre nada).
    func testCrearCarpetaDesdePlaylists() {
        launch("01_biblioteca_cristal")
        openPlaylists()
        app.buttons["Nueva playlist o carpeta"].tap()
        let item = app.buttons["Nueva carpeta"]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "El + de Playlists no ofrece «Nueva carpeta»")
        item.tap()
        typeName("Verano")
        let created = any("Carpeta Verano").waitForExistence(timeout: 5)
        shot("1-despues")
        XCTAssertTrue(created, "La carpeta «Verano» no sale en la cuadrícula")
        XCTAssertTrue(app.navigationBars["Playlists"].exists, "Crear una carpeta no tiene que salir de Playlists")
    }

    // MARK: b) Ordenar los apartados de «Tu música»

    private let sections = ["Playlists", "Tus álbumes", "Canciones", "Artistas", "Recientes", "Estadísticas"]

    /// Biblioteca › ⋯ › «Editar categorías» (bloque N): casillas para ver o esconder cada sección y un asa para
    /// ordenarlas. «Hecho», en el sitio del + y del ⋯, sale. Como `MenusDosTest` de Android.
    private func editarCategorias() {
        let mas = app.buttons["bibliotecaMas"]
        XCTAssertTrue(mas.waitForExistence(timeout: 5), "No está el ⋯ de Biblioteca")
        mas.tap()
        let item = app.buttons["Editar categorías"]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "El ⋯ de Biblioteca no ofrece «Editar categorías»")
        item.tap()
        XCTAssertTrue(app.buttons["bibliotecaHecho"].waitForExistence(timeout: 5), "«Editar categorías» no entra en la edición")
    }

    /// La casilla de una sección (botón con su nombre y «Se ve» / «No se ve»).
    private func casilla(_ titulo: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ AND (value == %@ OR value == %@)", titulo, "Se ve", "No se ve")).firstMatch
    }

    /// El ⋯ de Biblioteca lleva lo de Android: Editar fijados, Editar categorías, Ajustes y Cuenta. Una sección se
    /// esconde y vuelve, y siempre queda una a la vista.
    func testEditarCategoriasEscondeYVuelve() {
        launch("01_biblioteca_cristal")
        app.buttons["bibliotecaMas"].tap()
        for item in ["Editar fijados", "Editar categorías", "Ajustes", "Cuenta"] {
            XCTAssertTrue(app.buttons[item].waitForExistence(timeout: 3), "Al ⋯ de Biblioteca le falta «\(item)»")
        }
        shot("0-menu")
        app.buttons["Editar categorías"].tap()
        XCTAssertTrue(app.buttons["bibliotecaHecho"].waitForExistence(timeout: 5), "«Editar categorías» no entra en la edición")
        let artistas = casilla("Artistas")
        XCTAssertTrue(artistas.waitForExistence(timeout: 3), "La sección «Artistas» no tiene casilla")
        XCTAssertEqual(artistas.value as? String, "Se ve")
        artistas.tap()
        XCTAssertEqual(casilla("Artistas").value as? String, "No se ve", "Tocar la casilla no esconde «Artistas»")
        shot("1-escondida")
        app.buttons["bibliotecaHecho"].tap()
        sleep(1)
        XCTAssertFalse(button("Artistas").exists, "«Artistas» escondida sigue en «Tu música»")
        editarCategorias()
        XCTAssertEqual(casilla("Artistas").value as? String, "No se ve", "Al volver a editar, «Artistas» no sale apagada")
        casilla("Artistas").tap()
        app.buttons["bibliotecaHecho"].tap()
        XCTAssertTrue(button("Artistas").waitForExistence(timeout: 5), "«Artistas» no vuelve a «Tu música»")
    }

    /// Mantener pulsado un apartado de «Tu música» entra directo en la edición, sin menú y sin abrirlo (DECISIONS 128).
    func testMantenerPulsadoUnApartadoEntraEnLaEdicion() {
        launch("01_biblioteca_cristal")
        any("Canciones").press(forDuration: 1.2)
        let editing = app.buttons["bibliotecaHecho"].waitForExistence(timeout: 3)
        shot("1-editando")
        XCTAssertTrue(editing, "Mantener pulsado un apartado no entra en «Editar categorías»")
        XCTAssertFalse(app.navigationBars["Canciones"].exists, "Mantener pulsado no puede abrir el apartado")
    }

    /// Arrastrar el asa (≡) de «Playlists» hasta la fila de «Canciones» la deja debajo; las escondidas no pierden su
    /// sitio. El asa no es un elemento de accesibilidad: va a la derecha de la fila, por coordenadas.
    func testEditarCategoriasArrastrandoElAsa() {
        launch("01_biblioteca_cristal")
        editarCategorias()
        let de = casilla("Playlists"), a = casilla("Canciones")
        XCTAssertTrue(de.waitForExistence(timeout: 3) && a.exists, "No están las casillas de «Playlists» y «Canciones»")
        let x = app.frame.maxX - 40
        let asa = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: de.frame.midY))
        let destino = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: a.frame.midY + 6))
        asa.press(forDuration: 0.2, thenDragTo: destino, withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(1)
        shot("1-arrastrado")
        app.buttons["bibliotecaHecho"].tap()
        sleep(1)
        let after = vertical(sections)
        note("despues", after.joined(separator: "\n"))
        XCTAssertLessThan(after.firstIndex(of: "Canciones") ?? 99, after.firstIndex(of: "Playlists") ?? -1,
                          "Arrastrar el asa de «Playlists» hasta «Canciones» no la deja debajo; ahora \(after)")
    }

    // MARK: Cuadrícula de Playlists: menú (pieza 2) y modo «Ordenar» (pieza 3)

    /// Desde el 3-E bis (DECISIONS 111) Descargadas y Favoritos son filas de Tu música, no portadas de Playlists.
    private let lists = ["Noche", "Viaje a la playa", "Para correr"]

    private func center(_ name: String) -> XCUICoordinate {
        any(name).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
    }

    /// Coge la portada de `name` (dedo quieto más de 0,2 s) y la lleva despacio hasta `to`.
    private func holdAndDrag(_ name: String, to: XCUICoordinate, hold: TimeInterval = 0.5) {
        center(name).press(forDuration: hold, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.5)
        sleep(1)
    }

    /// El registro del arrastre que deja la app en los tests (`OrderDebugLabel`): si el gesto se pidió, si arrancó,
    /// por qué no y con cuántas celdas medidas.
    private func orderLog(_ id: String = "orden-registro") -> String {
        let e = app.descendants(matching: .any).matching(identifier: id).firstMatch
        return e.exists ? "registro: \(e.label)" : "registro: no hay (\(id))"
    }

    /// Si `name` queda bajo el mini reproductor o la barra de pestañas, sube la lista hasta dejarla por encima, para
    /// que la pulsación caiga en la portada.
    private func liftAboveBars(_ name: String) {
        let bottom = (app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame.minY : app.frame.height - 90) - 90
        let over = any(name).frame.maxY - bottom
        guard over > 0 else { return }
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -(over + 40))), withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(1)
    }


    /// El lápiz junto al ⋯ (o en Fijados): tiene que estar, llamarse «Ordenar» y entrar en el modo.
    private func tapPencil(_ where_: String) {
        let pencil = app.buttons["lapiz-ordenar"].firstMatch
        XCTAssertTrue(pencil.waitForExistence(timeout: 5), "No hay lápiz en \(where_)")
        XCTAssertEqual(pencil.label, "Ordenar", "El lápiz de \(where_) no se llama «Ordenar» para VoiceOver")
        pencil.tap()
        XCTAssertTrue(app.buttons["Hecho"].firstMatch.waitForExistence(timeout: 5), "El lápiz de \(where_) no entra en «Ordenar»")
        XCTAssertFalse(app.buttons["lapiz-ordenar"].firstMatch.exists, "Ordenando, el lápiz de \(where_) tiene que irse")
    }

    /// Entra en «Ordenar» con el lápiz (bloque N: «Ordenar» ya no está en los menús, DECISIONS 132).
    private func startOrdering() {
        let pencil = app.buttons["lapiz-ordenar"].firstMatch
        XCTAssertTrue(pencil.waitForExistence(timeout: 5), "No está el lápiz para entrar en «Ordenar»")
        pencil.tap()
        XCTAssertTrue(app.buttons["Hecho"].firstMatch.waitForExistence(timeout: 5), "El lápiz no entra en el modo de ordenar")
    }

    /// Mantener pulsado `name` (sale su menú) y, sin soltar, mover el dedo `dy` puntos: el menú se cierra, la portada
    /// flota bajo el dedo y se entra en la edición (menú propio E, DECISIONS 131). Devuelve si salió el menú antes.
    @discardableResult
    private func arrastrarDesdeElMenu(_ name: String, to: XCUICoordinate? = nil, dy: CGFloat = 14) -> Bool {
        let desde = center(name)
        let destino = to ?? desde.withOffset(CGVector(dx: 0, dy: dy))
        note("puntos-\(name.filter { $0.isLetter })", "\(desde.screenPoint) -> \(destino.screenPoint)")
        desde.press(forDuration: 0.9, thenDragTo: destino, withVelocity: .slow, thenHoldForDuration: 0.4)
        sleep(1)
        let menu = app.descendants(matching: .any)["menu-propio"].firstMatch
        note("menu-\(name.filter { $0.isLetter })", menu.exists ? menu.label : "sin registro del menú")
        return menu.exists && menu.label.contains("abierto")
    }

    /// Mantener pulsada una portada abre su menú, completo, y nada más: al cerrarlo la portada sigue igual y no
    /// se ha entrado en ningún modo.
    func testMenuDeUnaPortadaYCerrarlo() {
        launch("01_biblioteca_cristal")
        openPlaylists()
        XCTAssertTrue(any("Noche").waitForExistence(timeout: 5))
        shot("1-antes")
        any("Noche").press(forDuration: 1.2)
        let menu = app.buttons["Mover a…"].waitForExistence(timeout: 3)
        shot("2-menu")
        XCTAssertTrue(menu, "Mantener pulsada una portada no abre su menú")
        for item in ["Abrir", "Mover a…", "Fijar arriba", "Editar", "Eliminar…"] {
            XCTAssertTrue(app.buttons[item].exists, "Al menú de una playlist le falta «\(item)»")
        }
        XCTAssertFalse(enMenu("Ordenar").exists, "«Ordenar» ya no va en el menú de una playlist (DECISIONS 132)")
        // Cerrar tocando fuera del menú.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.62)).tap()
        XCTAssertTrue(app.buttons["Mover a…"].waitForNonExistence(timeout: 5), "El menú no se cierra al tocar fuera")
        sleep(2)
        shot("3-cerrado")
        note("arbol", app.debugDescription)
        XCTAssertFalse(app.buttons["Hecho"].exists, "Mantener pulsado sólo abre el menú: no entra en «Ordenar»")
        XCTAssertTrue(app.navigationBars["Playlists"].exists, "Mantener pulsado no puede abrir la playlist")
    }

    /// Menú de una playlist › Eliminar… › la misma confirmación que en Ajustes › Eliminar.
    func testEliminarPlaylistDesdeSuMenu() {
        launch("01_biblioteca_cristal")
        openPlaylists()
        XCTAssertTrue(any("Noche").waitForExistence(timeout: 5))
        any("Noche").press(forDuration: 1.2)
        let item = app.buttons["Eliminar…"]
        XCTAssertTrue(item.waitForExistence(timeout: 3), "El menú de una playlist no ofrece «Eliminar…»")
        item.tap()
        let asked = any("¿Eliminar «Noche»?").waitForExistence(timeout: 5)
        shot("1-confirmacion")
        XCTAssertTrue(asked, "«Eliminar…» no pide confirmación")
        XCTAssertTrue(any("No se puede deshacer").exists, "La confirmación no es la de Ajustes")
        // Cancelar no borra nada.
        app.buttons["Cancelar"].tap()
        sleep(1)
        XCTAssertTrue(any("Noche").exists, "Cancelar ha borrado la playlist")
        any("Noche").press(forDuration: 1.2)
        app.buttons["Eliminar…"].tap()
        XCTAssertTrue(any("¿Eliminar «Noche»?").waitForExistence(timeout: 5))
        app.buttons["Eliminar"].tap()
        let gone = any("Noche").waitForNonExistence(timeout: 5)
        shot("2-eliminada")
        XCTAssertTrue(gone, "«Eliminar» no quita la playlist de la cuadrícula")
    }

    /// Mantener pulsada una portada abre su menú y, sin soltar, moverla cierra el menú, la deja flotando y entra en el
    /// modo de ordenar (bloque N, DECISIONS 131): sin barra, sin buscador, y tocar una portada no la abre.
    func testUnaPortadaSeArrastraDesdeSuMenu() {
        launch("01_biblioteca_cristal")
        openPlaylists()
        XCTAssertTrue(any("Noche").waitForExistence(timeout: 5))
        liftAboveBars("Noche")
        let before = reading(lists)
        arrastrarDesdeElMenu(before[0], to: center(before[1]))
        let editing = app.buttons["Hecho"].firstMatch.waitForExistence(timeout: 5)
        shot("1-ordenando")
        let log = orderLog()
        note("registro", log)
        XCTAssertTrue(editing, "Arrastrar desde el menú no entra en el modo de ordenar; \(log)")
        XCTAssertFalse(app.buttons["Mover a…"].exists, "El menú sigue abierto tras arrastrar")
        XCTAssertTrue(app.navigationBars["Ordenar"].exists, "El título del modo no es «Ordenar»")
        XCTAssertEqual(app.searchFields.count, 0, "El buscador sale mientras se ordena")
        let after = reading(lists)
        note("orden", "antes \(before)\ndespués \(after)")
        XCTAssertEqual(after.firstIndex(of: before[0]), 1, "Arrastrar «\(before[0])» desde su menú no la deja en el sitio de «\(before[1])»; \(after); \(log)")
        any(before[1]).tap()
        sleep(1)
        XCTAssertTrue(app.navigationBars["Ordenar"].exists, "Tocar una portada en «Ordenar» la abre")
        app.buttons["Hecho"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 5), "«Hecho» no sale del modo de ordenar")
    }

    /// Modo «Ordenar»: el dedo quieto un momento sobre «Noche» la coge entera y, llevada al sitio de «Viaje a la
    /// playa» (su vecina, lejos de los bordes), cambia el orden.
    func testOrdenarPlaylistsArrastrando() {
        launch("01_biblioteca_cristal")
        openPlaylists()
        XCTAssertTrue(any("Noche").waitForExistence(timeout: 5))
        let before = reading(lists)
        note("1-antes", before.joined(separator: "\n"))
        startOrdering()
        shot("1-ordenando")
        holdAndDrag("Noche", to: center("Viaje a la playa"))
        shot("2-arrastrada")
        let log = orderLog()
        note("registro", log)
        app.buttons["Hecho"].tap()
        sleep(1)
        let after = reading(lists)
        shot("3-despues")
        note("2-despues", after.joined(separator: "\n"))
        XCTAssertEqual(after.firstIndex(of: "Noche"), before.firstIndex(of: "Viaje a la playa"),
                       "Arrastrar «Noche» al sitio de «Viaje a la playa» no la deja ahí; antes \(before), después \(after); \(log)")
        XCTAssertEqual(Set(after), Set(before), "Al ordenar se ha perdido alguna portada")
    }

    /// Modo «Ordenar»: deslizar sin esperar desplaza la lista y no coge ninguna portada.
    func testOrdenarDeslizarNoCogeLaPortada() {
        launch("01_biblioteca_cristal")
        openPlaylists()
        XCTAssertTrue(any("Noche").waitForExistence(timeout: 5))
        startOrdering()
        let before = reading(lists)
        center("Noche").press(forDuration: 0.02, thenDragTo: center("Viaje a la playa"), withVelocity: .fast, thenHoldForDuration: 0.3)
        sleep(1)
        // Volver arriba, por si la lista se ha desplazado.
        app.swipeDown()
        sleep(1)
        let after = reading(lists)
        note("despues", "antes: \(before)\ndespués: \(after)")
        XCTAssertEqual(after, before, "Deslizar sin esperar ha movido una portada")
    }

    /// Modo «Ordenar» con muchas playlists: coger la primera y dejar el dedo cerca del borde de abajo desplaza la
    /// lista sola, y la portada llega a lo que no se veía.
    func testOrdenarDesplazamientoAlBorde() {
        // «Lista 01» está abajo, fuera de la pantalla (por eso sirve): se espera a la cuadrícula.
        launch("ui_muchas_playlists", ready: "Lista 24")
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 10), "No se abrió Playlists")
        startOrdering()
        // La primera portada es siempre «Lista 24». (Antes se buscaba leyendo las 29 portadas, que en la CI tardaba
        // de 2 a 5 minutos con la app parada en «Ordenar» antes del gesto.)
        let first = "Lista 24"
        XCTAssertTrue(any(first).isHittable, "«Lista 24» no está arriba al entrar en «Ordenar»")
        let farName = "Lista 01"
        let wasVisible = any(farName).exists && any(farName).isHittable
        let y0 = any(first).frame.minY
        // El borde de abajo de lo que se ve: encima de la barra de pestañas y del mini reproductor.
        let bottom = app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame.minY : app.frame.height - 90
        let edge = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.width * 0.3, dy: bottom - 40))
        shot("1-antes")
        // 1 s quieto (la app pide 0,2 s): con margen para una máquina lenta.
        center(first).press(forDuration: 1.0, thenDragTo: edge, withVelocity: .slow, thenHoldForDuration: 4)
        sleep(1)
        shot("2-al-borde")
        let log = orderLog()
        note("registro", log)
        note("arbol", app.debugDescription)
        XCTAssertTrue(app.navigationBars["Ordenar"].exists, "Se ha salido del modo de ordenar")
        // Dos fallos distintos: que la portada no se haya cogido (sigue en su sitio) o que, cogida, la lista no baje.
        let stayed = any(first).isHittable && abs(any(first).frame.minY - y0) < 2 && any("Lista 23").isHittable
        XCTAssertFalse(stayed, "«Lista 24» sigue en su sitio (\(y0)): la portada no se ha cogido o la lista no se ha movido nada; \(log)")
        // La lista ha bajado: la primera fila ya no está arriba del todo.
        XCTAssertFalse(any("Lista 24").isHittable && any("Lista 23").isHittable,
                       "Con el dedo cerca del borde de abajo, la lista no se desplaza sola; \(log)")
        XCTAssertFalse(wasVisible, "«\(farName)» ya se veía al empezar: el test no prueba nada")
    }

    private var many: [String] { (1...24).map { String(format: "Lista %02d", $0) } }

    /// La «Lista NN» que se ve más cerca del centro de la pantalla (o la más baja, con `lowest`).
    private func visibleList(lowest: Bool = false) -> String? {
        let mid = app.frame.midY
        let seen = many.filter { any($0).exists && any($0).isHittable }
        return lowest ? seen.max { any($0).frame.minY < any($1).frame.minY }
                      : seen.min { abs(any($0).frame.midY - mid) < abs(any($1).frame.midY - mid) }
    }

    /// Entrar y salir de «Ordenar» con la lista bajada no la lleva arriba: lo que se veía sigue a la vista y casi en
    /// el mismo sitio (cambia sólo lo que ocupan el buscador y la ayuda).
    func testOrdenarNoLlevaLaListaArriba() {
        launch("ui_muchas_playlists", ready: "Lista 24")
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 10), "No se abrió Playlists")
        app.swipeUp()
        app.swipeUp()
        sleep(1)
        guard let name = visibleList() else { return XCTFail("Tras desplazar no se ve ninguna «Lista NN»") }
        let y0 = any(name).frame.minY
        XCTAssertFalse(any("Lista 24").isHittable, "La lista no ha bajado: el test no prueba nada")
        shot("1-bajada")
        startOrdering()
        sleep(1)
        shot("2-ordenando")
        XCTAssertTrue(any(name).exists && any(name).isHittable, "Al entrar en «Ordenar» «\(name)» ya no se ve: la lista ha vuelto arriba")
        XCTAssertLessThan(abs(any(name).frame.minY - y0), 120, "Al entrar en «Ordenar» la lista salta (\(y0) → \(any(name).frame.minY))")
        XCTAssertFalse(any("Lista 24").isHittable, "Al entrar en «Ordenar» la lista vuelve arriba")
        app.buttons["Hecho"].tap()
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 5), "«Hecho» no sale del modo de ordenar")
        sleep(1)
        shot("3-fuera")
        XCTAssertTrue(any(name).exists && any(name).isHittable, "Al salir de «Ordenar» «\(name)» ya no se ve: la lista ha vuelto arriba")
        XCTAssertLessThan(abs(any(name).frame.minY - y0), 120, "Al salir de «Ordenar» la lista salta (\(y0) → \(any(name).frame.minY))")
    }

    /// Arrastrar desde el menú una portada de abajo: esa portada sigue a la vista.
    func testOrdenarDesdeElMenuDejaLaPortadaALaVista() {
        launch("ui_muchas_playlists", ready: "Lista 24")
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 10), "No se abrió Playlists")
        app.swipeUp()
        sleep(1)
        guard let name = visibleList(lowest: true) else { return XCTFail("Tras desplazar no se ve ninguna «Lista NN»") }
        // La más baja puede quedar bajo la barra de pestañas: se sube lo justo para pulsarla a ella y no a la barra.
        liftAboveBars(name)
        arrastrarDesdeElMenu(name)
        XCTAssertTrue(app.buttons["Hecho"].firstMatch.waitForExistence(timeout: 5), "Arrastrar desde el menú no entra en el modo de ordenar")
        sleep(1)
        shot("1-ordenando")
        XCTAssertTrue(any(name).exists && any(name).isHittable, "Al entrar en «Ordenar» desde su menú, «\(name)» no se ve")
    }

    /// Modo «Ordenar» con carpetas: soltar una playlist encima de una carpeta la mete dentro.
    func testMeterEnUnaCarpetaArrastrando() {
        launch("43_carpetas", ready: "Viajes")
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 10), "No se abrió Playlists")
        XCTAssertTrue(any("Domingo lento").waitForExistence(timeout: 5))
        startOrdering()
        XCTAssertTrue(any("Carpeta Viajes").isHittable, "La carpeta «Viajes» no se ve")
        holdAndDrag("Domingo lento", to: center("Carpeta Viajes"))
        sleep(1)
        shot("1-soltada")
        let log = orderLog()
        note("registro", log)
        let moved = any("Domingo lento").waitForNonExistence(timeout: 5)
        note("arbol", app.debugDescription)
        XCTAssertTrue(moved, "Soltar «Domingo lento» encima de la carpeta «Viajes» no la mete dentro; \(log)")
        XCTAssertTrue(any("Carpeta Viajes").exists, "La carpeta ha desaparecido")
    }

    // MARK: Fijados: menú y modo «Ordenar»

    /// Fijar dos playlists, mantener pulsada una en Fijados › Ordenar y arrastrarla al sitio de la otra. Mientras
    /// tanto, «Ordenar» de «Tu música» no se dibuja (un solo shu) y no hay «Antes» ni «Después».
    func testOrdenarFijados() {
        launch("01_biblioteca_cristal")
        openPlaylists()
        for name in ["Noche", "Para correr"] {
            XCTAssertTrue(any(name).waitForExistence(timeout: 5))
            // Que la pulsación no caiga en el mini reproductor ni en la barra de pestañas.
            liftAboveBars(name)
            let where_ = any(name).frame
            shot("0-antes-de-\(name.filter { $0.isLetter })")
            any(name).press(forDuration: 1.2)
            let pin = app.buttons["Fijar arriba"]
            let offered = pin.waitForExistence(timeout: 3)
            if !offered {
                shot("0-sin-menu-\(name.filter { $0.isLetter })")
                note("sin-menu", "«\(name)» en \(where_), hittable \(any(name).isHittable)\n\(app.debugDescription)")
            }
            XCTAssertTrue(offered, "El menú de «\(name)» no ofrece «Fijar arriba» (portada en \(where_))")
            guard offered else { return }
            pin.tap()
            sleep(1)
        }
        back()
        XCTAssertTrue(any("Fijados").waitForExistence(timeout: 5))
        let pinned = ["Noche", "Para correr"]
        let before = pinned.sorted { any($0).frame.minX < any($1).frame.minX }
        shot("1-fijados")
        any(before[0]).press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Soltar de arriba"].waitForExistence(timeout: 3), "Mantener pulsado un fijado no abre su menú")
        shot("2-menu")
        XCTAssertFalse(enMenu("Ordenar").exists, "«Ordenar» ya no va en el menú de un fijado (DECISIONS 132)")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92)).tap()
        sleep(1)
        // Biblioteca › ⋯ › «Editar fijados».
        app.buttons["bibliotecaMas"].tap()
        let editar = app.buttons["Editar fijados"]
        XCTAssertTrue(editar.waitForExistence(timeout: 3), "El ⋯ de Biblioteca no ofrece «Editar fijados»")
        editar.tap()
        let done = app.buttons["bibliotecaHecho"].firstMatch
        let editing = done.waitForExistence(timeout: 5)
        shot("3-ordenando")
        XCTAssertTrue(editing, "«Editar fijados» no entra en el modo de ordenar")
        guard editing else { return }
        XCTAssertFalse(app.buttons["Antes"].exists || app.buttons["Después"].exists, "Fijados sigue con «Antes» y «Después»")
        XCTAssertFalse(app.buttons["bibliotecaMas"].exists, "Con Fijados ordenándose, el ⋯ sigue ahí: sólo «Hecho»")
        // Las dos portadas de Fijados tiemblan (prompt 2-0).
        let wiggle = orderLog("orden-temblor-fijados")
        note("temblor", wiggle)
        XCTAssertTrue(wiggle.contains("tiemblan=2 bordes=0"), "En «Ordenar» de Fijados no tiemblan las dos portadas; \(wiggle)")
        holdAndDrag(before[0], to: center(before[1]))
        let now = pinned.sorted { any($0).frame.minX < any($1).frame.minX }
        shot("4-movido")
        let log = orderLog("orden-registro-fijados")
        note("registro", log)
        XCTAssertEqual(now, Array(before.reversed()), "Arrastrar no cambia el orden de Fijados; \(log)")
        // Arrastrar a los lados no puede cambiar de pestaña (lo hacía: el test acababa en Inicio).
        XCTAssertTrue(any("Tu música").exists, "Arrastrar en Fijados ha cambiado de pestaña")
        done.tap()
        XCTAssertTrue(app.buttons["bibliotecaMas"].waitForExistence(timeout: 5), "Al terminar no vuelve el ⋯ de Biblioteca")
    }
    // MARK: Prompt 2-0 del bloque 2: temblor, arrastrar a los cuatro lados y Tus álbumes

    /// En «Ordenar» de Playlists tiemblan todas las portadas (también Descargadas y Favoritos), sin borde. Se lee el
    /// registro `orden-temblor`: comparar capturas no sirve, porque el fondo Cristal se mueve solo (CI 43959102005).
    func testOrdenarLasPortadasTiemblan() {
        launch("01_biblioteca_cristal")
        openPlaylists()
        XCTAssertTrue(any("Noche").waitForExistence(timeout: 5))
        sleep(1)
        startOrdering()
        sleep(1)
        shot("1-ordenando")
        let log = orderLog("orden-temblor")
        note("temblor", log)
        XCTAssertTrue(log.contains("tiemblan=3 bordes=0"), "En «Ordenar» no tiemblan las tres portadas; \(log)")
        app.buttons["Hecho"].tap()
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 5))
        sleep(1)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "orden-temblor").firstMatch.exists,
                       "Al salir de «Ordenar» las portadas siguen temblando")
    }

    /// Con «Reducir movimiento» (escenario 54, como la captura) nada tiembla: cada portada lleva un borde.
    func testOrdenarSinTemblorConReducirMovimiento() {
        launch("54_playlists_ordenar", ready: "Viajes")
        XCTAssertTrue(app.buttons["Hecho"].waitForExistence(timeout: 10), "El escenario no abre Playlists en «Ordenar»")
        sleep(1)
        shot("1-ordenando")
        let log = orderLog("orden-temblor")
        note("temblor", log)
        XCTAssertTrue(log.contains("tiemblan=0"), "Con «Reducir movimiento» las portadas tiemblan; \(log)")
        XCTAssertFalse(log.contains("bordes=0"), "Con «Reducir movimiento» las portadas no llevan el borde; \(log)")
    }

    /// Coge la portada que está en `from` (orden de lectura de la cuadrícula de Playlists) y la suelta en el sitio de la
    /// que está en `to`: tiene que quedarse ahí, con todas las demás, y el arrastre tiene que haber arrancado con las
    /// celdas medidas aunque las portadas tiemblen.
    private func dragInGrid(from: Int, to: Int) {
        launch("01_biblioteca_cristal")
        openPlaylists()
        XCTAssertTrue(any("Noche").waitForExistence(timeout: 5))
        // La tercera fila, por encima del mini reproductor y de la barra de pestañas.
        liftAboveBars(reading(lists).last ?? "Para correr")
        startOrdering()
        sleep(1)
        let before = reading(lists)
        guard before.count == lists.count else { return XCTFail("No se ven las tres portadas: \(before)") }
        let (a, b) = (before[from], before[to])
        shot("1-antes")
        holdAndDrag(a, to: center(b))
        shot("2-soltada")
        let log = orderLog()
        note("registro", log)
        app.buttons["Hecho"].tap()
        sleep(1)
        let after = reading(lists)
        note("orden", "antes: \(before)\ndespués: \(after)")
        XCTAssertEqual(after.firstIndex(of: a), to, "Arrastrar «\(a)» al sitio de «\(b)» no la deja ahí; antes \(before), después \(after); \(log)")
        XCTAssertEqual(Set(after), Set(before), "Al ordenar se ha perdido alguna portada")
        XCTAssertTrue(log.contains("arrancados=1") && log.contains("fallo=-") && log.contains("celdas=3"),
                      "El arrastre no arrancó con las tres celdas medidas; \(log)")
    }

    /// Primera fila: de la izquierda a la derecha.
    func testOrdenarArrastrandoALaDerecha() { dragInGrid(from: 0, to: 1) }
    /// Primera fila: de la derecha a la izquierda.
    func testOrdenarArrastrandoALaIzquierda() { dragInGrid(from: 1, to: 0) }
    /// De la segunda fila a la primera.
    func testOrdenarArrastrandoHaciaArriba() { dragInGrid(from: 2, to: 0) }
    /// De la primera fila a la segunda.
    func testOrdenarArrastrandoHaciaAbajo() { dragInGrid(from: 0, to: 2) }

    private let albums = ["After Hours", "Un Verano Sin Ti", "Future Nostalgia"]

    private func openAlbums() {
        let row = button("Tus álbumes")
        // Con las filas nuevas de Tu música (3-E bis), «Tus álbumes» queda por debajo de la primera pantalla.
        // y se sube hasta que quede por encima del mini reproductor y de la barra de pestañas (que la tapan).
        for _ in 0..<5 where !(row.exists && row.isHittable && row.frame.maxY < app.frame.height - 190) { app.swipeUp(); sleep(1) }
        XCTAssertTrue(row.waitForExistence(timeout: 5), "No está la fila «Tus álbumes» de Tu música")
        row.tap()
        // La primera vez el toque puede sólo frenar la lista (inercia): si no se abre, otra vez.
        if !app.navigationBars["Tus álbumes"].waitForExistence(timeout: 5) {
            // F-7 de la revisión: el reintento puede tapar un fallo real; queda anotado en el .txt del test (y en el registro).
            note("reintento-tus-albumes", "«Tus álbumes» necesitó DOS toques (el primero pudo sólo frenar la lista).")
            print("NOTA-REINTENTO BibliotecaUITests.openAlbums: tocó dos veces «Tus álbumes»")
            row.tap()
        }
        XCTAssertTrue(app.navigationBars["Tus álbumes"].waitForExistence(timeout: 5), "No se abrió Tu música › Tus álbumes")
        XCTAssertTrue(any(albums[0]).waitForExistence(timeout: 5))
    }

    /// Mantener pulsado un álbum abre su menú: lo que tiene sentido para un álbum (Abrir, Fijar arriba, Eliminar…) y
    /// no lo de las playlists que no (Editar, Mover a…). El lápiz entra en «Ordenar», las portadas
    /// tiemblan y arrastrar un álbum al sitio de otro cambia el orden.
    func testMenuDeUnAlbumYOrdenar() {
        launch("01_biblioteca_cristal")
        openAlbums()
        let before = reading(albums)
        note("1-antes", before.joined(separator: "\n"))
        any(before[0]).press(forDuration: 1.2)
        let menu = app.buttons["Fijar arriba"].waitForExistence(timeout: 3)
        shot("1-menu")
        XCTAssertTrue(menu, "Mantener pulsado un álbum no abre su menú")
        for item in ["Abrir", "Fijar arriba", "Eliminar…"] {
            XCTAssertTrue(app.buttons[item].exists, "Al menú de un álbum le falta «\(item)»")
        }
        XCTAssertFalse(enMenu("Ordenar").exists, "«Ordenar» ya no va en el menú de un álbum (DECISIONS 132)")
        for item in ["Editar", "Mover a…"] {
            XCTAssertFalse(app.buttons[item].exists, "El menú de un álbum ofrece «\(item)»")
        }
        // Se cierra tocando fuera y se entra en «Ordenar» con el lápiz.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92)).tap()
        sleep(1)
        startOrdering()
        XCTAssertTrue(app.navigationBars["Ordenar"].exists, "El título del modo no es «Ordenar»")
        sleep(1)
        shot("2-ordenando")
        let wiggle = orderLog("orden-temblor")
        note("temblor", wiggle)
        XCTAssertTrue(wiggle.contains("tiemblan=3 bordes=0"), "En «Ordenar» de Tus álbumes no tiemblan los tres; \(wiggle)")
        holdAndDrag(before[0], to: center(before[1]))
        let log = orderLog()
        note("registro", log)
        app.buttons["Hecho"].tap()
        sleep(1)
        let after = reading(albums)
        shot("3-despues")
        note("2-despues", after.joined(separator: "\n"))
        XCTAssertEqual(after.firstIndex(of: before[0]), 1, "Arrastrar «\(before[0])» al sitio de «\(before[1])» no la deja ahí; antes \(before), después \(after); \(log)")
        XCTAssertTrue(log.contains("arrancados=1") && log.contains("fallo=-"), "El arrastre de Tus álbumes no arrancó; \(log)")
    }

    /// Tus álbumes con «Reducir movimiento»: en «Ordenar» nada tiembla y cada portada lleva el borde.
    func testAlbumesSinTemblorConReducirMovimiento() {
        launch("ui_reducir_movimiento")
        openAlbums()
        startOrdering()
        sleep(1)
        shot("1-ordenando")
        let log = orderLog("orden-temblor")
        note("temblor", log)
        XCTAssertTrue(log.contains("tiemblan=0 bordes=3"), "Con «Reducir movimiento» los álbumes tiemblan o no llevan el borde; \(log)")
    }
    // MARK: Prompt 2-0 (segunda tanda): el ⋯ de Tus álbumes, el icono de carpeta y soltar junto a una carpeta

    /// Tus álbumes tiene el mismo ⋯ que Playlists: «Ordenar por»; «Nombre (A-Z)» los ordena.
    func testAlbumesConElMismoMenuQuePlaylists() {
        launch("01_biblioteca_cristal")
        openAlbums()
        app.buttons["Más opciones"].tap()
        let sort = app.buttons["Nombre (A-Z)"]
        XCTAssertTrue(sort.waitForExistence(timeout: 5), "El ⋯ de Tus álbumes no ofrece «Nombre (A-Z)»")
        for item in ["Añadidos recientemente", "Nombre (Z-A)", "Nº de canciones", "A mano"] {
            XCTAssertTrue(app.buttons[item].exists, "Al ⋯ de Tus álbumes le falta «\(item)»")
        }
        shot("1-menu")
        sort.tap()
        sleep(1)
        let now = reading(albums)
        shot("2-a-z")
        XCTAssertEqual(now, albums.sorted(), "«Nombre (A-Z)» no ordena los álbumes por nombre")
    }

    /// Menú de una carpeta › Cambiar icono…: elegir un icono y un color los deja elegidos; «Mosaico» vuelve atrás.
    func testCambiarElIconoDeUnaCarpeta() {
        launch("43_carpetas", ready: "Viajes")
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 10), "No se abrió Playlists")
        // 2 s, como la canción de Bloque3UITests: en la CI el simulador puede ir lento (DECISIONS 122).
        any("Carpeta Viajes").press(forDuration: 2.0)
        let item = app.buttons["Cambiar icono…"]
        let sale = item.waitForExistence(timeout: 3)
        // La pantalla tal cual antes de comprobar nada: si falla, se ve qué había (menú, carpeta abierta…).
        let pantalla = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        pantalla.name = "tras-mantener-pulsada-la-carpeta"
        pantalla.lifetime = .keepAlways
        add(pantalla)
        shot("0-tras-pulsar")
        // Lo que vio la app al pulsar, soltar y en la acción (DECISIONS 123), junto a la captura.
        let registro = app.descendants(matching: .any)["registro-pulsaciones"].firstMatch
        let texto = registro.exists ? registro.label : "sin registro"
        note("0-registro", texto)
        let adjunto = XCTAttachment(string: texto)
        adjunto.name = "registro-pulsaciones"
        adjunto.lifetime = .keepAlways
        add(adjunto)
        // Mantener pulsado sólo abre el menú: al soltar no se entra en la carpeta, salga o no el menú.
        XCTAssertFalse(app.navigationBars["Viajes"].exists, "Mantener pulsada la carpeta la abre")
        XCTAssertTrue(sale, "El menú de una carpeta no ofrece «Cambiar icono…»")
        item.tap()
        XCTAssertTrue(app.navigationBars["Icono de la carpeta"].waitForExistence(timeout: 5), "No se abre «Icono de la carpeta»")
        let color = app.buttons["color-2"]
        XCTAssertFalse(color.isEnabled, "Sin icono, el color tiene que estar apagado")
        app.buttons["icono-airplane"].tap()
        XCTAssertTrue(color.isEnabled, "Con icono, el color tiene que poder elegirse")
        color.tap()
        sleep(1)
        shot("1-elegido")
        XCTAssertTrue(app.buttons["icono-airplane"].isSelected, "El icono elegido no queda marcado")
        XCTAssertTrue(color.isSelected, "El color elegido no queda marcado")
        XCTAssertFalse(app.buttons["icono-mosaico"].isSelected, "«Mosaico» sigue marcado con un icono elegido")
        app.buttons["Guardar"].tap()
        sleep(1)
        shot("2-cuadricula")
        XCTAssertTrue(app.navigationBars["Playlists"].exists, "«Guardar» no vuelve a Playlists")
    }

    /// Soltar una playlist en el borde de una carpeta (no en su centro) no la mete dentro.
    func testSoltarEnElBordeDeUnaCarpetaNoLaMete() {
        launch("43_carpetas", ready: "Viajes")
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 10), "No se abrió Playlists")
        XCTAssertTrue(any("Domingo lento").waitForExistence(timeout: 5))
        startOrdering()
        let edge = any("Carpeta Viajes").coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.3))
        holdAndDrag("Domingo lento", to: edge)
        sleep(1)
        shot("1-soltada")
        let log = orderLog()
        note("registro", log)
        XCTAssertTrue(any("Domingo lento").exists, "Soltar «Domingo lento» en el borde de «Viajes» la ha metido dentro; \(log)")
    }

    // MARK: Prompt 2-0b: carpetas y playlists mezcladas, sacar de una carpeta y el lápiz

    /// Carpetas y playlists se ordenan juntas: «Domingo lento» parada en el borde de «Viajes» se cambia el sitio con
    /// ella (antes las carpetas iban siempre delante) y, tras «Hecho», queda delante de la carpeta.
    func testCarpetasYPlaylistsSeMezclan() {
        launch("43_carpetas", ready: "Viajes")
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 10), "No se abrió Playlists")
        let cells = ["Descargadas", "Favoritos", "Carpeta Viajes", "Carpeta Gimnasio", "Domingo lento"]
        XCTAssertTrue(any("Domingo lento").waitForExistence(timeout: 5))
        startOrdering()
        let before = reading(cells)
        note("1-antes", before.joined(separator: "\n"))
        let edge = any("Carpeta Viajes").coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.3))
        holdAndDrag("Domingo lento", to: edge)
        shot("1-soltada")
        let log = orderLog()
        note("registro", log)
        app.buttons["Hecho"].tap()
        sleep(1)
        let after = reading(cells)
        note("2-despues", after.joined(separator: "\n"))
        shot("2-despues")
        guard let dl = after.firstIndex(of: "Domingo lento"), let via = after.firstIndex(of: "Carpeta Viajes") else {
            return XCTFail("Falta alguna portada: \(after)")
        }
        XCTAssertLessThan(dl, via, "«Domingo lento» parada en el borde de «Viajes» no se ha cambiado el sitio con ella; antes \(before), después \(after); \(log)")
        XCTAssertEqual(Set(after), Set(before), "Al ordenar se ha perdido alguna portada")
    }

    /// Playlists › Gimnasio (abierta tocándola, para que debajo esté Playlists) y ⋯ › Ordenar.
    private func openGimnasioOrdering(_ scenario: String) {
        launch(scenario, ready: "Gimnasio")
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 10), "No se abrió Playlists")
        any("Carpeta Gimnasio").tap()
        XCTAssertTrue(app.navigationBars["Gimnasio"].waitForExistence(timeout: 5), "No se abrió la carpeta Gimnasio")
        XCTAssertTrue(any("Fuerza").waitForExistence(timeout: 5), "En Gimnasio no está «Fuerza»")
        startOrdering()
    }

    /// Coge «Fuerza», la lleva a la barra de arriba (zona «Sacar de «Gimnasio»») y la deja ahí más de 0,5 s: tiene
    /// que subir a Playlists con la portada aún cogida, seguir en «Ordenar» y, al soltar, quedarse en Playlists.
    private func dragOutOfGimnasio() {
        let top = app.navigationBars.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        center("Fuerza").press(forDuration: 0.5, thenDragTo: top, withVelocity: .slow, thenHoldForDuration: 1.4)
        sleep(1)
        shot("1-soltada-arriba")
        let log = orderLog("orden-sacar") + "; " + orderLog()
        note("registro", log)
        XCTAssertTrue(any("Carpeta Gimnasio").waitForExistence(timeout: 5), "No ha subido a Playlists; \(log)")
        XCTAssertTrue(log.contains("sacadas=1"), "La playlist no ha salido de la carpeta; \(log)")
        XCTAssertTrue(app.buttons["Hecho"].exists, "Arriba tiene que seguir en «Ordenar»")
        XCTAssertTrue(any("Fuerza").exists, "«Fuerza» no está en Playlists; \(log)")
        // Arriba la recogió cogida y siguió con el mismo dedo hasta soltarla (no se soltó sola al cambiar de pantalla).
        XCTAssertTrue(log.contains("arrancados=1") && log.contains("soltados=1"), "Arriba no se recogió la portada cogida; \(log)")
        XCTAssertFalse(log.contains("sin-dedo") || log.contains("dedo-cancelado"), "Al cambiar de pantalla se perdió el dedo; \(log)")
        app.buttons["Hecho"].tap()
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 5), "«Hecho» no vuelve a Playlists")
        XCTAssertTrue(any("Fuerza").exists, "Tras «Hecho», «Fuerza» no está en Playlists")
        any("Carpeta Gimnasio").tap()
        XCTAssertTrue(app.navigationBars["Gimnasio"].waitForExistence(timeout: 5))
        sleep(1)
        shot("2-gimnasio")
        XCTAssertFalse(any("Fuerza").exists, "«Fuerza» sigue dentro de Gimnasio")
    }

    /// Sacar una playlist de una carpeta llevándola arriba (prompt 2-0b, punto 2a).
    func testSacarDeUnaCarpetaArrastrandoArriba() {
        openGimnasioOrdering("43_carpetas")
        let log = orderLog("orden-sacar")
        XCTAssertTrue(log.contains("animada=si") && log.contains("sacadas=0"), "Sin «Reducir movimiento» la zona se anima; \(log)")
        dragOutOfGimnasio()
    }

    /// Lo mismo con «Reducir movimiento»: funciona igual y la zona no se anima.
    func testSacarDeUnaCarpetaConReducirMovimiento() {
        openGimnasioOrdering("ui_carpetas_reducir_movimiento")
        let log = orderLog("orden-sacar")
        XCTAssertTrue(log.contains("animada=no"), "Con «Reducir movimiento» la zona «Sacar de …» no tiene que animarse; \(log)")
        dragOutOfGimnasio()
    }

    /// El lápiz (punto 3): un toque entra en «Ordenar» en Playlists, dentro de una carpeta y en Tus álbumes.
    func testElLapizEntraEnOrdenar() {
        launch("43_carpetas", ready: "Viajes")
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 10), "No se abrió Playlists")
        tapPencil("Playlists")
        XCTAssertTrue(app.navigationBars["Ordenar"].exists, "El título del modo no es «Ordenar»")
        shot("1-playlists")
        app.buttons["Hecho"].tap()
        XCTAssertTrue(app.navigationBars["Playlists"].waitForExistence(timeout: 5))
        any("Carpeta Gimnasio").tap()
        XCTAssertTrue(app.navigationBars["Gimnasio"].waitForExistence(timeout: 5), "No se abrió Gimnasio")
        tapPencil("una carpeta")
        shot("2-carpeta")
        app.buttons["Hecho"].tap()
    }

    /// El lápiz de Tus álbumes.
    func testElLapizDeTusAlbumes() {
        launch("01_biblioteca_cristal")
        openAlbums()
        tapPencil("Tus álbumes")
        shot("1-albumes")
    }

    /// Fijados no lleva lápiz (DECISIONS 131, como Android): su camino a la vista es Biblioteca › ⋯ › «Editar fijados»,
    /// que entra en la edición de Fijados y, mientras tanto, sólo queda «Hecho» (ni el ⋯ ni otro lápiz).
    func testFijadosSinLapizYEditarFijados() {
        launch("01_biblioteca_cristal")
        openPlaylists()
        XCTAssertTrue(any("Noche").waitForExistence(timeout: 5))
        liftAboveBars("Noche")
        any("Noche").press(forDuration: 1.2)
        let pin = app.buttons["Fijar arriba"]
        XCTAssertTrue(pin.waitForExistence(timeout: 3), "El menú de «Noche» no ofrece «Fijar arriba»")
        pin.tap()
        sleep(1)
        back()
        XCTAssertTrue(any("Fijados").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["lapiz-ordenar"].exists, "Fijados ya no lleva lápiz (DECISIONS 131)")
        app.buttons["bibliotecaMas"].tap()
        let editar = enMenu("Editar fijados")
        XCTAssertTrue(editar.waitForExistence(timeout: 3), "El ⋯ de Biblioteca no ofrece «Editar fijados»")
        editar.tap()
        XCTAssertTrue(app.buttons["Hecho"].firstMatch.waitForExistence(timeout: 5), "«Editar fijados» no entra en la edición")
        shot("1-fijados")
        XCTAssertFalse(app.buttons["bibliotecaMas"].exists, "Con Fijados ordenándose, el ⋯ sigue ahí: sólo «Hecho»")
        app.buttons["Hecho"].firstMatch.tap()
        XCTAssertTrue(app.buttons["bibliotecaMas"].waitForExistence(timeout: 5), "Al terminar no vuelve el ⋯ de Biblioteca")
    }
}
