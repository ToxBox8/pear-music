import SwiftUI

// Navegación del bloque N (docs/NAVEGACION.md; como `ui/Crecer.kt` de Android): lo que se abre desde un icono, el +, el
// ⋯, una portada o el mini reproductor crece desde ahí y vuelve ahí (en iOS 18 y después, con el zoom del sistema; antes,
// la hoja de siempre: diferencia aceptada, R7). Salir: «‹» arriba a la izquierda, en color neutro. Con «Reducir
// movimiento», el sistema cambia el zoom por un fundido.

extension Animation {
    /// El movimiento del bloque N (`mover` de Android): la curva «ui ease out» con su duración o, con «Reducir
    /// movimiento», un fundido de 0,15 s (docs/NAVEGACION.md).
    static func mover(_ duracion: Double) -> Animation {
        UIAccessibility.isReduceMotionEnabled ? .easeOut(duration: 0.15) : .uiEaseOut(duracion)
    }
}

/// De dónde crece cada cosa: un nombre por botón, compartido por la raíz y las pantallas.
enum OrigenZoom {
    static let ajustes = "zoom-ajustes"
    static let reproductor = "zoom-reproductor"
    /// El + de Biblioteca: de él crecen «Importar música» y el Jam (como `ORIGEN_MAS` en Android).
    static let importar = "zoom-importar"
    static let jam = "zoom-jam"
    static let perfil = "zoom-perfil"
}

/// El espacio de nombres del zoom de toda la app (lo pone la raíz).
private struct EspacioZoomClave: EnvironmentKey { static let defaultValue: Namespace.ID? = nil }
extension EnvironmentValues {
    var espacioZoom: Namespace.ID? {
        get { self[EspacioZoomClave.self] }
        set { self[EspacioZoomClave.self] = newValue }
    }
}

private struct OrigenDeZoom: ViewModifier {
    let id: String
    @Environment(\.espacioZoom) private var ns
    func body(content: Content) -> some View {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *), let ns {
            content.matchedTransitionSource(id: id, in: ns)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

private struct CreceDesde: ViewModifier {
    let id: String?
    let ns: Namespace.ID?
    func body(content: Content) -> some View {
        #if compiler(>=6.0)
        if #available(iOS 18.0, *), let ns, let id {
            content.navigationTransition(.zoom(sourceID: id, in: ns))
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension View {
    /// El botón (o la portada) del que crece algo.
    func origenZoom(_ id: String) -> some View { modifier(OrigenDeZoom(id: id)) }
    /// Lo que se abre: crece desde `origenZoom(id)` y vuelve a él (iOS 18+). Sin origen (`nil`: un enlace, un QR), la
    /// animación de siempre de la hoja, nunca un zoom desde un botón que no se ve.
    func creceDesde(_ id: String?, _ ns: Namespace.ID?) -> some View { modifier(CreceDesde(id: id, ns: ns)) }
}

/// «‹» de todo lo que se abre (docs/NAVEGACION.md § 3): arriba a la izquierda, del color del texto, 44 pt.
struct BotonAtras: View {
    var accion: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Button { if let accion { accion() } else { dismiss() } } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 19, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .foregroundStyle(.primary)
        .accessibilityLabel(L("Atrás"))
        .accessibilityIdentifier("botonAtras")
    }
}

extension View {
    /// Pone «‹» arriba a la izquierda (en una hoja o una pantalla a pantalla completa que tiene su propia pila).
    func conAtras(_ accion: (() -> Void)? = nil) -> some View {
        toolbar {
            ToolbarItem(placement: .navigationBarLeading) { BotonAtras(accion: accion) }
        }
    }

    /// Ajustes ya no es una pestaña escondida ni una hoja a medias: a pantalla completa, con «‹» (bloque N, DECISIONS
    /// 127). Crece desde el ⋯ que lo abrió (iOS 18+).
    func ajustesAPantallaCompleta(_ abierto: Binding<Bool>) -> some View {
        modifier(AjustesCompletos(abierto: abierto))
    }
}

private struct AjustesCompletos: ViewModifier {
    @Binding var abierto: Bool
    @Environment(\.espacioZoom) private var ns
    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: $abierto) {
            // El tema y el modo se aplican dentro: en iOS 16 no se heredan.
            SettingsView(alCerrar: { abierto = false })
                .modifier(ThemeAppearance())
                .creceDesde(OrigenZoom.ajustes, ns)
        }
    }
}
