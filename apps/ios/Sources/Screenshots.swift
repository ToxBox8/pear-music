import SwiftUI
import UIKit

// MARK: - Modo de demostración para las capturas
// `-screenshotScenario <nombre>` (argumento de lanzamiento, llega por UserDefaults) abre la app
// en uno de los estados de `ScreenshotTest` de Android con los mismos datos de ejemplo y sin red:
// 6 canciones, 3 playlists y «Blinding Lights» en pausa en 1:14 de 3:20. La CI (ios.yml) lanza
// cada escenario en el simulador del iPhone 16 y guarda la captura con el mismo nombre.
enum Demo {
    enum Tab: String { case home, reels, library, settings }
    enum Route { case favorites, themePicker, artist, downloads, playlists, folder, artists, manage, badges,
                 cuenta, cuentaCrear, cuentaClave, cuentaEntrar, cuentaComprobar, cuentaBorrar, cuentaBorrarAhora, cuentaBorrarAhoraClave,
                 cuentaSinCrearAbierto, cuentaSeguridad, cuentaCerrarSesion, cuentaCerrarSesionUnico, cuentaTerminos,
                 cuentaQr, cuentaQrEmojis, cuentaAnadir, cuentaAnadirEmojis, cuentaConectada, cuentaSincronizado, cuentaBloqueado,
                 cuentaPulsos, cuentaPulsosVacio, cuentaPulsosSinCuenta,
                 cuentaCodigo, cuentaCodigoMal, cuentaCodigoCanjeado,
                 // 3-C (bloque 3): «Tu perfil» y Avisos vacío, apilados en Inicio.
                 perfil, avisosVacio,
                 // 3-D: una encuesta a medias (81) y enviada (82).
                 cuentaEncuesta, cuentaEncuestaVacia, cuentaEncuestaGracias,
                 // 3-E: «Música propia», una playlist mezclada y Ajustes › Descargas.
                 musicaPropia, mezcla, descargasAjustes }

    struct Scenario {
        var theme: AppTheme = .glass
        var deck: DeckStyle = .normal
        var appearance = "light"
        var playing = true
        var tab: Tab = .home
        var route: Route?
        var showPlayer = false
        var showJam = false
        var showImport = false
        /// «Importar música» (90b–90g): el paso ya abierto ("guia:dispositivo", "guia:spotify", "guia:youtube",
        /// "enlace:youtube"), el resumen del final (90f) o el error (90g), como `ImportarMusicaTest` en Android.
        var importPaso: String? = nil
        var importResumen = false
        var importError = false
        var barStyle = "classic"
        var discover = true
        /// Texto ya escrito en el buscador de Inicio (tráiler v2).
        var query = ""
        /// Carpetas de playlists (3.0, bloque 1): Gimnasio (con Pierna dentro) y Viajes, como ScreenshotTest.
        var folders = false
        /// Con la carpeta abierta, la hoja «Mover a…» de su primera playlist.
        var showMove = false
        /// Artistas seguidos (3.0, bloque 1): Tu música › Artistas con «Siguiendo» elegido.
        var artistsFollowing = false
        /// Inicio con «Novedades de tus artistas» (dos con la marca «Nuevo»), sin red.
        var releases = false
        /// Con los tres seguidos de `followed` (sin cambiar de pantalla).
        var followed = false
        /// Biblioteca con «Tu música» en el modo de ordenar (flechas y asa).
        var musicEditing = false
        /// Playlists en el modo «Ordenar» (sólo arrastrando; paso C).
        var playlistsOrdering = false
        /// Sólo los tests de interfaz: 24 playlists más, para que la cuadrícula pase de la pantalla (desplazamiento al
        /// borde en el modo «Ordenar»). No es una captura.
        var manyPlaylists = false
        /// «Reducir movimiento» para el temblor del modo «Ordenar» (prompt 2-0): las portadas llevan el borde en vez de
        /// temblar. Lo llevan las capturas de «Ordenar», como en Android (`ScreenshotTest` lo fuerza en todas), para
        /// que la pantalla se quede quieta y salga recta.
        var reduceMotion = false
        /// 3-C: con la cuenta de prueba (y su nombre, saldo 1.250 y, si `fundador`, el marco), como `MascotaShotTest`.
        var cuenta = false
        var nombreCuenta = "Ana"
        var fundador = true
        /// 3-C: la pantalla de mantenimiento (nivel 3 sin firma), captura 78.
        var mantenimiento = false
        /// 3-E: las cinco canciones propias de `MusicaPropiaShotTest`, con el archivo de las `propias` primeras aquí.
        var propias: Int? = nil
        /// 3-E: al abrir, el aviso del final de añadir («anadir») o el de falta de espacio («sinEspacio»), 87 y 87b.
        var avisoMusica: String? = nil
        /// 69b/69c (modo fútbol): la cápsula «Bloqueado» arriba en Inicio; con `futbolDesliza`, a medio deslizar (69c).
        var futbol = false
        var futbolDesliza = false
        /// Sólo test de interfaz (F-10): reduce una carátula de 8000×8000 y lo dice en un aviso.
        var caratulaEnorme = false
    }

    /// Los mismos nombres que las PNG de Android (shared/design/compare_shots.py los empareja).
    static let scenarios: [String: Scenario] = [
        "01_biblioteca_cristal": Scenario(tab: .library),
        "02_biblioteca_cristal_oscuro": Scenario(appearance: "dark", tab: .library),
        "03_biblioteca_aire": Scenario(theme: .air, tab: .library),
        "04_biblioteca_neon": Scenario(theme: .neon, tab: .library),
        "05_biblioteca_sistema": Scenario(theme: .plain, tab: .library),
        "06_playlist": Scenario(tab: .library, route: .favorites),
        "07_ajustes": Scenario(tab: .settings),
        "08_temas": Scenario(tab: .settings, route: .themePicker),
        "09_reproductor_normal": Scenario(showPlayer: true),
        "10_reproductor_casete": Scenario(deck: .cassette, showPlayer: true),
        "11_reproductor_vinilo": Scenario(deck: .vinyl, showPlayer: true),
        "12_reproductor_air": Scenario(theme: .air, deck: .air, showPlayer: true),
        "13_reproductor_neon": Scenario(theme: .neon, showPlayer: true),
        "14_jam": Scenario(playing: false, showJam: true),
        "15_importar": Scenario(playing: false, showImport: true),
        // 3-E bis (DECISIONS 111 y 113): la hoja «Importar música» y sus pasos, en claro y oscuro, como ImportarMusicaTest.
        "90_importar_musica": Scenario(playing: false, tab: .library, showImport: true),
        "90_importar_musica_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, showImport: true),
        "90b_guia_dispositivo": Scenario(playing: false, tab: .library, showImport: true, importPaso: "guia:dispositivo"),
        "90b_guia_dispositivo_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, showImport: true, importPaso: "guia:dispositivo"),
        "90c_guia_spotify": Scenario(playing: false, tab: .library, showImport: true, importPaso: "guia:spotify"),
        "90c_guia_spotify_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, showImport: true, importPaso: "guia:spotify"),
        "90d_guia_youtube": Scenario(playing: false, tab: .library, showImport: true, importPaso: "guia:youtube"),
        "90d_guia_youtube_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, showImport: true, importPaso: "guia:youtube"),
        "90e_enlace_youtube": Scenario(playing: false, tab: .library, showImport: true, importPaso: "enlace:youtube"),
        "90e_enlace_youtube_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, showImport: true, importPaso: "enlace:youtube"),
        "90f_importar_resumen": Scenario(playing: false, tab: .library, showImport: true, importResumen: true),
        "90f_importar_resumen_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, showImport: true, importResumen: true),
        "90g_importar_error": Scenario(playing: false, tab: .library, showImport: true, importPaso: "enlace:youtube", importError: true),
        "90g_importar_error_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, showImport: true, importPaso: "enlace:youtube", importError: true),
        // 91 (portada propia de una canción) no tiene captura en iOS: es el selector de fotos del sistema.
        "92_perfil_sin_cuenta": Scenario(playing: false, route: .perfil),
        "92_perfil_sin_cuenta_oscuro": Scenario(appearance: "dark", playing: false, route: .perfil),
        "92b_perfil_con_cuenta": Scenario(playing: false, route: .perfil, cuenta: true),
        "92b_perfil_con_cuenta_oscuro": Scenario(appearance: "dark", playing: false, route: .perfil, cuenta: true),
        "93_tu_musica": Scenario(playing: false, tab: .library, propias: 3),
        "93_tu_musica_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, propias: 3),
        // x.1.1 (1.5 y 1.3): con Descubrir oculta y Ajustes arriba quedan dos pestañas; tienen que ir centradas.
        "37_barra_dos_pestanas": Scenario(playing: false, discover: false),
        "38_barra_simpmusic_dos": Scenario(playing: false, barStyle: "simpmusic", discover: false),
        // Carpetas de playlists (3.0, bloque 1).
        "43_carpetas": Scenario(tab: .library, route: .playlists, folders: true),
        "44_carpetas_oscuro": Scenario(appearance: "dark", tab: .library, route: .playlists, folders: true),
        "45_carpeta": Scenario(tab: .library, route: .folder, folders: true),
        "46_mover_a": Scenario(tab: .library, route: .folder, folders: true, showMove: true),
        "46_mover_a_oscuro": Scenario(appearance: "dark", tab: .library, route: .folder, folders: true, showMove: true),
        // Seguir artistas (3.0, bloque 1).
        "47_artistas_siguiendo": Scenario(tab: .library, route: .artists, artistsFollowing: true),
        "48_inicio_novedades": Scenario(playing: false, releases: true),
        // Página del artista (sin shu en «Seguir»: el único shu es Reproducir) y Eliminar de la biblioteca.
        "49_artista_seguir": Scenario(playing: false, route: .artist),
        "50_artista_siguiendo": Scenario(playing: false, route: .artist, followed: true),
        "51_eliminar_biblioteca": Scenario(playing: false, tab: .settings, route: .manage),
        // Insignia «NUEVO» sobre una portada clara (washi) y otra casi negra (sumi), en claro y en oscuro.
        "52_insignia_nuevo_claro": Scenario(playing: false, route: .badges),
        "52_insignia_nuevo_oscuro": Scenario(appearance: "dark", playing: false, route: .badges),
        // «Tu música» ordenando: «Hecho», flechas y asa (revisión del bloque 1).
        "53_tu_musica_ordenar": Scenario(playing: false, tab: .library, musicEditing: true),
        // Modo «Ordenar» de Playlists (paso C de menús y gestos): sin barra, asas ni buscador.
        "54_playlists_ordenar": Scenario(playing: false, tab: .library, route: .playlists, folders: true, playlistsOrdering: true, reduceMotion: true),
        "55_playlists_ordenar_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, route: .playlists, folders: true, playlistsOrdering: true, reduceMotion: true),
        // Cuenta 3.0 (bloque 2, 2-C paso 3): Ajustes › Cuenta, como ScreenshotTest.cuenta_* de Android.
        "56_cuenta_sin_crear": Scenario(tab: .settings, route: .cuenta),
        "56_cuenta_sin_crear_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuenta),
        // Pulir 2 · opción A: sin cuenta, con «Qué ganas con la cuenta» abierto.
        "56b_cuenta_sin_crear_abierto": Scenario(tab: .settings, route: .cuentaSinCrearAbierto),
        "57_cuenta_crear": Scenario(tab: .settings, route: .cuentaCrear),
        "57_cuenta_crear_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuentaCrear),
        "58_cuenta_tu_clave": Scenario(tab: .settings, route: .cuentaClave),
        "58_cuenta_tu_clave_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuentaClave),
        "59_cuenta_entrar": Scenario(tab: .settings, route: .cuentaEntrar),
        "59_cuenta_entrar_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuentaEntrar),
        // La 60 («Dispositivos») ya no existe (DECISIONS 101): el menú de un dispositivo (60, 60b, 60c) lo capturan
        // los CuentaUITests, porque hay que tocarlo.
        "61_cuenta_comprobar": Scenario(tab: .settings, route: .cuentaComprobar),
        "61_cuenta_comprobar_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuentaComprobar),
        "62_cuenta_borrar": Scenario(tab: .settings, route: .cuentaBorrar),
        "62_cuenta_borrar_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuentaBorrar),
        "62b_cuenta_borrar_ahora": Scenario(tab: .settings, route: .cuentaBorrarAhora),
        "62b_cuenta_borrar_ahora_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuentaBorrarAhora),
        "62b_cuenta_borrar_ahora_neon": Scenario(theme: .neon, appearance: "dark", tab: .settings, route: .cuentaBorrarAhora),
        "62c_cuenta_borrar_ahora_clave": Scenario(tab: .settings, route: .cuentaBorrarAhoraClave),
        // Móvil nuevo por QR (2-E): el QR del nuevo, sus emojis, «¿Añadir…?» del viejo y sus emojis.
        "63_cuenta_qr": Scenario(tab: .settings, route: .cuentaQr),
        "64_cuenta_qr_emojis": Scenario(tab: .settings, route: .cuentaQrEmojis),
        "65_cuenta_anadir": Scenario(tab: .settings, route: .cuentaAnadir),
        "66_cuenta_anadir_emojis": Scenario(tab: .settings, route: .cuentaAnadirEmojis),
        // Pulir el bloque 2: Ajustes › Cuenta con la cuenta puesta («Añadir un móvil», el estado de la sincronización).
        "67_cuenta_conectada": Scenario(tab: .settings, route: .cuentaConectada),
        "67_cuenta_conectada_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuentaConectada),
        // Pulir 2 · opción A: con «Seguridad y cuenta» abierto.
        "67b_cuenta_seguridad": Scenario(tab: .settings, route: .cuentaSeguridad),
        "67b_cuenta_seguridad_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuentaSeguridad),
        // PULIR #5: «Lo que se sincroniza» con la biblioteca de ejemplo.
        // Pulir 2 #1: con carpetas y seguidos, cada fila con su imagen, en claro y en oscuro.
        "68_cuenta_sincronizado": Scenario(tab: .settings, route: .cuentaSincronizado, folders: true, followed: true),
        "68_cuenta_sincronizado_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuentaSincronizado, folders: true, followed: true),
        // Pulir 2 #2, modo fútbol: la cápsula y la fila dicen por qué no se llega al servidor.
        "69_cuenta_bloqueado": Scenario(tab: .settings, route: .cuentaBloqueado),
        // Pulir 2 · notas de la opción A #4: cerrar sesión (70b, siendo el único dispositivo) y los términos nuevos (71).
        "70_cuenta_cerrar_sesion": Scenario(tab: .settings, route: .cuentaCerrarSesion),
        "70_cuenta_cerrar_sesion_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuentaCerrarSesion),
        "70b_cuenta_cerrar_sesion_unico": Scenario(tab: .settings, route: .cuentaCerrarSesionUnico),
        "70b_cuenta_cerrar_sesion_unico_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuentaCerrarSesionUnico),
        "71_cuenta_terminos_nuevos": Scenario(tab: .settings, route: .cuentaTerminos),
        "71_cuenta_terminos_nuevos_oscuro": Scenario(appearance: "dark", tab: .settings, route: .cuentaTerminos),
        // Pulsos (bloque 3, 3-A): con saldo e historial, sin movimientos y sin cuenta, en claro y en oscuro (como Android).
        "72_pulsos": Scenario(tab: .home, route: .cuentaPulsos),
        "72_pulsos_oscuro": Scenario(appearance: "dark", tab: .home, route: .cuentaPulsos),
        "72b_pulsos_vacio": Scenario(tab: .home, route: .cuentaPulsosVacio),
        "72b_pulsos_vacio_oscuro": Scenario(appearance: "dark", tab: .home, route: .cuentaPulsosVacio),
        "72c_pulsos_sin_cuenta": Scenario(tab: .home, route: .cuentaPulsosSinCuenta),
        "72c_pulsos_sin_cuenta_oscuro": Scenario(appearance: "dark", tab: .home, route: .cuentaPulsosSinCuenta),
        // «Tengo un código» (3-B): vacío, mal escrito y ya canjeado, en claro y en oscuro (como Android).
        "72d_codigo": Scenario(tab: .home, route: .cuentaCodigo),
        "72d_codigo_oscuro": Scenario(appearance: "dark", tab: .home, route: .cuentaCodigo),
        "72e_codigo_mal": Scenario(tab: .home, route: .cuentaCodigoMal),
        "72e_codigo_mal_oscuro": Scenario(appearance: "dark", tab: .home, route: .cuentaCodigoMal),
        "72f_codigo_canjeado": Scenario(tab: .home, route: .cuentaCodigoCanjeado),
        "72f_codigo_canjeado_oscuro": Scenario(appearance: "dark", tab: .home, route: .cuentaCodigoCanjeado),
        // La mascota, la cabecera de Inicio y «Tu perfil» (3-C), como MascotaShotTest de Android (el menú ⋯ abierto, la 74,
        // la sacan los tests de interfaz: `CabeceraInicioUITests`).
        "73_inicio_cabecera": Scenario(playing: false, cuenta: true),
        "73_inicio_cabecera_oscuro": Scenario(appearance: "dark", playing: false, cuenta: true),
        "73b_inicio_sin_cuenta": Scenario(playing: false),
        "73b_inicio_sin_cuenta_oscuro": Scenario(appearance: "dark", playing: false),
        "75_perfil": Scenario(playing: false, route: .perfil, cuenta: true),
        "75_perfil_oscuro": Scenario(appearance: "dark", playing: false, route: .perfil, cuenta: true),
        "75b_perfil_sin_nombre": Scenario(playing: false, route: .perfil, cuenta: true, nombreCuenta: "", fundador: false),
        "76_perfil_sin_cuenta": Scenario(playing: false, route: .perfil),
        "76_perfil_sin_cuenta_oscuro": Scenario(appearance: "dark", playing: false, route: .perfil),
        "77_avisos_vacio": Scenario(playing: false, route: .avisosVacio),
        "77_avisos_vacio_oscuro": Scenario(appearance: "dark", playing: false, route: .avisosVacio),
        "78_mantenimiento": Scenario(playing: false, mantenimiento: true),
        "78_mantenimiento_oscuro": Scenario(appearance: "dark", playing: false, mantenimiento: true),
        "79_jam_nombre_cuenta": Scenario(playing: false, showJam: true, cuenta: true),
        "79_jam_nombre_cuenta_oscuro": Scenario(appearance: "dark", playing: false, showJam: true, cuenta: true),
        // Encuestas (3-D): respondiendo (81) y enviada (82), como ScreenshotTest.encuesta* de Android.
        "81_encuesta": Scenario(tab: .home, route: .cuentaEncuesta),
        "81_encuesta_oscuro": Scenario(appearance: "dark", tab: .home, route: .cuentaEncuesta),
        // 81b: sin contestar nada (para comprobar que «Enviar» está apagado; sólo tests de interfaz, F-6 de la revisión).
        "81b_encuesta_vacia": Scenario(tab: .home, route: .cuentaEncuestaVacia),
        "82_encuesta_gracias": Scenario(tab: .home, route: .cuentaEncuestaGracias),
        "82_encuesta_gracias_oscuro": Scenario(appearance: "dark", tab: .home, route: .cuentaEncuestaGracias),
        // Música propia (3-E), como MusicaPropiaShotTest de Android: tres aquí y dos en otros dispositivos (el + abierto,
        // 83b; tocar una que no está, 86; y su menú, 89, los sacan los tests de interfaz: `MusicaPropiaUITests`).
        "83_biblioteca_musica_propia": Scenario(playing: false, tab: .library, propias: 3),
        "83_biblioteca_musica_propia_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, propias: 3),
        "84_musica_propia": Scenario(playing: false, tab: .library, route: .musicaPropia, propias: 3),
        "84_musica_propia_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, route: .musicaPropia, propias: 3),
        "84b_musica_propia_ninguna_aqui": Scenario(playing: false, tab: .library, route: .musicaPropia, propias: 0),
        "85_playlist_mezclada_otro_dispositivo": Scenario(playing: false, tab: .library, route: .mezcla, propias: 0),
        "85_playlist_mezclada_otro_dispositivo_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, route: .mezcla, propias: 0),
        "87_resumen_anadir": Scenario(playing: false, tab: .library, propias: 3, avisoMusica: "anadir"),
        "87_resumen_anadir_oscuro": Scenario(appearance: "dark", playing: false, tab: .library, propias: 3, avisoMusica: "anadir"),
        "87b_sin_espacio": Scenario(playing: false, tab: .library, propias: 3, avisoMusica: "sinEspacio"),
        // Cápsula del modo fútbol en Inicio (DECISIONS 112), como AvisoFutbolTest de Android: 69b y, a medio deslizar, 69c.
        "69b_futbol_inicio": Scenario(playing: false, reduceMotion: true, futbol: true),
        "69b_futbol_inicio_oscuro": Scenario(appearance: "dark", playing: false, reduceMotion: true, futbol: true),
        "69c_futbol_deslizando": Scenario(playing: false, futbol: true, futbolDesliza: true),
        "88_ajustes_descargas": Scenario(playing: false, tab: .settings, route: .descargasAjustes, propias: 3),
        "88_ajustes_descargas_oscuro": Scenario(appearance: "dark", playing: false, tab: .settings, route: .descargasAjustes, propias: 3),
        // Sólo tests de interfaz (F-10 de la revisión): una carátula de etiqueta de 8000×8000 se reduce a 700 px sin morir.
        "ui_caratula_enorme": Scenario(playing: false, tab: .library, propias: 3, caratulaEnorme: true),
        // Sólo tests de interfaz (MusicaPropiaUITests): la Biblioteca con música propia, sin capturas propias.
        "ui_musica_propia": Scenario(playing: false, tab: .library, propias: 3),
        // Sólo tests de interfaz (BibliotecaUITests): Playlists con 24 playlists más, para el desplazamiento al borde.
        "ui_muchas_playlists": Scenario(playing: false, tab: .library, route: .playlists, manyPlaylists: true),
        // Sólo tests de interfaz: la Biblioteca con «Reducir movimiento», para ver que en «Ordenar» nada tiembla.
        "ui_reducir_movimiento": Scenario(playing: false, tab: .library, reduceMotion: true),
        // Sólo tests de interfaz (prompt 2-0b): Playlists con carpetas y «Reducir movimiento», para sacar de una carpeta.
        "ui_carpetas_reducir_movimiento": Scenario(playing: false, tab: .library, route: .playlists, folders: true, reduceMotion: true),
        // Tráiler v2 (4-11-2026): con `-demoCatalog YES` (DemoCatalog.swift), todo con canciones de Michael Bennet.
        "v2_01_inicio": Scenario(tab: .home),
        "v2_02_busqueda": Scenario(tab: .home, query: "Michael Bennet"),
        "v2_03_artista": Scenario(tab: .home, route: .artist),
        "v2_04_biblioteca": Scenario(tab: .library),
        "v2_05_descargas": Scenario(tab: .library, route: .downloads),
        "v2_06_reproductor": Scenario(showPlayer: true),
        "v2_07_aire": Scenario(theme: .air, tab: .library),
        "v2_08_neon": Scenario(theme: .neon, tab: .library),
        "v2_09_sistema": Scenario(theme: .plain, tab: .library),
        "v2_10_casete": Scenario(deck: .cassette, showPlayer: true),
        "v2_11_vinilo": Scenario(deck: .vinyl, showPlayer: true),
        "v2_12_air": Scenario(theme: .air, deck: .air, showPlayer: true),
        "v2_13_jam": Scenario(showJam: true),
        "v2_14_importar": Scenario(playing: false, showImport: true),
    ]

    /// Sólo en el simulador (revisión del bloque 2, B2-1): en un iPhone de verdad no hay modo de capturas. Con la app
    /// firmada para desarrollo (AltStore, iloader), `devicectl` puede lanzarla con argumentos, y la cuenta de mentira de
    /// los escenarios de la cuenta se salta Face ID (`CuentaPear.presencia`). Las capturas y los CuentaUITests van en
    /// el simulador (ios.yml), así que no pierden nada.
    static let current: Scenario? = {
        #if targetEnvironment(simulator)
        return UserDefaults.standard.string(forKey: "screenshotScenario").flatMap { scenarios[$0] }
        #else
        return nil
        #endif
    }()
    static var isActive: Bool { current != nil }

    /// Sólo los tests de interfaz (bloque N): `-camaraLenta 0.05` frena todas las animaciones de la ventana (Core
    /// Animation) para fotografiar un zoom a mitad, y `-abrirSolo <qué>` lo abre la app sola a los 4 s (sin el toque del
    /// test, que esperaría a que acabe la animación): `jamMas` (el Jam desde el + de Biblioteca), `jamSinOrigen` (como
    /// por un enlace) o `reproductor` (desde el mini). Sin escenario no hace nada.
    static var camaraLenta: Float? {
        guard isActive else { return nil }
        let v = UserDefaults.standard.float(forKey: "camaraLenta")
        return v > 0 && v < 1 ? v : nil
    }
    static var abrirSolo: String? { isActive ? UserDefaults.standard.string(forKey: "abrirSolo") : nil }
    /// Sólo los tests (`-fotoMitad YES`): la app se fotografía a sí misma (todas sus ventanas, también la capa del
    /// arrastre y los menús) en un momento que el test no puede pillar, porque XCTest no hace capturas mientras el
    /// dedo sigue apretado. Va a /tmp/jiyu-uitests/paridad-<nombre>.png (el simulador escribe en el disco del Mac).
    /// Devuelve qué pasó («foto-ok», «foto-apagada», «foto-sin-ventana» o el error), para el registro del test.
    @MainActor @discardableResult static func fotoMitad(_ nombre: String) -> String {
        guard isActive, UserDefaults.standard.bool(forKey: "fotoMitad") else { return "foto-apagada" }
        guard let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return "foto-sin-escena" }
        let ventanas = escena.windows.filter { !$0.isHidden }.sorted { $0.windowLevel.rawValue < $1.windowLevel.rawValue }
        guard let base = ventanas.first else { return "foto-sin-ventana" }
        let png = UIGraphicsImageRenderer(bounds: base.bounds).pngData { _ in
            ventanas.forEach { $0.drawHierarchy(in: $0.frame, afterScreenUpdates: false) }
        }
        // Además, lo que se ve en este instante (capas de presentación): `drawHierarchy` pinta cada capa ya en su sitio
        // final, y a mitad de una transición del sistema (el zoom) sólo daba el antes o el después.
        let enCurso = UIGraphicsImageRenderer(bounds: base.bounds).pngData { ctx in
            for v in ventanas {
                ctx.cgContext.saveGState()
                ctx.cgContext.translateBy(x: v.frame.minX, y: v.frame.minY)
                (v.layer.presentation() ?? v.layer).render(in: ctx.cgContext)
                ctx.cgContext.restoreGState()
            }
        }
        let carpeta = URL(fileURLWithPath: "/tmp/jiyu-uitests", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
            try png.write(to: carpeta.appendingPathComponent("paridad-\(nombre).png"))
            try enCurso.write(to: carpeta.appendingPathComponent("paridad-\(nombre)-en-curso.png"))
            return "foto-ok"
        } catch {
            return "foto-error-\((error as NSError).code)"
        }
    }

    /// Sólo los tests: el menú propio se queda en este punto de su apertura (0–1), para la captura a mitad.
    static var menuProgreso: Double? {
        guard isActive, let t = UserDefaults.standard.string(forKey: "menuProgreso"), let v = Double(t), v >= 0, v < 1 else { return nil }
        return v
    }

    static let songs = [
        Song(id: "a1", title: "Blinding Lights", artist: "The Weeknd", thumbnail: nil),
        Song(id: "a2", title: "Levitating", artist: "Dua Lipa", thumbnail: nil),
        Song(id: "a3", title: "Quevedo: Bzrp Music Sessions, Vol. 52", artist: "Bizarrap y Quevedo", thumbnail: nil),
        Song(id: "a4", title: "Flowers", artist: "Miley Cyrus", thumbnail: nil),
        Song(id: "a5", title: "As It Was", artist: "Harry Styles", thumbnail: nil),
        Song(id: "a6", title: "Tití Me Preguntó", artist: "Bad Bunny", thumbnail: nil),
    ]

    /// Ajustes del escenario, antes de que se lea ninguna preferencia.
    static func prepare() {
        guard let s = current else { return }
        let d = UserDefaults.standard
        d.set(s.theme.rawValue, forKey: "theme")
        d.set(s.deck.rawValue, forKey: "deck")
        d.set(s.appearance, forKey: "appearance")
        d.set(true, forKey: "airDeckOffered")
        d.set("home", forKey: "searchPlacement")
        d.set("recent", forKey: "playlistSort")
        // Los órdenes guardados por un escenario anterior (los tests de interfaz ordenan de verdad) no pasan al siguiente.
        ["musicOrder", "playlistOrder", "pinnedOrder", "albumOrder"].forEach { d.removeObject(forKey: $0) }
        d.set("recent", forKey: "albumSort")
        d.set("", forKey: "jamName")
        d.set(s.cuenta ? s.nombreCuenta : "", forKey: "accountName")
        d.set(s.barStyle, forKey: "barStyle")
        d.set(s.discover, forKey: "showDiscover")
    }

    /// Los mismos pasos que `seed()` en ScreenshotTest.kt, en el mismo orden.
    @MainActor static func seed(_ library: Library) {
        songs.prefix(4).forEach { library.toggleFavorite($0) }
        songs.forEach { library.markPlayed($0) }
        library.playlists = [
            Playlist(name: "Para correr", songs: Array(songs.prefix(5)), icon: "figure.run", tint: 3),
            Playlist(name: "Viaje a la playa", songs: Array(songs.dropFirst()), icon: "beach.umbrella.fill", tint: 4),
            Playlist(name: "Noche", songs: Array(songs.prefix(2))),
        ]
        // «Tus álbumes»: los mismos tres álbumes guardados que ScreenshotTest de Android (PARIDAD.md, 14-11-2026).
        let albums = [("After Hours", "The Weeknd", "2020"), ("Un Verano Sin Ti", "Bad Bunny", "2022"),
                      ("Future Nostalgia", "Dua Lipa", "2020")]
        for (i, a) in albums.enumerated() {
            library.playlists.append(Playlist(name: a.0, songs: Array(songs.dropFirst(i).prefix(4)),
                                              album: AlbumInfo(browseId: "MPREb_\(i)", subtitle: "\(a.1) • \(a.2)")))
        }
        if current?.manyPlaylists == true {
            for i in 1...24 { library.playlists.append(Playlist(name: String(format: "Lista %02d", i), songs: Array(songs.prefix(1 + i % 4)), tint: i % 8)) }
        }
        // Carpetas (3.0, bloque 1): los mismos pasos que seedFolders() en ScreenshotTest.kt.
        if current?.folders == true {
            library.playlists.append(Playlist(name: "Fuerza", songs: Array(songs.prefix(3)), icon: "dumbbell.fill", tint: 5))
            library.playlists.append(Playlist(name: "Domingo lento", songs: Array(songs.suffix(3)), icon: "moon.stars.fill", tint: 6))
            let gym = library.createFolder("Gimnasio")
            let pierna = library.createFolder("Pierna", in: gym)
            let viajes = library.createFolder("Viajes")
            for (name, folder) in [("Para correr", gym), ("Fuerza", gym), ("Noche", pierna), ("Viaje a la playa", viajes)] {
                if let p = library.playlists.first(where: { $0.name == name }) { library.movePlaylist(p.id, to: folder) }
            }
            folderID = gym
        }
        // Música propia (3-E): las referencias en la biblioteca y los archivos (de mentira) de las primeras, con la carátula
        // de las dos primeras, y la playlist mezclada de la 85. Los mismos datos que `MusicaPropiaShotTest`.
        if let aqui = current?.propias {
            let dir = LocalMusic.dir
            try? FileManager.default.removeItem(at: dir)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            for s in propias.prefix(aqui) {
                try? Data([1, 2, 3]).write(to: dir.appendingPathComponent("\(s.id.dropFirst(6)).\(s.local?.fmt ?? "mp3")"))
            }
            for (i, colores) in [(UIColor(red: 0.24, green: 0.35, blue: 0.5, alpha: 1), UIColor(red: 0.89, green: 0.66, blue: 0.23, alpha: 1)),
                                 (UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1), UIColor(red: 0.71, green: 0.2, blue: 0.06, alpha: 1))].enumerated() where i < aqui {
                let img = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300)).image { c in
                    let g = CGGradient(colorsSpace: nil, colors: [colores.0.cgColor, colores.1.cgColor] as CFArray, locations: [0, 1])!
                    c.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 300, y: 300), options: [])
                }
                try? img.jpegData(compressionQuality: 0.85)?.write(to: dir.appendingPathComponent("\(propias[i].id.dropFirst(6)).jpg"))
            }
            LocalMusic.shared.refrescar()
            library.localSongs = propias
            if current?.route == .mezcla {
                var p = Playlist(name: "Mezcla del finde", songs: [songs[0], propias[0], songs[1], propias[1], propias[3]], icon: "party.popper.fill", tint: 5)
                p.id = UUID(uuidString: "0000000E-0000-4000-8000-000000000085")!
                library.playlists.append(p)
            }
        }
        if current?.artistsFollowing == true || current?.releases == true || current?.followed == true {
            for a in followed.reversed() { library.follow(browseId: a.browseId, name: a.name, thumbnail: nil, since: a.since) }
        }
    }

    /// Las canciones propias de `MusicaPropiaShotTest` (3-E): huellas de mentira, sin archivo de verdad.
    static let propias: [Song] = [
        ("a", "Maqueta del garaje", "Los Lunes", Int64(214_000), "Demos 2019", "flac"),
        ("b", "Directo en la sala Clamores", "Los Lunes", 305_000, "En directo", "mp3"),
        ("c", "Nana para Lía", "", 98_000, nil, "m4a"),
        ("d", "Concierto de fin de curso", "Conservatorio de Gijón", 1_200_000, nil, "wav"),
        ("e", "Grabación del móvil", "", 60_000, nil, "ogg"),
    ].map { Song(id: "local:" + String(repeating: $0.0, count: 26), title: $0.1, artist: $0.2, thumbnail: nil,
                 local: LocalInfo(dur: $0.3, album: $0.4, fmt: $0.5)) }

    /// Los mismos seguidos que `seedFollowed()` en ScreenshotTest.kt (sin foto: las capturas no tienen red).
    static let followed = [
        FollowedArtist(browseId: "UCdemo-bad-bunny", name: "Bad Bunny", since: 1_794_657_600_000),
        FollowedArtist(browseId: "UCdemo-dua-lipa", name: "Dua Lipa", since: 1_793_534_400_000),
        FollowedArtist(browseId: "UCdemo-rosalia", name: "Rosalía", since: 1_791_547_200_000),
    ]

    /// «Novedades de tus artistas» del escenario 48: las dos primeras, «Nuevo». Las mismas que `releasePicks` en Android.
    static let releasePicks: [ReleasePick] = [
        ("MPREb_r1", "Verano 26", "Álbum • Bad Bunny • 2026", true),
        ("MPREb_r2", "Neon Nights", "Single • Dua Lipa • 2026", true),
        ("MPREb_r3", "Luz", "Álbum • Rosalía • 2026", false),
        ("MPREb_r4", "After Midnight", "EP • The Weeknd • 2026", false),
    ].map { ReleasePick(item: ReleaseItem(id: $0.0, title: $0.1, subtitle: $0.2, thumbnail: nil), isNew: $0.3) }

    /// La página de artista de los escenarios 49 y 50, sin red. La misma que `ScreenshotTest.artistPage` en Android.
    static let artist = RemoteArtist(id: "UCdemo-bad-bunny", name: "Bad Bunny", subtitle: "Artista", thumbnail: nil)
    static let artistPage = ArtistPage(
        name: "Bad Bunny", thumbnail: nil, songs: [songs[5]],
        albums: [RemoteCollection(id: "MPREb_1", title: "Un Verano Sin Ti", subtitle: "Álbum • Bad Bunny • 2022", thumbnail: nil)],
        singles: [RemoteCollection(id: "MPREb_r1", title: "Verano 26", subtitle: "Single • Bad Bunny • 2026", thumbnail: nil)])

    /// La carpeta que abre el escenario `.folder` (Gimnasio).
    @MainActor static var folderID: String?

    /// Estado del reproductor y hojas abiertas.
    @MainActor static func apply(player: Player, jam: JamService) {
        guard let s = current else { return }
        let queue = DemoCatalog.isActive ? DemoCatalog.songs : songs
        if s.playing { player.preview(queue: queue, index: 0, progress: 74, duration: 200) }
        player.showFullPlayer = s.showPlayer
        jam.showSheet = s.showJam
        // 3-C: el saldo y el marco de la cuenta de prueba; Avisos vacío; el mantenimiento.
        if s.cuenta { PulsosEstado.shared.vistaDePrueba(.init(saldo: 1250, expansiones: s.fundador ? [PulsosModel.marcoFundador] : [])) }
        if s.route == .avisosVacio { AvisosStore.shared.estadoDePrueba(.listo([], sinConexion: false)) }
        // Música propia (3-E): el aviso del final de añadir (87) y el de falta de espacio (87b), como Android.
        if s.avisoMusica == "anadir" {
            var r = LocalMusic.Resumen()
            r.nuevas = Array(propias.prefix(3)); r.yaEstaban = 1; r.fallos = [("Comprada en iTunes.m4p", .protegido)]
            LocalMusic.avisar(r) {}
        } else if s.avisoMusica == "sinEspacio" {
            AppAlert.show(L("No hay espacio suficiente"),
                          message: L("Para añadir lo que has elegido hacen falta unos {0} libres y quedan {1}. Libera espacio y vuelve a intentarlo.",
                                     "1,6 GB", "820 MB")) // i18n: no
        }
        if s.caratulaEnorme {
            // Fuera del hilo principal, como al añadir de verdad (DECISIONS 124).
            Task {
                let r = await Task.detached(priority: .userInitiated) { LocalMusic.pruebaCaratulaEnorme() }.value
                AppAlert.show("Carátula enorme", message: r) // i18n: no
            }
        }
        if s.futbol {
            let ahora = Date().timeIntervalSince1970 * 1000
            var v = VistaSync(ultimaOk: 0, pendiente: true, sinRed: true)
            v.bloqueado = true; v.reintentoEn = ahora + 4 * 60_000
            SyncBiblioteca.shared.vistaDePrueba(v)
        }
        if s.mantenimiento {
            Incident.shared.estadoDePrueba(.init(level: 3, message: "Estamos actualizando los servidores. Vuelve en un rato.", counter: 1)) // i18n: no
        }
    }
}

/// Abre la pantalla del escenario dentro de un NavigationStack (sin animación de entrada).
private struct DemoRoute<Destination: View>: ViewModifier {
    let route: Demo.Route
    @ViewBuilder let destination: () -> Destination
    @State private var pushed = false

    func body(content: Content) -> some View {
        content
            .navigationDestination(isPresented: $pushed, destination: destination)
            .task {
                guard Demo.current?.route == route, !pushed else { return }
                try? await Task.sleep(nanoseconds: 300_000_000)
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { pushed = true }
            }
    }
}

extension View {
    func demoRoute<D: View>(_ route: Demo.Route, @ViewBuilder destination: @escaping () -> D) -> some View {
        modifier(DemoRoute(route: route, destination: destination))
    }
}

/// Capturas 52: la insignia «NUEVO» sobre una portada clara y otra casi negra (sólo tokens), con el fondo del tema.
/// Igual que `ScreenshotTest.insignia_nuevo_*` en Android.
struct NewBadgePreview: View {
    var body: some View {
        HStack(spacing: 14) {
            ForEach([Tokens.Brand.washi, Tokens.Brand.sumi], id: \.self) { cover in
                RoundedRectangle(cornerRadius: Tokens.Radius.artworkCard, style: .continuous)
                    .fill(cover)
                    .frame(width: 150, height: 150)
                    .overlay(alignment: .topLeading) { NewBadge().padding(8) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .themed()
    }
}
