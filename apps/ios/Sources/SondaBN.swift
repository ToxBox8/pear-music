import SwiftUI
import UniformTypeIdentifiers

/// SONDA desechable del bloque N (no va a la app): ¿el menú del sistema deja pasar el dedo al arrastre, como en la
/// pantalla de inicio, Fotos o Archivos? Tres grupos para comparar en un iPhone de verdad:
///   A · `.contextMenu` + `.onDrag`        B · `.contextMenu` + `.draggable` (iOS 16+)        C · sólo `.onDrag` (control)
/// Cada grupo se ordena dentro de sí mismo. El registro de abajo dice lo que ha pasado.
/// También deja el botón del zoom de iOS 18 en una hoja con `themed()` (punto 2).
struct SondaBN: View {
    @State private var a = ["A1", "A2", "A3", "A4"]
    @State private var b = ["B1", "B2", "B3", "B4"]
    @State private var c = ["C1", "C2", "C3", "C4"]
    @State private var cogida: String?
    @State private var registro: [String] = []
    @State private var hoja = false
    @Namespace private var espacio

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Mantén pulsada una fila. Con menú: cuando salga el menú, mueve el dedo SIN soltar. ¿Se cierra el menú y la fila te sigue? Suéltala sobre otra del mismo grupo.")
                        .font(.footnote)
                        .accessibilityIdentifier("ayuda")
                    titulo("A · Con menú + onDrag")
                    ForEach(a, id: \.self) { f in
                        fila(f).contextMenu { menu(f) }
                            .onDrag { coge(f) }
                            .onDrop(of: [.text], delegate: Suelta(fila: f, filas: $a, cogida: $cogida, registro: $registro))
                    }
                    titulo("B · Con menú + draggable")
                    ForEach(b, id: \.self) { f in
                        fila(f).contextMenu { menu(f) }
                            .draggable(f) { Text(f).padding().background(ThemeSurface(radius: 14)).onAppear { apunta("coge \(f)"); cogida = f } }
                            .dropDestination(for: String.self) { _, _ in
                                apunta("suelta \(f)"); cogida = nil; return true
                            } isTargeted: { dentro in
                                if dentro { mueve(a: f, en: $b) }
                            }
                    }
                    titulo("C · Sin menú, sólo onDrag (control)")
                    ForEach(c, id: \.self) { f in
                        fila(f)
                            .onDrag { coge(f) }
                            .onDrop(of: [.text], delegate: Suelta(fila: f, filas: $c, cogida: $cogida, registro: $registro))
                    }
                    HStack {
                        Text(registro.suffix(10).joined(separator: " · ")).font(.caption)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("registro")
                        Button("Borrar") { registro.removeAll() }.font(.caption)
                    }
                    .padding(.top, 8)
                    boton.padding(.top, 8)
                }
                .padding()
            }
            .navigationTitle("Sonda bloque N")
        }
        .themed()
        .sheet(isPresented: $hoja) { contenido }
    }

    private func titulo(_ t: String) -> some View {
        Text(t).font(.headline).padding(.top, 10)
    }

    private func fila(_ f: String) -> some View {
        Button { apunta("toca \(f)") } label: {
            Text(f).frame(maxWidth: .infinity, minHeight: 52).background(ThemeSurface(radius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("fila-\(f)")
    }

    @ViewBuilder private func menu(_ f: String) -> some View {
        Button("Ver más") { apunta("menú: ver más \(f)") }
        Button("Compartir") { apunta("menú: compartir \(f)") }
    }

    private func coge(_ f: String) -> NSItemProvider {
        cogida = f
        apunta("coge \(f)")
        return NSItemProvider(object: f as NSString)
    }

    private func mueve(a fila: String, en filas: Binding<[String]>) {
        guard let c = cogida, c != fila, let de = filas.wrappedValue.firstIndex(of: c),
              let hasta = filas.wrappedValue.firstIndex(of: fila) else { return }
        apunta("entra \(fila)")
        withAnimation { filas.wrappedValue.move(fromOffsets: IndexSet(integer: de), toOffset: hasta > de ? hasta + 1 : hasta) }
    }

    private func apunta(_ t: String) { registro.append(t) }

    @ViewBuilder private var boton: some View {
        let b = Button("Abrir hoja (zoom)") { hoja = true }.buttonStyle(.borderedProminent).accessibilityIdentifier("abrir")
        if #available(iOS 18.0, *) { b.matchedTransitionSource(id: "hoja", in: espacio) } else { b }
    }

    @ViewBuilder private var contenido: some View {
        let h = NavigationStack {
            List { ForEach(0..<8) { Text("Opción \($0)").filaDeHoja() } }
                .navigationTitle("Hoja")
                .toolbar { Button("Cerrar") { hoja = false } }
                .hojaConTema()
        }
        if #available(iOS 18.0, *) { h.navigationTransition(.zoom(sourceID: "hoja", in: espacio)) } else { h }
    }
}

private struct Suelta: DropDelegate {
    let fila: String
    @Binding var filas: [String]
    @Binding var cogida: String?
    @Binding var registro: [String]
    func dropEntered(info: DropInfo) {
        guard let c = cogida, c != fila, let de = filas.firstIndex(of: c), let a = filas.firstIndex(of: fila) else { return }
        registro.append("entra \(fila)")
        withAnimation { filas.move(fromOffsets: IndexSet(integer: de), toOffset: a > de ? a + 1 : a) }
    }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool { registro.append("suelta \(fila)"); cogida = nil; return true }
}
