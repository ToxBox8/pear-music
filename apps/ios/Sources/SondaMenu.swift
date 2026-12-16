import SwiftUI

/// SONDA (sólo ios-compila): capturas del menú propio de iOS (opción E) antes de programarlo en la app (decisión 1).
/// Argumentos: -sondaMenu YES · -theme glass|neon · -appearance light|dark · -menuMaterial YES (fuerza el de iOS 16–25)
/// · -menuMas YES («Ver más» abierto) · -menuProgreso 0.5 (congelado a mitad de crecer).
struct SondaMenu: View {
    private let canciones: [(String, String, Bool)] = [
        ("Levitating", "Dua Lipa", true), ("Quevedo: Bzrp Music Sessions", "Bizarrap y Quevedo", true),
        ("Flowers", "Miley Cyrus", true), ("As It Was", "Harry Styles", false), ("Tití Me Preguntó", "Bad Bunny", false),
        ("DESPECHÁ", "ROSALÍA", false), ("Houdini", "Dua Lipa", false), ("Con Altura", "ROSALÍA y J Balvin", false),
        ("Save Your Tears", "The Weeknd", false),
    ]
    @State private var marcos: [Int: CGRect] = [:]
    @State private var mas = UserDefaults.standard.bool(forKey: "menuMas")
    private let progreso = UserDefaults.standard.object(forKey: "menuProgreso") as? Double
        ?? Double(UserDefaults.standard.string(forKey: "menuProgreso") ?? "")
    private let abierta = 2

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(canciones.indices, id: \.self) { i in
                        FilaCancionSonda(titulo: canciones[i].0, artista: canciones[i].1, fav: canciones[i].2)
                            .background(GeometryReader { g in
                                Color.clear.preference(key: MarcosMenu.self, value: [i: g.frame(in: .global)])
                            })
                    }
                }
                .padding(.horizontal, 16)
            }
            .navigationTitle("Favoritos")
        }
        .themed()
        .onPreferenceChange(MarcosMenu.self) { marcos = $0 }
        .modifier(ThemeAppearance())
        .overlay {
            if let m = marcos[abierta] {
                MenuJiyu(fila: m, progreso: progreso, mas: $mas, grupos: grupos) {
                    FilaCancionSonda(titulo: canciones[abierta].0, artista: canciones[abierta].1, fav: true, elevada: true)
                }
                .modifier(ThemeAppearance())
            }
        }
    }

    private var grupos: [[OpcionMenu]] {
        [[.init("Reproducir a continuación", "text.line.first.and.arrowtriangle.forward"),
          .init("Añadir a la cola", "text.line.last.and.arrowtriangle.forward"),
          .init("Quitar de favoritos", "heart.slash"),
          .init("Añadir a playlist", "text.badge.plus", sub: true)],
         [.init("Ir al artista", "person"), .init("Ir al álbum", "square.stack"), .init("Compartir", "square.and.arrow.up")],
         [.init("Cambiar portada", "photo"), .init("Descargar", "arrow.down.circle")]]
    }
}

private struct MarcosMenu: PreferenceKey {
    static let defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) { value.merge(nextValue()) { _, n in n } }
}

/// Una fila de canción como la de la app (carátula, título, artista, ♥ y descarga). `elevada`: la que sale nítida
/// encima del fondo con el menú abierto (como `SongPreview` de Android y la vista previa del menú del sistema).
struct FilaCancionSonda: View {
    let titulo: String
    let artista: String
    let fav: Bool
    var elevada = false
    @Environment(\.colorScheme) private var scheme
    @AppStorage("theme") private var themeID = AppTheme.glass.rawValue

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: Tokens.Radius.artworkSmall - 4, style: .continuous)
                .fill(Color.primary.opacity(0.12))
                .overlay(Image(systemName: "music.note").font(.footnote).foregroundStyle(.secondary))
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo).font(.body).lineLimit(1)
                Text(artista).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Image(systemName: fav ? "heart.fill" : "heart").foregroundStyle(fav ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            Image(systemName: "arrow.down.circle").foregroundStyle(.secondary)
        }
        .padding(.horizontal, elevada ? 10 : 0)
        .frame(minHeight: 60)
        .background {
            if elevada {
                let forma = RoundedRectangle(cornerRadius: Tokens.Radius.row, style: .continuous)
                if themeID == AppTheme.neon.rawValue { ThemeSurface(radius: Tokens.Radius.row) }
                else { forma.fill(scheme == .dark ? Color(hex: 0x1C1C1E) : .white).shadow(color: .black.opacity(0.16), radius: 14, y: 6) }
            }
        }
    }
}

/// Una opción del menú propio.
struct OpcionMenu: Identifiable {
    let id = UUID()
    let texto: String
    let icono: String
    var sub = false
    var destructiva = false
    init(_ texto: String, _ icono: String, sub: Bool = false, destructiva: Bool = false) {
        self.texto = texto; self.icono = icono; self.sub = sub; self.destructiva = destructiva
    }
}

/// El menú propio (opción E). Sale de la fila: el fondo se desenfoca y oscurece, la fila sube nítida y el menú crece
/// desde su borde (debajo si cabe; si no, encima). Sin rayas entre opciones, sólo una suave entre grupos; «Ver más»
/// despliega el resto en el sitio. Esquinas concéntricas: el resalte de una opción = radio del menú − su margen.
struct MenuJiyu<Vista: View>: View {
    typealias Opcion = OpcionMenu
    static var radio: CGFloat { 22 }
    static var margen: CGFloat { 6 }

    let fila: CGRect
    /// nil = animación normal al aparecer; un número = congelado en ese punto (capturas).
    let progreso: Double?
    @Binding var mas: Bool
    let grupos: [[Opcion]]
    @ViewBuilder let vista: () -> Vista

    @State private var p: Double = 0
    @State private var pulsada: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("theme") private var themeID = AppTheme.glass.rawValue
    private var forzarMaterial: Bool { UserDefaults.standard.bool(forKey: "menuMaterial") }

    var body: some View {
        GeometryReader { g in
            let o = g.frame(in: .global).origin
            let ancho: CGFloat = min(300, g.size.width - 32)
            let alto = altoMenu
            let debajo = fila.maxY + 8 + alto < o.y + g.size.height - g.safeAreaInsets.bottom - 8
            let y = debajo ? fila.maxY + 8 : fila.minY - 8 - alto
            ZStack(alignment: .topLeading) {
                // Fondo desenfocado y algo oscurecido, como el menú del sistema.
                Rectangle().fill(.ultraThinMaterial).opacity(0.9 * p)
                    .overlay(Color.black.opacity(0.10 * p))
                    .ignoresSafeArea()
                vista()
                    .frame(width: fila.width, height: fila.height)
                    .scaleEffect(reduceMotion ? 1 : 1 + 0.02 * p)
                    .position(x: fila.midX - o.x, y: fila.midY - o.y)
                menu
                    .frame(width: ancho, alignment: .leading)
                    .scaleEffect(reduceMotion ? 1 : 0.62 + 0.38 * p, anchor: debajo ? .topLeading : .bottomLeading)
                    .opacity(p)
                    .offset(x: fila.minX - o.x, y: y - o.y)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            if let progreso { p = progreso } else {
                withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .uiEaseOut(0.25)) { p = 1 }
            }
        }
    }

    private var visibles: [[Opcion]] { mas ? grupos : [grupos.first ?? []] }
    private var altoMenu: CGFloat {
        let filas = visibles.reduce(0) { $0 + $1.count } + (mas ? 0 : 1)
        return CGFloat(filas) * 44 + CGFloat(max(visibles.count - 1, 0) + (mas ? 0 : 1)) * 13 + 2 * Self.margen
    }

    private var menu: some View {
        VStack(spacing: 0) {
            ForEach(Array(visibles.enumerated()), id: \.offset) { i, grupo in
                if i > 0 { raya }
                ForEach(grupo) { opcion($0) }
            }
            if !mas {
                raya
                filaVerMas
            }
        }
        .padding(Self.margen)
        .background { superficie }
        .accessibilityElement(children: .contain)
    }

    private var raya: some View {
        Rectangle().fill(Color.primary.opacity(0.14)).frame(height: 1)
            .padding(.horizontal, 16 - Self.margen)
            .frame(height: 13)
            .accessibilityHidden(true)
    }

    private func opcion(_ op: Opcion) -> some View {
        HStack(spacing: 10) {
            Text(op.texto).font(.body).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Image(systemName: op.icono).font(.body).frame(width: 22)
            if op.sub { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }
        }
        .foregroundStyle(op.destructiva ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
        .padding(.horizontal, 16 - Self.margen)
        .frame(minHeight: 44)
        .background(resalte(op.id))
        .contentShape(Rectangle())
    }

    private var filaVerMas: some View {
        Button { withAnimation(.uiEaseOut(0.25)) { mas = true } } label: {
            HStack {
                Text("Ver más").font(.body)
                Spacer()
                Image(systemName: "chevron.down").font(.body).frame(width: 22)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 16 - Self.margen)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Resalte al pulsar: concéntrico con el menú (radio − margen).
    private func resalte(_ id: UUID) -> some View {
        RoundedRectangle(cornerRadius: Self.radio - Self.margen, style: .continuous)
            .fill(Color.primary.opacity(pulsada == id ? 0.10 : 0))
    }

    /// iOS 26: el cristal del sistema (como sus menús). iOS 16–25: el material grueso con borde fino y sombra, lo más
    /// parecido a los menús de esas versiones. Neón: su superficie (fondo casi negro, borde y brillo del acento).
    @ViewBuilder private var superficie: some View {
        let forma = RoundedRectangle(cornerRadius: Self.radio, style: .continuous)
        if themeID == AppTheme.neon.rawValue {
            ThemeSurface(radius: Self.radio)
        } else if forzarMaterial {
            materialAntiguo(forma)
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                Color.clear.glassEffect(.regular, in: forma)
            } else {
                materialAntiguo(forma)
            }
            #else
            materialAntiguo(forma)
            #endif
        }
    }

    private func materialAntiguo(_ forma: RoundedRectangle) -> some View {
        forma.fill(.regularMaterial)
            .overlay(forma.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.18), radius: 24, y: 10)
    }
}
