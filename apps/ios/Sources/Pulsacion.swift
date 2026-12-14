import Foundation

/// Cuánto duró la última pulsación de un botón con menú (la fila de canción, DECISIONS 121): mantener pulsado sólo abre
/// el menú, nunca toca. En SwiftUI el `Button` de la fila y el `.contextMenu` de su padre compiten: si el menú no llega a
/// empezar antes de soltar (el hilo principal ocupado, el simulador lento), soltar cuenta como un toque y la canción
/// empezaba a sonar. Con esto, una pulsación de `larga` segundos o más no dispara la acción aunque el menú no salga, como
/// `detectTapGestures` en Android (`Modifier.tactile`). Sin pulsación (VoiceOver, Control por botón) la acción sí va, y
/// también si la pulsación larga acabó hace más de `caducidad` (DECISIONS 123).
/// Sólo Foundation: lo prueba `scripts/tests/PulsacionTests.swift` en Linux.
struct Pulsacion {
    /// Lo que tarda iOS en abrir el menú de una fila al mantenerla pulsada.
    static let larga: TimeInterval = 0.5
    /// La marca de «pulsación larga, no hagas la acción» caduca sola pasado este tiempo desde que acabó (DECISIONS 123):
    /// una activación que llega después (VoiceOver tras una pulsación a medias) se hace. Antes (121) era 0,5 s, y si el
    /// menú del sistema cancelaba el «pulsado» del botón hacia los 0,5 s y la acción llegaba al soltar a los 2 s, la
    /// pulsación se tomaba por vieja y la canción sonaba (CI 48623432347).
    static let caducidad: TimeInterval = 3

    private(set) var desde: Date?
    private(set) var hasta: Date?

    /// El botón se ha pulsado (`isPressed` pasa a true). Borra siempre la marca de la pulsación anterior.
    mutating func empieza(_ t: Date = Date()) { desde = t; hasta = nil }
    /// El dedo se ha levantado o la pulsación se ha cancelado (`isPressed` pasa a false).
    mutating func acaba(_ t: Date = Date()) { if desde != nil && hasta == nil { hasta = t } }

    /// Lo que duró la pulsación hasta `ahora` (o hasta que acabó); nil si no hay ninguna.
    func duracion(_ ahora: Date = Date()) -> TimeInterval? { desde.map { (hasta ?? ahora).timeIntervalSince($0) } }

    /// Al llegar la acción del botón: true si viene de una pulsación larga (entonces no se hace nada). La marca se usa
    /// una vez: la siguiente acción sin pulsación nueva se hace.
    mutating func eraLarga(_ ahora: Date = Date()) -> Bool {
        defer { desde = nil; hasta = nil }
        guard let desde else { return false }
        let fin = hasta ?? ahora
        if ahora.timeIntervalSince(fin) > Self.caducidad { return false }
        return fin.timeIntervalSince(desde) >= Self.larga
    }
}

/// La pulsación de una fila, en una referencia: cambiarla no vuelve a dibujar la vista. Es el único sitio por el que
/// pasan la canción (`SongRowV11`), `BotonConMenu` (Inicio, la cola, el Jam) y `BotonEnlace` (DECISIONS 122).
final class CajaPulsacion {
    /// Sólo en el escenario de los tests (`-screenshotScenario`, nunca en la app normal): cada pulsar, soltar y acción.
    static var registrar: ((String) -> Void)?
    var p = Pulsacion()
    /// Cuándo empezó la última pulsación, sólo para el registro: la acción puede llegar antes que el soltar y gastar la
    /// pulsación (antes el registro decía entonces «suelta -1.00 s»).
    private var pulsadaDesde: Date?

    /// `isPressed` ha cambiado (se pasa tal cual como `alPulsar` de los estilos de botón).
    func cambia(_ pulsado: Bool) { cambia(pulsado, en: Date()) }
    func cambia(_ pulsado: Bool, en ahora: Date) {
        if pulsado { p.empieza(ahora) } else { p.acaba(ahora) }
        guard let r = Self.registrar else { return }
        if pulsado {
            pulsadaDesde = ahora
            r("pulsa")
        } else {
            r(pulsadaDesde.map { String(format: "suelta tras %.2f s", ahora.timeIntervalSince($0)) } ?? "suelta sin pulsación") // i18n: no
            pulsadaDesde = nil
        }
    }
    func eraLarga() -> Bool { eraLarga(en: Date()) }
    func eraLarga(en ahora: Date) -> Bool {
        let d = p.duracion(ahora)
        let larga = p.eraLarga(ahora)
        if let r = Self.registrar {
            r(d.map { String(format: larga ? "acción tras %.2f s: larga, no se hace" : "acción tras %.2f s: se hace", $0) } // i18n: no
              ?? "acción sin pulsación: se hace") // i18n: no
        }
        return larga
    }
}

/// Qué pantalla ha abierto un enlace con menú (DECISIONS 122): las carpetas y portadas de Playlists y Tus álbumes, las
/// filas de «Tu música», el carrusel de Fijados y los Fijados de Inicio. Eran `NavigationLink` con `.contextMenu` y
/// tenían el mismo fallo que la fila de canción (121): si el menú tardaba, soltar abría la pantalla. Ahora son un botón
/// que, al soltar, abre por estado (`.navigationDestination(isPresented:)`, fuera de las listas perezosas) sólo si no
/// fue una pulsación larga; sin pulsación (VoiceOver) abre como siempre.
struct Apertura<ID: Equatable> {
    private(set) var abierta: ID?
    var hayAbierta: Bool { abierta != nil }
    /// La acción del botón de `id`: abre sólo con un toque corto. Olvida la pulsación.
    mutating func suelta(_ id: ID, _ p: inout Pulsacion, _ ahora: Date = Date()) {
        if !p.eraLarga(ahora) { abierta = id }
    }
    /// Se ha vuelto atrás.
    mutating func cierra() { abierta = nil }
    /// Abre `id` (la pulsación ya se ha mirado en `CajaPulsacion.suelta`).
    mutating func abre(_ id: ID) { abierta = id }
}

extension CajaPulsacion {
    func suelta<ID: Equatable>(_ id: ID, en a: inout Apertura<ID>) { if !eraLarga() { a.abre(id) } }
}
