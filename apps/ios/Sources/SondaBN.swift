import SwiftUI
import UIKit

/// SONDA 3 desechable del bloque N (no va a la app). Cómo conseguir en iOS el arrastre de Android: la fila se despega y
/// FLOTA bajo el dedo (libre, en x e y), en la lista queda su hueco vacío y las demás se apartan; al soltar cae en el
/// hueco con una animación. Mantener → menú → mover sin soltar → se cierra el menú → modo edición con temblor → «Hecho».
///   D · Nativo: `.contextMenu` del sistema + `.onDrag`; la fila original se oculta (hueco) y lo que flota es la vista
///       previa del sistema. Al soltar, la fila aparece en su hueco.
///   E · Propio: menú propio en una capa por encima; al mover el dedo sin soltar el menú se cierra y una copia de la fila
///       flota en la capa (como `ReorderGrid` / Android); al soltar vuela a su hueco.
struct SondaBN: View {
    @State private var d = ["D1", "D2", "D3", "D4"]
    @State private var e = ["E1", "E2", "E3", "E4"]
    @State private var registro: [String] = []
    @State private var marcos: [String: CGRect] = [:]

    // D · nativo
    @State private var cogidaD: String?
    @State private var editandoD = false

    // E · propio
    @State private var editandoE = false
    @State private var menuDe: String?
    @State private var levantada: String?
    @State private var centroInicial: CGPoint = .zero
    @State private var flota: CGPoint = .zero
    @State private var cayendo = false
    /// En edición, se coge con 0,2 s y sin menú. Cambia al soltar, nunca con el dedo puesto (no cortar el gesto).
    @State private var rapidoE = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 8) {
                Text("Mantén pulsada una fila; cuando salga el menú, mueve el dedo sin soltar. La fila tiene que flotar bajo el dedo, dejar su hueco y caer en él al soltar.")
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
                titulo("D · Menú del sistema + arrastre nativo")
                ForEach(d, id: \.self) { f in filaD(f) }
                titulo("E · Menú propio + fila en una capa")
                ForEach(e, id: \.self) { f in filaE(f) }
                Spacer(minLength: 4)
                HStack(alignment: .top) {
                    Text(registro.suffix(8).joined(separator: " · ")).font(.caption2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("registro")
                    Button("Borrar") { registro.removeAll() }.font(.caption)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
            // Soltar fuera de una fila (sigue dentro de la pantalla): la fila de D vuelve a su sitio.
            .onDrop(of: [.text], delegate: FueraD(cogida: $cogidaD, editando: $editandoD, apunta: apunta))
            .navigationTitle("Sonda 3")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if editandoD || editandoE {
                    Button("Hecho") {
                        editandoD = false; editandoE = false; rapidoE = false; apunta("hecho")
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("hecho")
                }
            }
        }
        .themed()
        .onPreferenceChange(MarcosSonda.self) { marcos = $0 }
        .overlay { capa }
    }

    // MARK: - Piezas comunes

    private func titulo(_ t: String) -> some View {
        Text(t).font(.subheadline.weight(.semibold)).padding(.top, 8)
    }

    private func contenido(_ f: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.12)).frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("Canción \(f)").font(.body)
                Text("Artista").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if editandoD && f.hasPrefix("D") || editandoE && f.hasPrefix("E") {
                Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(ThemeSurface(radius: 14))
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func hueco() -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.primary.opacity(0.05))
            .frame(maxWidth: .infinity, minHeight: 56)
    }

    private func mide(_ f: String) -> some View {
        GeometryReader { g in Color.clear.preference(key: MarcosSonda.self, value: [f: g.frame(in: .global)]) }
    }

    private func apunta(_ t: String) { registro.append(t) }

    private func vibra() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }

    private func tiembla(_ on: Bool, _ f: String) -> Bool { on && !OrderWiggle.reduced(reduceMotion) }

    // MARK: - D · nativo

    private func filaD(_ f: String) -> some View {
        let oculta = cogidaD == f
        return ZStack {
            if oculta { hueco() }
            contenido(f)
                .orderWiggle(tiembla(editandoD && !oculta, f), seed: f.hashValue)
                .opacity(oculta ? 0 : 1)
        }
        .background(mide(f))
        .contextMenu(editandoD ? nil : ContextMenu {
            Button("Ver más") { apunta("menú D: ver más \(f)") }
            Button("Compartir") { apunta("menú D: compartir \(f)") }
        })
        .onDrag {
            cogidaD = f
            apunta("coge \(f)")
            return NSItemProvider(object: f as NSString)
        } preview: {
            contenido(f).frame(width: (marcos[f]?.width ?? 340))
        }
        .onDrop(of: [.text], delegate: SueltaD(fila: f, filas: $d, cogida: $cogidaD, editando: $editandoD, apunta: apunta))
        .accessibilityIdentifier("fila-\(f)")
    }

    // MARK: - E · propio

    private func filaE(_ f: String) -> some View {
        let oculta = levantada == f
        return ZStack {
            if oculta { hueco() }
            contenido(f)
                .orderWiggle(tiembla(editandoE && !oculta, f), seed: f.hashValue)
                .opacity(oculta ? 0 : 1)
                .scaleEffect(menuDe == f ? 1.02 : 1)
        }
        .background(mide(f))
        .gesture(gestoE(f))
        .accessibilityIdentifier("fila-\(f)")
    }

    /// Mantener (0,45 s; en edición, 0,2 s como `OrderGesture`) y, con el mismo dedo, arrastrar.
    private func gestoE(_ f: String) -> some Gesture {
        LongPressGesture(minimumDuration: rapidoE ? OrderGesture.holdSeconds : 0.45, maximumDistance: OrderGesture.slop)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .onChanged { v in
                guard case .second(true, let drag) = v, !cayendo else { return }
                guard let drag else {
                    // El dedo lleva quieto lo bastante: fuera de edición, el menú; en edición, se levanta ya.
                    if rapidoE { if levantada == nil { levanta(f) } }
                    else if menuDe == nil && levantada == nil { menuDe = f; vibra(); apunta("menú E \(f)") }
                    return
                }
                if levantada == nil {
                    let t = drag.translation
                    guard rapidoE || (t.width * t.width + t.height * t.height) > 100 else { return }
                    if menuDe != nil { menuDe = nil; apunta("menú E se cierra") }
                    levanta(f)
                    if !editandoE { withAnimation(.uiEaseOut(0.25)) { editandoE = true }; apunta("edición E") }
                }
                guard levantada == f else { return }
                flota = CGPoint(x: centroInicial.x + drag.translation.width, y: centroInicial.y + drag.translation.height)
                reordena(f, y: flota.y)
            }
            .onEnded { _ in if levantada == f { suelta(f) } }
    }

    private func levanta(_ f: String) {
        guard let m = marcos[f] else { apunta("sin marco \(f)"); return }
        centroInicial = CGPoint(x: m.midX, y: m.midY)
        flota = centroInicial
        levantada = f
        vibra()
        apunta("flota \(f)")
    }

    /// La fila cuyo centro está más cerca del dedo se queda con el hueco; las demás se apartan con animación.
    private func reordena(_ f: String, y: CGFloat) {
        guard let de = e.firstIndex(of: f) else { return }
        let cerca = e.enumerated().min { a, b in
            abs((marcos[a.element]?.midY ?? .infinity) - y) < abs((marcos[b.element]?.midY ?? .infinity) - y)
        }
        guard let a = cerca?.offset, a != de else { return }
        withAnimation(.uiEaseOut(0.25)) { e.move(fromOffsets: IndexSet(integer: de), toOffset: a > de ? a + 1 : a) }
        apunta("hueco \(a + 1)")
    }

    /// Al soltar, la copia vuela hasta el hueco y entonces vuelve la fila.
    private func suelta(_ f: String) {
        let destino = marcos[f].map { CGPoint(x: $0.midX, y: $0.midY) } ?? centroInicial
        cayendo = true
        let dura = reduceMotion ? 0.15 : 0.32
        withAnimation(.uiEaseOut(dura)) { flota = destino }
        DispatchQueue.main.asyncAfter(deadline: .now() + dura) {
            levantada = nil; cayendo = false; rapidoE = editandoE
            apunta("cae \(f) en \((e.firstIndex(of: f) ?? 0) + 1)")
        }
    }

    // MARK: - La capa de arriba (menú propio y fila flotante)

    @ViewBuilder private var capa: some View {
        GeometryReader { g in
            let origen = g.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                if let f = menuDe, let m = marcos[f] {
                    // Fuera del menú: tocar lo cierra.
                    Color.black.opacity(0.08).contentShape(Rectangle())
                        .onTapGesture { menuDe = nil; apunta("menú E cerrado") }
                    menuPropio(f)
                        .frame(width: 220)
                        .position(x: m.maxX - 110 - origen.x,
                                  y: (m.maxY + 110 < g.size.height + origen.y ? m.maxY + 54 : m.minY - 54) - origen.y)
                        .transition(.scale(scale: 0.9, anchor: .top).combined(with: .opacity))
                }
                if let f = levantada, let m = marcos[f] {
                    contenido(f)
                        .frame(width: m.width, height: m.height)
                        .orderLifted(reduceMotion: OrderWiggle.reduced(reduceMotion) || cayendo)
                        .position(x: flota.x - origen.x, y: flota.y - origen.y)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .allowsHitTesting(menuDe != nil)
        .animation(.uiEaseOut(0.2), value: menuDe)
    }

    private func menuPropio(_ f: String) -> some View {
        VStack(spacing: 0) {
            Button { apunta("menú E: ver más \(f)"); menuDe = nil } label: {
                Label("Ver más", systemImage: "ellipsis").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            Divider().opacity(0.3)
            Button { apunta("menú E: compartir \(f)"); menuDe = nil } label: {
                Label("Compartir", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
        .accessibilityIdentifier("menu-propio")
    }
}

private struct MarcosSonda: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, n in n }
    }
}

private struct SueltaD: DropDelegate {
    let fila: String
    @Binding var filas: [String]
    @Binding var cogida: String?
    @Binding var editando: Bool
    let apunta: (String) -> Void
    func dropEntered(info: DropInfo) {
        guard let c = cogida, c != fila, let de = filas.firstIndex(of: c), let a = filas.firstIndex(of: fila) else { return }
        apunta("hueco \(a + 1)")
        withAnimation(.uiEaseOut(0.25)) { filas.move(fromOffsets: IndexSet(integer: de), toOffset: a > de ? a + 1 : a) }
    }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool {
        let c = cogida
        withAnimation(.uiEaseOut(0.32)) { cogida = nil; editando = true }
        apunta("cae \(c ?? "?") en \((c.flatMap { filas.firstIndex(of: $0) } ?? 0) + 1)")
        return true
    }
}

private struct FueraD: DropDelegate {
    @Binding var cogida: String?
    @Binding var editando: Bool
    let apunta: (String) -> Void
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool {
        guard cogida != nil else { return false }
        withAnimation(.uiEaseOut(0.32)) { cogida = nil; editando = true }
        apunta("suelta fuera")
        return true
    }
}
