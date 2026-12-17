import XCTest

/// Tests de interfaz de Ajustes › Cuenta 3.0 (2-C paso 3), en el simulador y sin red (`-screenshotScenario`).
/// Mismo patrón que BibliotecaUITests: capturas en /tmp/jiyu-uitests.
final class CuentaUITests: XCTestCase {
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

    private func launch(_ scenario: String, ready: String) {
        app.launchArguments = ["-screenshotScenario", scenario, "-language", "es", "-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        app.launch()
        XCTAssertTrue(any(ready).waitForExistence(timeout: 20), "La pantalla del escenario \(scenario) no llegó a salir")
    }
    private func any(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
    private func id(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier].firstMatch }
    /// Baja hasta que salga (el `Form` no crea las filas que no se ven: «Tu clave» es más alta desde la orden 11).
    private func bajarHasta(_ e: XCUIElement) {
        for _ in 0..<6 where !e.exists || !e.isHittable { app.swipeUp() }
    }
    /// Toca una fila y espera la pantalla que abre. Tras `swipeUp` la lista sigue con la inercia y un toque en ese
    /// momento sólo la frena (no abre nada): eso hacía fallar `testTengoUnCodigo` en la CI 46057164770. Se espera a
    /// que la fila esté quieta y, si la pantalla no sale, se toca otra vez (la primera vez sólo pudo frenar la lista).
    private func abrir(_ fila: XCUIElement, espera pantalla: XCUIElement) {
        XCTAssertTrue(fila.waitForExistence(timeout: 5))
        var antes = fila.frame
        for _ in 0..<10 {
            Thread.sleep(forTimeInterval: 0.25)
            let ahora = fila.frame
            if ahora == antes && fila.isHittable { break }
            antes = ahora
        }
        fila.tap()
        if !pantalla.waitForExistence(timeout: 5) {
            // F-7 de la revisión: el reintento puede tapar una fila que de verdad necesite dos toques; queda anotado en
            // el .txt del test (y en el registro de la CI) para verlo.
            nota("reintento-\(fila.label.filter { $0.isLetter || $0.isNumber })", "«\(fila.label)» necesitó DOS toques (el primero pudo sólo frenar la lista).")
            print("NOTA-REINTENTO CuentaUITests.abrir: tocó dos veces «\(fila.label)»")
            fila.tap()
        }
    }
    private func nota(_ name: String, _ text: String) {
        try? text.write(to: Self.out.appendingPathComponent("\(self.name.filter { $0.isLetter || $0.isNumber })-\(name).txt"),
                        atomically: true, encoding: .utf8)
    }
    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation
            .write(to: Self.out.appendingPathComponent("\(self.name.filter { $0.isLetter || $0.isNumber })-\(name).png"))
    }

    /// Captura con el mismo nombre que la de Android (60_cuenta_menu_dispositivo…), para la hoja de paridad.
    private func captura(_ nombre: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: Self.out.appendingPathComponent("paridad-\(nombre).png"))
    }
    private func titulo(_ t: String) -> XCUIElement { app.navigationBars[t] }
    private func atras() { app.navigationBars.buttons.element(boundBy: 0).tap() }
    /// El gesto atrás del sistema: arrastrar desde el borde izquierdo.
    private func gestoAtras() {
        let borde = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        borde.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)))
    }
    /// El menú de una fila sale pegado a ella y sin tapar la barra de pestañas (Pulir 2 · menús anclados).
    private func anclado(_ opcion: XCUIElement, a fila: XCUIElement) {
        let o = opcion.frame, f = fila.frame
        XCTAssertLessThan(min(abs(o.minY - f.maxY), abs(f.minY - o.maxY), abs(o.midY - f.midY)), 320,
                          "El menú (\(o)) tiene que salir junto a la fila (\(f))")
        let barra = app.tabBars.firstMatch
        if barra.exists { XCTAssertLessThanOrEqual(o.maxY, barra.frame.minY + 1, "El menú no tapa la barra de abajo") }
    }

    /// §7.2: sin las dos casillas no se crea la cuenta; la de telemetría no hace falta.
    func testCrearCuentaPideLasDosCasillas() {
        launch("57_cuenta_crear", ready: "Tu cuenta, sin contraseña")
        let crear = app.buttons["botonCrear"]
        XCTAssertTrue(crear.waitForExistence(timeout: 5))
        XCTAssertFalse(crear.isEnabled, "Sin casillas, «Crear cuenta» no se puede pulsar")
        id("casillaTerminos").tap()
        XCTAssertFalse(crear.isEnabled, "Sólo con los términos, tampoco")
        id("casillaEdad").tap()
        shot("dos-casillas")
        XCTAssertTrue(crear.isEnabled, "Con las dos (y sin la de telemetría), sí")
    }

    /// §7.3 punto 7: la clave entera se comprueba en el móvil, sin red.
    func testComprobarMiClaveSinRed() {
        launch("61_cuenta_comprobar", ready: "Comprobar mi clave")
        let campo = id("campoClave")
        XCTAssertTrue(campo.waitForExistence(timeout: 5))
        campo.tap()
        campo.typeText("0000-0000-0000-0000-0000-0000-00")
        app.buttons["botonComprobar"].tap()
        XCTAssertTrue(any("Esa no es tu clave").waitForExistence(timeout: 5), "Otra clave tiene que decir «Esa no es tu clave»")
        shot("otra")
        campo.tap()
        campo.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 40))
        campo.typeText("tn2t d4wt qt75 zfcx h5w9 qqtj 2w") // la buena, en minúsculas y con espacios (§3)
        app.buttons["botonComprobar"].tap()
        XCTAssertTrue(any("Está bien").waitForExistence(timeout: 5), "La buena tiene que decir «Está bien»")
        shot("buena")
    }

    /// §3: se confirma un grupo de 4; si se equivoca, otro grupo al azar (sin llamar al servidor).
    func testConfirmarUnGrupoEquivocado() {
        launch("58_cuenta_tu_clave", ready: "Tu clave de recuperación")
        bajarHasta(app.buttons["botonClave"])
        app.buttons["botonClave"].tap()
        let grupo = id("campoGrupo")
        XCTAssertTrue(grupo.waitForExistence(timeout: 5))
        grupo.tap()
        grupo.typeText("UUUU") // la U no está en el alfabeto: nunca es un grupo
        bajarHasta(app.buttons["botonClave"])
        app.buttons["botonClave"].tap()
        XCTAssertTrue(any("No es ese grupo").waitForExistence(timeout: 5))
        shot("grupo-equivocado")
    }

    /// 2-E (§4.2 paso 10, §4.3): el dispositivo nuevo enseña los 6 emojis con su nombre para VoiceOver, y «No
    /// coinciden» descarta lo recibido sin guardar nada.
    func testQrEmojisYNoCoinciden() {
        launch("64_cuenta_qr_emojis", ready: "¿Ves lo mismo en tu otro dispositivo?")
        let emojis = id("emojisQr")
        XCTAssertTrue(emojis.waitForExistence(timeout: 5))
        // Los índices de los vectores (59, 29, 27, 61, 23, 38) con la tabla PROVISIONAL.
        XCTAssertEqual(emojis.label, "Emojis: coche, zanahoria, piña, dado, manzana, trompeta")
        shot("emojis")
        app.buttons["noCoinciden"].tap()
        XCTAssertTrue(any("No uses este código").waitForExistence(timeout: 5), "«No coinciden» tiene que decir qué hacer")
        shot("no-coinciden")
    }

    /// 2-E: el QR del dispositivo nuevo sale con su cuenta atrás, y el viejo pregunta «¿Añadir…?» con el nombre del QR.
    func testQrNuevoYAnadir() {
        launch("63_cuenta_qr", ready: "Entrar con otro dispositivo")
        XCTAssertTrue(id("imagenQr").waitForExistence(timeout: 5), "Falta el código QR")
        XCTAssertTrue(any("Caduca en 4:32").exists, "Falta la cuenta atrás")
        shot("qr")
        app.terminate()
        launch("65_cuenta_anadir", ready: "¿Añadir \"Pixel de Ana\" a tu cuenta?")
        XCTAssertTrue(app.buttons["anadirMovil"].exists)
        shot("anadir")
    }

    /// Opción A (DECISIONS 100): sin cuenta, «Crear cuenta» se ve sin bajar y va antes que las dos formas de entrar;
    /// «Qué ganas con la cuenta» está plegado y se abre en el sitio. Como `CuentaUiTest` de Android.
    func testSinCuentaCrearCuentaALaVista() {
        launch("56_cuenta_sin_crear", ready: "Tu música en todos tus dispositivos")
        let crear = id("crearCuenta"), entrar = id("entrarDesdeOtro")
        XCTAssertTrue(crear.waitForExistence(timeout: 5))
        XCTAssertTrue(crear.isHittable, "«Crear cuenta» se ve sin bajar")
        XCTAssertTrue(entrar.exists && id("entrarConClave").exists, "Las dos formas de entrar")
        XCTAssertLessThan(crear.frame.minY, entrar.frame.minY, "«Crear cuenta» va antes que «Entrar con otro dispositivo»")
        XCTAssertFalse(any("Tu biblioteca, cifrada en la nube").exists, "«Qué ganas con la cuenta» empieza plegado")
        id("queGanas").tap()
        XCTAssertTrue(any("Tu biblioteca, cifrada en la nube").waitForExistence(timeout: 5), "Al tocarlo se abre en el sitio")
        shot("sin-cuenta-abierto")
    }

    /// Opción A: con cuenta, arriba la sync con «Comprobar ahora», «Tus dispositivos» y «Añadir un dispositivo» sin
    /// bajar, «Lo que se sincroniza» y, plegado, «Seguridad y cuenta». Como `CuentaUiTest` de Android.
    func testConCuentaOrdenDeLaOpcionA() {
        launch("67_cuenta_conectada", ready: "Tus dispositivos")
        let anadir = id("anadirDispositivo")
        XCTAssertTrue(anadir.waitForExistence(timeout: 5))
        XCTAssertTrue(anadir.isHittable, "«Añadir un dispositivo» se ve sin bajar")
        XCTAssertTrue(any("Sincronizado hace 2 min").exists, "PULIR #4: la fila del estado de la sincronización")
        XCTAssertTrue(any("Tu música está igual en tus 2 dispositivos").exists, "Con la sync al día y dos dispositivos")
        XCTAssertTrue(id("comprobarAhora").isHittable, "Pulir 2 #3: «Comprobar ahora» se ve y se puede tocar")
        XCTAssertLessThan(id("estadoSync").frame.minY, anadir.frame.minY, "La sync va arriba")
        XCTAssertFalse(id("nombreCuenta").exists, "«Seguridad y cuenta» empieza plegado")
        shot("con-cuenta")
        bajarHasta(id("seguridadYCuenta")) // con la fila «Pulsos» (3-A) queda bajo el borde y el Form no la crea hasta bajar
        id("seguridadYCuenta").tap()
        bajarHasta(id("borrarCuenta"))
        for fila in ["comprobarMiClave", "nombreCuenta", "quitarLosDemas", "cerrarSesion", "borrarCuenta"] {
            XCTAssertTrue(id(fila).waitForExistence(timeout: 5), "En «Seguridad y cuenta» falta \(fila)")
        }
        XCTAssertLessThan(id("cerrarSesion").frame.minY, id("borrarCuenta").frame.minY, "«Cerrar sesión» va encima de «Borrar cuenta»")
        shot("seguridad-abierto")
    }

    /// Notas de la opción A #3: tocar un dispositivo abre su menú (el de una playlist), pegado a la fila; «Quitar de la
    /// cuenta» pide la confirmación de eliminar y «Cambiar nombre» el aviso con campo. Este dispositivo no se quita
    /// desde aquí (sale con «Cerrar sesión»). Capturas 60, 60b y 60c, en claro y oscuro.
    func testMenuDeUnDispositivo() { menuDeUnDispositivo("67_cuenta_conectada", sufijo: "") }
    func testMenuDeUnDispositivoOscuro() { menuDeUnDispositivo("67_cuenta_conectada_oscuro", sufijo: "_oscuro") }
    private func menuDeUnDispositivo(_ escenario: String, sufijo: String) {
        launch(escenario, ready: "Tus dispositivos")
        let otro = id("disp-1X99P4D412HRCSNX9XJZYP85GR"), este = id("disp-WR85D13CWP6P3DAEZ6QB9H13HR")
        XCTAssertTrue(otro.waitForExistence(timeout: 5))
        otro.tap()
        let quitar = app.buttons["Quitar de la cuenta"]
        XCTAssertTrue(quitar.waitForExistence(timeout: 5), "El menú del otro dispositivo tiene «Quitar de la cuenta»")
        XCTAssertTrue(app.buttons["Cambiar nombre"].exists, "y «Cambiar nombre»")
        anclado(app.buttons["Cambiar nombre"], a: otro)
        captura("60_cuenta_menu_dispositivo\(sufijo)")
        quitar.tap()
        let aviso = app.alerts["¿Quitar «Pixel de Ana»?"]
        XCTAssertTrue(aviso.waitForExistence(timeout: 5), "Quitar pide la confirmación de eliminar")
        XCTAssertTrue(aviso.buttons["Quitar"].exists && aviso.buttons["Cancelar"].exists)
        captura("60b_cuenta_quitar_dispositivo\(sufijo)")
        aviso.buttons["Cancelar"].tap()
        este.tap()
        XCTAssertTrue(app.buttons["Cambiar nombre"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Quitar de la cuenta"].exists, "Este dispositivo no se quita desde su menú")
        app.buttons["Cambiar nombre"].tap()
        let nombre = app.alerts["Cambiar nombre"]
        XCTAssertTrue(nombre.waitForExistence(timeout: 5), "Cambiar nombre abre el aviso con campo")
        XCTAssertEqual(nombre.textFields.firstMatch.value as? String, "iPhone 16", "con el nombre de ahora escrito")
        if sufijo.isEmpty { captura("60c_cuenta_cambiar_nombre") }
        nombre.buttons["Cancelar"].tap()
    }

    /// Notas de la opción A #1: la flecha y el gesto atrás vuelven a Cuenta, no a Ajustes. Como `NavegacionCuentaTest`.
    func testAtrasVuelveACuenta() {
        launch("67_cuenta_conectada", ready: "Tus dispositivos")
        id("anadirDispositivo").tap()
        XCTAssertTrue(titulo("Añadir un dispositivo").waitForExistence(timeout: 5), "Tiene que abrir «Añadir un dispositivo»")
        atras()
        XCTAssertTrue(titulo("Cuenta").waitForExistence(timeout: 5), "La flecha vuelve a Cuenta")
        id("loQueSeSincroniza").tap()
        XCTAssertTrue(titulo("Lo que se sincroniza").waitForExistence(timeout: 5))
        gestoAtras()
        XCTAssertTrue(titulo("Cuenta").waitForExistence(timeout: 5), "El gesto atrás vuelve a Cuenta")
        bajarHasta(id("seguridadYCuenta")) // con la fila «Pulsos» (3-A) queda bajo el borde y el Form no la crea hasta bajar
        id("seguridadYCuenta").tap()
        bajarHasta(id("cerrarSesion"))
        id("cerrarSesion").tap()
        XCTAssertTrue(titulo("Cerrar sesión").waitForExistence(timeout: 5), "El título es la fila que la abre")
        atras()
        XCTAssertTrue(titulo("Cuenta").waitForExistence(timeout: 5))
    }

    /// Bloque N (DECISIONS 128): Cuenta ya no tiene la fila «Pulsos».
    func testCuentaYaNoTienePulsos() {
        launch("67_cuenta_conectada", ready: "Tus dispositivos")
        bajarHasta(any("Seguridad y cuenta"))
        XCTAssertFalse(id("filaPulsos").exists, "Pulsos sólo se abre desde «Tu perfil»")
    }

    /// Abre «Tu perfil» desde el círculo de Inicio y toca su fila de Pulsos (el saldo con cuenta).
    private func pulsosDesdeElPerfil(_ fila: String) {
        let circulo = id("botonPerfil")
        XCTAssertTrue(circulo.waitForExistence(timeout: 20), "No está el círculo de «Tu perfil»")
        circulo.tap()
        let f = id(fila)
        XCTAssertTrue(f.waitForExistence(timeout: 10), "«Tu perfil» no tiene «\(fila)»")
        abrir(f, espera: titulo("Pulsos"))
    }

    /// Pulsos (3-A): desde «Tu perfil», el saldo abre la pantalla, que lo enseña (y a VoiceOver), y el gesto atrás
    /// vuelve al perfil. Como `NavegacionCuentaTest` de Android.
    func testPulsosConCuenta() {
        launch("73_inicio_cabecera", ready: "Más opciones")
        pulsosDesdeElPerfil("perfilSaldo")
        XCTAssertTrue(titulo("Pulsos").waitForExistence(timeout: 5), "Abre «Pulsos» con su título")
        let saldo = id("saldoPulsos")
        XCTAssertTrue(saldo.waitForExistence(timeout: 5))
        XCTAssertEqual(saldo.label, "1.250 pulsos", "El saldo, para VoiceOver")
        XCTAssertTrue(any("Aún no tienes pulsos").exists, "Sin movimientos, lo dice")
        shot("pulsos-desde-perfil")
        gestoAtras()
        XCTAssertTrue(id("perfilConCuenta").waitForExistence(timeout: 5), "El gesto atrás vuelve a «Tu perfil»")
    }

    /// Pulsos (3-A): el historial con su texto por motivo, el signo de cada cantidad y «Qué son los pulsos».
    func testPulsosHistorial() {
        launch("72_pulsos", ready: "Movimientos")
        // Para ver qué expone el historial a VoiceOver si falla la búsqueda de abajo (CI 47162016435 y 47181532724).
        try? app.debugDescription.write(to: Self.out.appendingPathComponent("pulsos-historial-arbol.txt"), atomically: true, encoding: .utf8)
        // Con la sección «Encuestas» (3-D) por encima, los movimientos quedan por debajo de la primera pantalla.
        bajarHasta(any("Código de fundador"))
        for t in ["Código de fundador", "Encuesta respondida", "Gastados en la tienda", "+500", "\u{2212}300"] {
            XCTAssertTrue(any(t).waitForExistence(timeout: 10), "En el historial falta «\(t)»")
        }
        bajarHasta(any("Son tuyos"))
        XCTAssertTrue(any("Se ganan, nunca se compran").exists && any("Son tuyos").exists, "«Qué son los pulsos», entero")
        shot("pulsos-historial")
    }

    /// «Tengo un código» (3-B): desde Pulsos (segundo nivel), «Canjear» apagado hasta que el código cuadra (acepta
    /// minúsculas y espacios); con una errata lo dice sin red; atrás vuelve a Pulsos. Como NavegacionCuentaTest.
    func testTengoUnCodigo() {
        // Desde «Tu perfil», el único sitio de Pulsos (bloque N), y sin el marco Fundador: con él, Pulsos enseña
        // «Lo que tienes» en vez de «Tengo un código».
        launch("75b_perfil_sin_nombre", ready: "pulsos")
        let saldo = id("perfilSaldo")
        XCTAssertTrue(saldo.waitForExistence(timeout: 10), "«Tu perfil» no tiene el saldo")
        abrir(saldo, espera: titulo("Pulsos"))
        XCTAssertTrue(titulo("Pulsos").waitForExistence(timeout: 5))
        let fila = id("filaTengoCodigo")
        bajarHasta(fila)
        XCTAssertTrue(fila.waitForExistence(timeout: 5), "Pulsos ofrece «Tengo un código»")
        fila.tap()
        XCTAssertTrue(titulo("Tengo un código").waitForExistence(timeout: 5), "Abre «Tengo un código» con su título")
        let boton = id("botonCanjear")
        XCTAssertTrue(boton.waitForExistence(timeout: 5))
        XCTAssertFalse(boton.isEnabled, "Sin código, «Canjear» está apagado")
        let campo = app.textFields["campoCodigo"]
        campo.tap()
        campo.typeText("q8e0 pfnc m4ns d974 v4r7") // el de los vectores (puntos.json) con una errata al final
        XCTAssertTrue(id("errorCodigo").waitForExistence(timeout: 5), "Con una errata, lo dice sin preguntar a nadie")
        XCTAssertFalse(boton.isEnabled, "y «Canjear» sigue apagado")
        shot("codigo-mal-escrito")
        campo.typeText(XCUIKeyboardKey.delete.rawValue + "6")
        XCTAssertTrue(boton.isEnabled, "Bien escrito (en minúsculas y con espacios), «Canjear» se enciende")
        XCTAssertFalse(id("errorCodigo").exists, "sin aviso")
        shot("codigo-bien-escrito")
        atras() // con el teclado abierto, el gesto desde el borde no llega a la pila (el de Cuenta ya lo prueban otros tests)
        XCTAssertTrue(titulo("Pulsos").waitForExistence(timeout: 5), "Atrás vuelve a Pulsos")
    }

    /// Pulsos (3-B): con el marco Fundador lo dice en «Lo que tienes» y ya no ofrece otro código.
    func testPulsosConMarcoFundador() {
        launch("72_pulsos", ready: "Movimientos")
        XCTAssertTrue(any("Marco Fundador").exists, "«Lo que tienes» dice el marco")
        XCTAssertFalse(id("filaTengoCodigo").exists, "y no ofrece «Tengo un código»")
        shot("pulsos-marco-fundador")
    }

    /// «Tengo un código» ya canjeado (3-B): «+500», el saldo nuevo, el marco y «Hecho».
    func testCodigoCanjeado() {
        launch("72f_codigo_canjeado", ready: "¡Ya eres fundador!")
        XCTAssertEqual(id("codigoCanjeado").exists, true)
        XCTAssertTrue(any("Marco Fundador").exists && id("botonHechoCodigo").exists, "El marco y «Hecho»")
        shot("codigo-canjeado")
    }

    /// «Borrar ahora» (DECISIONS 119): la pantalla principal no pide la clave; al mantener pulsado se pide Face ID y, si
    /// se cancela (así responde la cuenta de mentira), aparece el campo de la clave. Se llega desde Cuenta, por la
    /// navegación de verdad (`NavCuenta`): Cuenta › Seguridad y cuenta › Borrar cuenta › Borrar ahora; atrás vuelve a
    /// «Borrar cuenta», como en Android (revisión del remate del bloque 3, puntos 1 y 4).
    func testBorrarAhoraPideLaClaveSiSeCancelaFaceID() {
        launch("67_cuenta_conectada", ready: "Tus dispositivos")
        bajarHasta(id("seguridadYCuenta"))
        id("seguridadYCuenta").tap()
        bajarHasta(id("borrarCuenta"))
        abrir(id("borrarCuenta"), espera: any("Borrar dentro de 14 días"))
        XCTAssertTrue(any("Borrar dentro de 14 días").waitForExistence(timeout: 5), "«Borrar cuenta» abre su pantalla")
        XCTAssertFalse(id("campoClave").exists, "La pantalla principal no pide la clave")
        let boton = id("mantenerBorrar")
        abrir(id("borrarAhora"), espera: boton)
        XCTAssertTrue(boton.waitForExistence(timeout: 5), "«Borrar ahora» abre su pantalla")
        XCTAssertTrue(any("Te pediremos Face ID").exists, "Dice lo que va a pedir")
        XCTAssertFalse(id("campoClave").exists, "Con Face ID no se pide la clave de entrada")
        atras()
        XCTAssertTrue(id("botonBorrar").waitForExistence(timeout: 5), "Atrás desde «Borrar ahora» vuelve a «Borrar cuenta»")
        XCTAssertFalse(boton.exists, "y no se queda en «Borrar ahora»")
        XCTAssertFalse(id("seguridadYCuenta").exists, "ni salta hasta Cuenta")
        abrir(id("borrarAhora"), espera: boton)
        XCTAssertTrue(boton.waitForExistence(timeout: 5))
        bajarHasta(boton)
        boton.press(forDuration: 2.2)
        XCTAssertTrue(id("campoClave").waitForExistence(timeout: 5), "Cancelado Face ID, se pide la clave")
    }

    /// Pulsos (3-A): sin cuenta, desde «Tu perfil», explica qué son y «Crear cuenta» la sustituye (atrás no vuelve a
    /// Pulsos).
    func testPulsosSinCuentaOfreceCrearla() {
        launch("76_perfil_sin_cuenta", ready: "Tu perfil va con tu cuenta")
        let fila = id("perfilPulsos")
        bajarHasta(fila)
        abrir(fila, espera: titulo("Pulsos"))
        XCTAssertTrue(titulo("Pulsos").waitForExistence(timeout: 5), "Abre «Pulsos»")
        XCTAssertTrue(any("Los pulsos van con tu cuenta").exists, "Explica que van con la cuenta")
        id("crearCuentaPulsos").tap()
        XCTAssertTrue(titulo("Crear cuenta").waitForExistence(timeout: 5), "«Crear cuenta» sustituye a Pulsos")
        shot("pulsos-sin-cuenta-crear")
        atras()
        sleep(1)
        XCTAssertFalse(titulo("Pulsos").exists, "Atrás no vuelve a Pulsos: «Crear cuenta» la sustituyó")
    }

    /// Notas de la opción A #2: «Tu clave de recuperación» sustituye a «Crear cuenta»: atrás vuelve a Cuenta.
    func testTuClaveSustituyeACrearCuenta() {
        launch("56_cuenta_sin_crear", ready: "Tu música en todos tus dispositivos")
        id("crearCuenta").tap()
        XCTAssertTrue(titulo("Crear cuenta").waitForExistence(timeout: 5))
        id("casillaTerminos").tap(); id("casillaEdad").tap()
        app.buttons["botonCrear"].tap()
        XCTAssertTrue(titulo("Tu clave de recuperación").waitForExistence(timeout: 5), "Tiene que abrir «Tu clave de recuperación»")
        atras()
        XCTAssertTrue(titulo("Cuenta").waitForExistence(timeout: 5), "Atrás vuelve a Cuenta, no a «Crear cuenta»")
        XCTAssertFalse(titulo("Crear cuenta").exists)
    }

    /// Notas de la opción A #4: «Cerrar sesión» pide confirmación, saca este dispositivo de la cuenta y vuelve a Cuenta
    /// sin cuenta, con el aviso de que la biblioteca sigue aquí. Siendo el único, el aviso grande (70b).
    func testCerrarSesion() {
        launch("67b_cuenta_seguridad", ready: "Seguridad y cuenta")
        bajarHasta(id("cerrarSesion"))
        id("cerrarSesion").tap()
        XCTAssertTrue(titulo("Cerrar sesión").waitForExistence(timeout: 5))
        XCTAssertFalse(id("avisoUnico").exists, "Con otro dispositivo en la cuenta no sale el aviso grande")
        app.buttons["botonCerrarSesion"].tap()
        let aviso = app.alerts["¿Cerrar sesión en este dispositivo?"]
        XCTAssertTrue(aviso.waitForExistence(timeout: 5), "Pide confirmación")
        aviso.buttons["Cerrar sesión"].tap()
        XCTAssertTrue(any("Tu música en todos tus dispositivos").waitForExistence(timeout: 10), "Vuelve a Cuenta, ya sin cuenta")
        XCTAssertTrue(titulo("Cuenta").exists)
        XCTAssertTrue(any("Has cerrado sesión").waitForExistence(timeout: 10), "Dice que la biblioteca sigue aquí") // en el modo de capturas el aviso dura 15 s (3 s de verdad): el simulador de la CI llegaba tarde
        shot("sesion-cerrada")
        app.terminate()
        launch("70b_cuenta_cerrar_sesion_unico", ready: "Cerrar sesión en este dispositivo")
        XCTAssertTrue(id("avisoUnico").waitForExistence(timeout: 5), "Siendo el único, el aviso grande")
        XCTAssertTrue(any("Es tu único dispositivo").exists)
    }

    /// Orden 11: la clave en 7 grupos numerados; al confirmar se dice qué es un grupo y cuál se pide (como Android).
    func testLaClaveExplicaQueEsUnGrupo() {
        launch("58_cuenta_tu_clave", ready: "Tu clave de recuperación")
        XCTAssertTrue(any("Lo redondo es siempre un cero").waitForExistence(timeout: 5))
        XCTAssertTrue(any("Grupo 1:").exists, "Cada grupo con su número para VoiceOver")
        bajarHasta(app.buttons["botonClave"])
        app.buttons["botonClave"].tap()
        XCTAssertTrue(any("Un grupo son los 4 caracteres").waitForExistence(timeout: 5))
        shot("grupo-marcado")
    }

    /// PULIR #5 y notas de la opción A #3: el menú de una fila (pegado a ella) con «No sincronizar esto», que la deja
    /// sólo aquí, y «Quitar de todos mis dispositivos», que pide la confirmación de eliminar. Capturas 68b y 68c.
    func testLoQueSeSincronizaDosOpciones() { loQueSeSincroniza("68_cuenta_sincronizado", sufijo: "") }
    func testLoQueSeSincronizaDosOpcionesOscuro() { loQueSeSincroniza("68_cuenta_sincronizado_oscuro", sufijo: "_oscuro") }
    private func loQueSeSincroniza(_ escenario: String, sufijo: String) {
        launch(escenario, ready: "Lo que se sincroniza")
        let fila = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'sinc-playlist:'")).firstMatch
        XCTAssertTrue(fila.waitForExistence(timeout: 5), "Tiene que haber alguna playlist")
        fila.tap()
        // Con su explicación de subtítulo, la etiqueta del botón empieza por el título.
        let no = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "No sincronizar esto")).firstMatch
        XCTAssertTrue(no.waitForExistence(timeout: 5))
        anclado(no, a: fila)
        captura("68b_cuenta_sincronizado_menu\(sufijo)")
        no.tap()
        XCTAssertTrue(any("Sólo en este dispositivo").waitForExistence(timeout: 5), "Tiene que decir «Sólo en este dispositivo»")
        shot("solo-aqui")
        fila.tap()
        app.buttons["Quitar de todos mis dispositivos"].tap()
        XCTAssertTrue(any("de todos tus dispositivos?").waitForExistence(timeout: 5), "Tiene que pedir confirmación")
        captura("68c_cuenta_quitar_de_todos\(sufijo)")
        app.alerts.firstMatch.buttons["Cancelar"].tap()
    }
}
