import SwiftUI

// «Ir a» (bloque N, docs/NAVEGACION.md § 4; como `irA` de Android): abrir una pantalla desde donde sea (un menú, el
// reproductor, el corro de artistas) en la pila de la pestaña que se está viendo. Si se ve una que no tiene pila de
// navegación (Descubrir), se va a Inicio. El reproductor se cierra antes.

enum DestinoIrA: Hashable {
    /// El perfil de un artista por su nombre (se busca; sin red, sus canciones guardadas).
    case artista(String)
    case coleccion(RemoteCollection)
    /// Una playlist o un álbum de la biblioteca.
    case playlist(UUID)
    /// Cuenta, Tu perfil y Avisos tienen un solo sitio: la pila de Inicio (docs/NAVEGACION.md § 4).
    case cuenta, perfil
}

@MainActor
final class IrA: ObservableObject {
    static let shared = IrA()
    /// Lo que hay que abrir y en qué pestaña (la clave de `TabOrder`).
    @Published private(set) var pedido: (pestaña: String, destino: DestinoIrA)?
    /// La pestaña que se ve (la pone la raíz).
    var pestaña = TabOrder.home
    /// Para los tests: lo último que se abrió.
    @Published private(set) var registro = ""

    /// Lo pide quien sea; la raíz (`RootView`) cierra el reproductor, cambia de pestaña si hace falta y lo `entrega`.
    @Published private(set) var solicitud: DestinoIrA?

    func abrir(_ d: DestinoIrA) {
        if Demo.current != nil { registro = "\(d)" } // i18n: no
        solicitud = d
    }

    /// La pestaña donde se abre: la que se ve si tiene pila; si no, Inicio.
    func pestañaDestino(_ d: DestinoIrA) -> String {
        if d == .cuenta || d == .perfil { return TabOrder.home }
        return [TabOrder.home, TabOrder.library, TabOrder.search].contains(pestaña) ? pestaña : TabOrder.home
    }

    func entregar(_ d: DestinoIrA) {
        solicitud = nil
        pedido = (pestañaDestino(d), d)
    }

    func recogido() { pedido = nil }

    /// «Ir al álbum»: el de tu biblioteca si lo tienes (vale sin red); si no, el de YouTube Music.
    func irAlAlbum(_ song: Song, library: Library) {
        if let a = library.albums.first(where: { $0.songs.contains { $0.id == song.id } }) {
            abrir(.playlist(a.id)); return
        }
        Task {
            do {
                if let album = try await YTClient.albumDe(song.id) { abrir(.coleccion(album)) }
                else { CuentaEnPantalla.shared.aviso = L("Esta canción no está en ningún álbum") }
            } catch {
                CuentaEnPantalla.shared.aviso = L("No se ha podido abrir el álbum. Comprueba tu conexión.")
            }
        }
    }
}

/// Lo pone cada pestaña con pila (Inicio, Biblioteca, Buscar) dentro de su `NavigationStack`.
private struct DestinosIrA: ViewModifier {
    let pestaña: String
    @ObservedObject private var ir = IrA.shared
    @EnvironmentObject var library: Library
    @State private var abierto: DestinoIrA?

    func body(content: Content) -> some View {
        content
            .navigationDestination(isPresented: Binding(get: { abierto != nil }, set: { if !$0 { abierto = nil } })) {
                if let d = abierto { vista(d) }
            }
            .onReceive(ir.$pedido.compactMap { $0 }.filter { [pestaña] in $0.pestaña == pestaña }) { p in
                ir.recogido()
                abierto = p.destino
            }
    }

    @ViewBuilder private func vista(_ d: DestinoIrA) -> some View {
        switch d {
        case .artista(let n):
            ArtistProfileLoader(name: n, songs: library.allSongs().filter { artistasDe($0.artist).contains(n) })
        case .coleccion(let c): CollectionView(collection: c)
        case .playlist(let id): PlaylistV11View(playlistID: id)
        case .cuenta: CuentaView()
        case .perfil: PerfilView()
        }
    }
}

extension View {
    func destinosIrA(_ pestaña: String) -> some View { modifier(DestinosIrA(pestaña: pestaña)) }
}

/// Sólo en el escenario de los tests: lo último que pidió `IrA` («artista(…)», «cuenta»…), invisible, para los tests
/// de interfaz (`ira-registro`). Fuera del escenario no se dibuja.
struct RegistroIrALabel: View {
    @ObservedObject private var ir = IrA.shared
    var body: some View {
        if Demo.isActive {
            Text(ir.registro).font(.system(size: 1)).opacity(0.01)
                .accessibilityIdentifier("ira-registro").accessibilityLabel(ir.registro.isEmpty ? "-" : ir.registro) // i18n: no
        }
    }
}
