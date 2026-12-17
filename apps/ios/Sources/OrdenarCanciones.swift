import SwiftUI
import UIKit

// Ordenar las canciones de una playlist en la misma lista (bloque N, DECISIONS 131 y 132; como `ui/OrdenarCanciones.kt`
// de Android). Se entra sólo moviendo el dedo con el menú abierto, sin soltar (`AvisoOrdenar` lo cuenta una vez); con
// VoiceOver, «Subir» y «Bajar» en cada canción. Se sale con «Hecho» o atrás, y cada vez que se suelta se guarda. La
// cogida sigue al dedo encima de la lista (una copia, como las portadas), deja su hueco y las demás se apartan; cerca del
// borde la lista avanza sola (`EdgeScroller`, lo mismo que las portadas).

@MainActor
final class OrdenCanciones: ObservableObject {
    /// La de una lista que no se ordena (Favoritos, un álbum…): nunca se usa.
    static let ninguna = OrdenCanciones()
    @Published private(set) var items: [String] = []
    @Published private(set) var editando = false
    @Published private(set) var cogida: String?
    /// El dedo y por dónde tiene cogida la fila (desde su esquina de arriba a la izquierda), en la ventana.
    @Published private(set) var dedo: CGPoint = .zero
    private(set) var agarre: CGSize = .zero
    /// Dónde está cada fila, en la ventana (las mide la lista).
    var marcos: [String: CGRect] = [:] { didSet { if cogida != nil { seguir() } } }
    let ancla = OrderAnchor()
    private let borde = EdgeScroller()
    var ids: [String] = []
    var guardar: ([String]) -> Void = { _ in }
    /// Para los tests de interfaz (`orden-canciones`): lo que ha pasado.
    @Published private(set) var registro = ""
    private var fotoHecha = false
    private var inicioY: CGFloat = 0

    func poner(_ nuevo: [String]) {
        ids = nuevo
        if cogida == nil && items != nuevo { items = nuevo }
    }

    func editar() {
        items = ids
        withAnimation(.mover(Tokens.Motion.normal)) { editando = true }
        apunta("edicion")
    }

    func salir() {
        soltar()
        withAnimation(.mover(Tokens.Motion.normal)) { editando = false }
    }

    /// Coge la canción `id` con el dedo en `p` (ventana) y la sigue con `FingerTracker` hasta que se levanta.
    func coger(_ id: String, en p: CGPoint) {
        guard cogida == nil, items.contains(id) else { return }
        if !editando { editar() }
        let marco = marcos[id] ?? CGRect(x: 0, y: p.y - 32, width: UIScreen.main.bounds.width, height: 64)
        agarre = CGSize(width: p.x - marco.minX, height: p.y - marco.minY)
        dedo = p
        inicioY = p.y
        cogida = id
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        apunta("coge")
        // Sólo los tests: si no llega ningún movimiento a tiempo, la foto a mitad se hace igual con la fila ya cogida.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard let self, self.cogida != nil, !self.fotoHecha else { return }
            self.fotoHecha = true
            self.apunta(Demo.fotoMitad("bn-arrastre-mitad"))
        }
        // La lista no se desplaza con el mismo dedo; cerca del borde avanza sola.
        let lista = ancla.scrollViews.first
        lista?.isScrollEnabled = false
        borde.onTick = { [weak self] in self?.seguir() }
        borde.start(lista, axis: .vertical)
        borde.from = p
        borde.finger = p
        TabSwipe.blockedUntil = .distantFuture
        if !FingerTracker.shared.follow(near: p, onMove: { [weak self] q in self?.mover(q) }, onEnd: { [weak self] _ in self?.soltar() }) {
            soltar()
        }
    }

    func mover(_ p: CGPoint) {
        guard cogida != nil else { return }
        // Sólo los tests: la foto del arrastre a mitad, una vez, cuando la fila ya ha bajado 60 pt.
        if !fotoHecha && abs(p.y - inicioY) > 20 { fotoHecha = true; apunta(Demo.fotoMitad("bn-arrastre-mitad")) }
        dedo = p
        borde.finger = p
        seguir()
    }

    func soltar() {
        guard let id = cogida else { return }
        borde.stop()
        ancla.scrollViews.first?.isScrollEnabled = true
        TabSwipe.blockedUntil = Date().addingTimeInterval(0.3)
        withAnimation(.mover(Tokens.Motion.fast)) { cogida = nil }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        apunta("suelta \(items.firstIndex(of: id).map { $0 + 1 } ?? 0)") // i18n: no
        if items != ids { guardar(items) }
    }

    /// Un puesto arriba (-1) o abajo (+1), con VoiceOver.
    func paso(_ id: String, _ d: Int) {
        var lista = ids
        guard let i = lista.firstIndex(of: id), lista.indices.contains(i + d) else { return }
        lista.swapAt(i, i + d)
        items = lista
        guardar(lista)
        UIAccessibility.post(notification: .announcement, argument: L("Puesto {0} de {1}", i + d + 1, lista.count))
    }

    /// La cogida se cambia con la que tiene debajo en cuanto su centro entra en ella.
    private func seguir() {
        guard let id = cogida, let yo = marcos[id] else { return }
        let centro = dedo.y - agarre.height + yo.height / 2
        guard let otra = items.first(where: { $0 != id && (marcos[$0].map { centro >= $0.minY && centro < $0.maxY } ?? false) }),
              let de = items.firstIndex(of: id), let a = items.firstIndex(of: otra) else { return }
        // La lista aún no ha medido el cambio de antes: si no, volvería atrás.
        if let mio = marcos[id], let suyo = marcos[otra], (a > de) != (suyo.minY > mio.minY) { return }
        var nuevo = items
        nuevo.remove(at: de)
        nuevo.insert(id, at: a)
        withAnimation(.mover(0.22)) { items = nuevo }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func apunta(_ t: String) {
        guard Demo.current != nil else { return }
        registro = (registro.split(separator: " ").suffix(9) + [Substring(t.replacingOccurrences(of: " ", with: "_"))]).joined(separator: " ")
    }
}

/// Mide cada fila en la ventana para `OrdenCanciones`.
struct MarcoFilaClave: PreferenceKey {
    static var defaultValue: [String: CGRect] { [:] }
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// Una fila de canción mientras se puede ordenar: tiembla en la edición (o lleva borde con «Reducir movimiento»), deja
    /// su hueco cuando está cogida y lleva «Subir» y «Bajar» para VoiceOver.
    func filaOrdenable(_ id: String, orden: OrdenCanciones?, primera: Bool, ultima: Bool, reducir: Bool) -> some View {
        modifier(FilaOrdenable(id: id, orden: orden, edita: orden?.editando == true, mia: orden?.cogida == id,
                               primera: primera, ultima: ultima, reducir: reducir))
    }
}

private struct FilaOrdenable: ViewModifier {
    let id: String
    let orden: OrdenCanciones?
    let edita: Bool
    let mia: Bool
    let primera: Bool
    let ultima: Bool
    let reducir: Bool

    func body(content: Content) -> some View {
        if let orden {
            content
                .orderWiggle(edita && !mia && !reducir, seed: id.hashValue, escala: 0.45 / OrderWiggle.degrees)
                .opacity(mia ? 0 : 1)
                .overlay {
                    if mia {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [5, 6]))
                    }
                    else if edita && reducir {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.primary, lineWidth: OrderWiggle.border)
                    }
                }
                .background(GeometryReader { g in
                    Color.clear.preference(key: MarcoFilaClave.self, value: [id: g.frame(in: .global)])
                })
                .accessibilityActions {
                    if !primera { Button(L("Subir")) { orden.paso(id, -1) } }
                    if !ultima { Button(L("Bajar")) { orden.paso(id, 1) } }
                }
        } else {
            content
        }
    }
}

/// «Mantén pulsada una canción y arrástrala…»: sale una sola vez, encima del mini reproductor, y se queda hasta que se
/// cierra o se empieza a ordenar (DECISIONS 132). Opaco: debajo pasan las canciones.
struct AvisoOrdenar: View {
    let cerrar: () -> Void
    var body: some View {
        HStack(spacing: 4) {
            Text(L("Mantén pulsada una canción y arrástrala para cambiar el orden"))
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
            Button(action: cerrar) {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(L("Cerrar"))
            .accessibilityIdentifier("cerrarAvisoOrdenar")
        }
        .padding(.leading, 16)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.row, style: .continuous).fill(Color(.systemBackground)))
        .background(ThemeSurface(radius: Tokens.Radius.row))
        .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("avisoOrdenar")
    }
}

/// La fila cogida va en una ventana propia por encima de todo (barra de pestañas y mini reproductor incluidos), como en
/// Android: dentro de la pestaña, la barra del sistema la tapaba. No recibe toques (el dedo sigue en la ventana de la app,
/// `FingerTracker`) y lo que pinta va en coordenadas de la ventana.
@MainActor
final class CapaArrastre {
    static let shared = CapaArrastre()
    private var ventana: UIWindow?
    private var host: UIHostingController<AnyView>?

    func mostrar(_ vista: AnyView, sobre app: UIWindow?) {
        guard let escena = app?.windowScene else { return }
        if ventana?.windowScene !== escena {
            let w = UIWindow(windowScene: escena)
            w.windowLevel = .normal + 50
            w.backgroundColor = .clear
            w.isUserInteractionEnabled = false
            let h = UIHostingController(rootView: vista)
            h.view.backgroundColor = .clear
            h.view.isUserInteractionEnabled = false
            w.rootViewController = h
            ventana = w
            host = h
        } else {
            host?.rootView = vista
        }
        ventana?.overrideUserInterfaceStyle = app?.traitCollection.userInterfaceStyle ?? .unspecified
        ventana?.isHidden = false
    }

    func ocultar() {
        ventana?.isHidden = true
        host?.rootView = AnyView(EmptyView())
    }
}

/// Pasa a `CapaArrastre` lo que hay que pintar encima de todo (nil: nada).
struct EnCapaArrastre: UIViewRepresentable {
    let vista: AnyView?

    func makeUIView(context: Context) -> UIView { let v = UIView(); v.isUserInteractionEnabled = false; return v }

    func updateUIView(_ v: UIView, context: Context) {
        let vista = vista
        DispatchQueue.main.async {
            if let vista { CapaArrastre.shared.mostrar(vista, sobre: v.window) } else { CapaArrastre.shared.ocultar() }
        }
    }

    static func dismantleUIView(_ v: UIView, coordinator: ()) {
        DispatchQueue.main.async { CapaArrastre.shared.ocultar() }
    }
}
