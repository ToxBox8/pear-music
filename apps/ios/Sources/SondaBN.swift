import SwiftUI

/// SONDA desechable del bloque N: (1) ¿`.contextMenu` deja arrastrar sin soltar? (2) zoom de iOS 18 en una hoja con `themed()`.
struct SondaBN: View {
    @State private var filas = ["Uno", "Dos", "Tres", "Cuatro", "Cinco", "Seis"]
    @State private var cogida: String?
    @State private var registro: [String] = []
    @State private var hoja = false
    @Namespace private var espacio

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                ForEach(filas, id: \.self) { f in
                    Button { registro.append("toca \(f)") } label: {
                        Text(f).frame(maxWidth: .infinity, minHeight: 56).background(ThemeSurface(radius: 14))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Ver más") {}
                        Button("Compartir") {}
                    }
                    .onDrag {
                        cogida = f
                        registro.append("coge \(f)")
                        return NSItemProvider(object: f as NSString)
                    }
                    .onDrop(of: [.text], delegate: Suelta(fila: f, filas: $filas, cogida: $cogida, registro: $registro))
                    .accessibilityIdentifier("fila-\(f)")
                }
                Spacer()
                Text(registro.suffix(12).joined(separator: ", ")).font(.caption).accessibilityIdentifier("registro")
                boton
            }
            .padding()
        }
        .themed()
        .sheet(isPresented: $hoja) { contenido }
    }

    @ViewBuilder private var boton: some View {
        let b = Button("Abrir hoja") { hoja = true }.buttonStyle(.borderedProminent).accessibilityIdentifier("abrir")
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
