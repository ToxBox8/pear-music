import Foundation

/// Cuánto duró la última pulsación de un botón con menú (la fila de canción, DECISIONS 121): mantener pulsado sólo abre
/// el menú, nunca toca. En SwiftUI el `Button` de la fila y el `.contextMenu` de su padre compiten: si el menú no llega a
/// empezar antes de soltar (el hilo principal ocupado, el simulador lento), soltar cuenta como un toque y la canción
/// empezaba a sonar. Con esto, una pulsación de `larga` segundos o más no dispara la acción aunque el menú no salga, como
/// `detectTapGestures` en Android (`Modifier.tactile`). Sin pulsación (VoiceOver, Control por botón) la acción sí va.
/// Sólo Foundation: lo prueba `scripts/tests/PulsacionTests.swift` en Linux.
struct Pulsacion {
    /// Lo que tarda iOS en abrir el menú de una fila al mantenerla pulsada.
    static let larga: TimeInterval = 0.5
    /// Si la acción llega más tarde que esto tras soltar, no viene de esa pulsación (p. ej. VoiceOver después de un
    /// desplazamiento que dejó la pulsación a medias).
    static let margen: TimeInterval = 0.5

    private(set) var desde: Date?
    private(set) var hasta: Date?

    /// El botón se ha pulsado (`isPressed` pasa a true).
    mutating func empieza(_ t: Date = Date()) { desde = t; hasta = nil }
    /// El dedo se ha levantado o la pulsación se ha cancelado (`isPressed` pasa a false).
    mutating func acaba(_ t: Date = Date()) { if desde != nil { hasta = t } }

    /// Al llegar la acción del botón: true si viene de una pulsación larga (entonces no se hace nada). Olvida la pulsación.
    mutating func eraLarga(_ ahora: Date = Date()) -> Bool {
        defer { desde = nil; hasta = nil }
        guard let desde else { return false }
        let fin = hasta ?? ahora
        if ahora.timeIntervalSince(fin) > Self.margen { return false }
        return fin.timeIntervalSince(desde) >= Self.larga
    }
}

/// La pulsación de una fila, en una referencia: cambiarla no vuelve a dibujar la vista.
final class CajaPulsacion {
    var p = Pulsacion()
    func cambia(_ pulsado: Bool) { if pulsado { p.empieza() } else { p.acaba() } }
    func eraLarga() -> Bool { p.eraLarga() }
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
}

extension CajaPulsacion {
    func suelta<ID: Equatable>(_ id: ID, en a: inout Apertura<ID>) { a.suelta(id, &p) }
}
