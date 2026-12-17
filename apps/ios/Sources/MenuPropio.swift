import SwiftUI
import UIKit

// MARK: - El menú propio (bloque N, opción E; lo decidió Toxbox el 16-12-2026)
//
// Sustituye a `.contextMenu` / `Menu` del sistema en lo que tiene menú al mantener pulsado o en su ⋯ (canciones, portadas,
// carpetas, Fijados, Tus álbumes y los ⋯ de Biblioteca). Como el `ContextMenu` de Android (`ui/Kitchen.kt`):
// - el fondo se desenfoca y oscurece, lo pulsado sube nítido y el menú crece de su borde (0,25 s, curva de la marca);
// - sin rayas entre opciones, sólo una suave entre grupos (`.raya`); «Ver más» despliega el resto en el mismo menú;
// - si sin soltar se mueve el dedo más de 10 pt y lo pulsado se puede ordenar (`arrastre`), el menú se cierra y el dedo
//   sigue con la pieza, que ya está cogida (`FingerTracker`, como `FingerTracker.trasMenu` de Android, DECISIONS 131).
// Va en una ventana propia por encima de todo (también de las hojas), como el `Popup` de Android. El menú del sistema no
// deja pasar el dedo a un arrastre propio (sondas del 14 al 16-12-2026, `builds/bloque-n/`).

/// Una entrada del menú. Igual que `MenuEntry` de Android.
enum EntradaMenu {
    case accion(AccionMenu)
    /// Un submenú que se abre en el sitio, con su título arriba (como en iOS 16+).
    case sub(texto: String, icono: String?, hijos: [EntradaMenu])
    /// Raya suave entre dos grupos. Entre las opciones de un mismo grupo nunca hay raya (docs/NAVEGACION.md § 6).
    case raya
    /// «Ver más»: al tocarlo, `hijos` se despliega en su sitio, en el mismo menú.
    case mas([EntradaMenu])
    case nota(String)
    /// Varios artistas: al tocarla, el menú se va y salen en círculos (`CorroArtistas`) desde esta fila.
    case corro(texto: String, icono: String?, nombres: [String], elegir: (String) -> Void)
}

struct AccionMenu {
    let texto: String
    var icono: String? = nil
    var destructiva = false
    var activa = true
    var marcada = false
    /// Imagen propia a la derecha en vez del icono (la portada de una playlist).
    var imagen: UIImage? = nil
    let hacer: () -> Void

    init(_ texto: String, icono: String? = nil, destructiva: Bool = false, activa: Bool = true, marcada: Bool = false,
         imagen: UIImage? = nil, hacer: @escaping () -> Void) {
        self.texto = texto; self.icono = icono; self.destructiva = destructiva; self.activa = activa
        self.marcada = marcada; self.imagen = imagen; self.hacer = hacer
    }
}

extension Array where Element == EntradaMenu {
    /// Las rayas sólo separan grupos: nunca la primera, ni la última, ni dos seguidas (`sinRayasSueltas` de Android).
    var sinRayasSueltas: [EntradaMenu] {
        var out: [EntradaMenu] = []
        for e in self {
            if case .raya = e {
                guard let ultima = out.last else { continue }
                if case .raya = ultima { continue }
            }
            out.append(e)
        }
        while let ultima = out.last, case .raya = ultima { out.removeLast() }
        return out
    }

    /// Todas las acciones, también las de «Ver más» y los submenús, para VoiceOver (acciones de la fila).
    var accionesPlanas: [(String, () -> Void)] {
        var out: [(String, () -> Void)] = []
        for e in self {
            switch e {
            case .accion(let a) where a.activa: out.append((a.texto, a.hacer))
            case .mas(let hijos): out += hijos.accionesPlanas
            case .sub(let texto, _, let hijos):
                out += hijos.accionesPlanas.map { ("\(texto): \($0.0)", $0.1) }
            case .corro(let texto, _, let nombres, let elegir):
                out += nombres.map { n in ("\(texto): \(n)", { elegir(n) }) }
            default: break
            }
        }
        return out
    }
}

// MARK: - Dónde va (lógica pura, como `menuPlacement` de Android)

enum MenuSitio {
    /// Margen con lo tocado y con los bordes, en pt.
    static let margen: CGFloat = 8
    /// Ancho del menú (OK de Toxbox a las capturas del 16-12-2026: a 260 «Reproducir a continuación» se partía).
    static let ancho: CGFloat = 300
    /// Alto de una opción y de la zona de una raya.
    static let fila: CGFloat = 44
    static let raya: CGFloat = 13
    /// Radio del menú y su margen interior: el resalte de una opción es concéntrico (radio − margen).
    static let radio: CGFloat = 22
    static let dentro: CGFloat = 6

    struct Colocacion: Equatable {
        /// true: debajo de lo tocado (crece hacia abajo); false: encima (crece hacia arriba).
        let debajo: Bool
        /// Si va debajo, el borde de arriba del menú; si va encima, el de abajo.
        let y: CGFloat
        /// El alto máximo que le cabe (si es más alto, se desplaza dentro).
        let altoMax: CGFloat
        /// Borde izquierdo del menú.
        let x: CGFloat
    }

    /// `marco`: lo tocado; `zona`: la parte segura de la pantalla; `alto`: lo que mide el menú (aprox.).
    static func colocar(marco: CGRect, zona: CGRect, alto: CGFloat, ancho w: CGFloat) -> Colocacion {
        let arriba = zona.minY + margen, abajo = zona.maxY - margen
        let bajo = abajo - (marco.maxY + margen)
        let encima = (marco.minY - margen) - arriba
        let util = fila * 2
        let anchoReal = min(w, zona.width - 2 * margen)
        // Sale del lado de lo tocado: a la izquierda si está en la mitad izquierda; si no, alineado por la derecha.
        let x = marco.midX <= zona.midX
            ? max(zona.minX + margen, min(marco.minX, zona.maxX - margen - anchoReal))
            : min(zona.maxX - margen - anchoReal, max(zona.minX + margen, marco.maxX - anchoReal))
        if alto <= bajo { return Colocacion(debajo: true, y: marco.maxY + margen, altoMax: bajo, x: x) }
        if alto <= encima { return Colocacion(debajo: false, y: marco.minY - margen, altoMax: encima, x: x) }
        if max(bajo, encima) >= util {
            return bajo >= encima
                ? Colocacion(debajo: true, y: marco.maxY + margen, altoMax: bajo, x: x)
                : Colocacion(debajo: false, y: marco.minY - margen, altoMax: encima, x: x)
        }
        // Lo tocado ocupa casi toda la pantalla: el menú encima de ello, pegado a su borde de arriba.
        let y = min(max(marco.minY, arriba), max(arriba, abajo - alto))
        return Colocacion(debajo: true, y: y, altoMax: abajo - y, x: x)
    }

    /// Lo que mide un menú con estas entradas (con la letra del sistema).
    static func alto(_ entradas: [EntradaMenu], mas: Bool) -> CGFloat {
        let escala = UIFontMetrics.default.scaledValue(for: fila) / fila
        var h: CGFloat = 2 * dentro
        for e in entradas.sinRayasSueltas {
            switch e {
            case .raya: h += raya
            case .mas(let hijos): h += mas ? alto(hijos, mas: false) - 2 * dentro : fila * escala
            default: h += fila * escala
            }
        }
        return h
    }
}

// MARK: - Quién lo enseña

@MainActor
final class MenuPropio: ObservableObject {
    static let shared = MenuPropio()

    struct Abierto: Identifiable {
        let id = UUID()
        let entradas: [EntradaMenu]
        /// Lo tocado, en coordenadas de la pantalla.
        let marco: CGRect
        /// La foto de lo tocado (nil en un ⋯: el menú sale de la esquina del botón, sin vista previa).
        let foto: UIView?
        let zona: CGRect
        let arrastre: ((CGPoint) -> Void)?
    }

    @Published private(set) var abierto: Abierto?
    /// De 0 a 1: cuánto ha salido (lo anima la capa).
    @Published var salida: Double = 0
    @Published var mas = false
    @Published var sub: (texto: String, hijos: [EntradaMenu])?

    private var ventana: UIWindow?
    private weak var anterior: UIWindow?
    private var pausadas: [UIScrollView] = []
    private var inicioDedo: CGPoint?
    private var cerrando = false
    /// Al pasar al arrastre, las listas siguen quietas hasta que se levante el dedo: si no, la de detrás se desplazaba
    /// con el mismo dedo y lo arrastrado no cambiaba de sitio (CI del 17-12-2026).
    private var pausaHastaSoltar = false
    /// Vibración: se prepara al empezar a pulsar para que no llegue tarde.
    private let golpe = UIImpactFeedbackGenerator(style: .medium)

    /// Para los tests de interfaz: qué ha pasado (sólo con `-screenshotScenario`).
    @Published private(set) var registro = ""

    func preparar() { golpe.prepare() }

    /// Abre el menú de `ancla` (la vista tocada). `arrastre`: qué hacer si sin soltar se mueve el dedo (ordenar).
    func abrir(_ entradas: [EntradaMenu], ancla: UIView, conFoto: Bool = true, arrastre: ((CGPoint) -> Void)? = nil) {
        guard abierto == nil, let ventanaApp = ancla.window, let escena = ventanaApp.windowScene else { return }
        let marco = ancla.convert(ancla.bounds, to: nil)
        let foto = conFoto ? ventanaApp.resizableSnapshotView(from: marco, afterScreenUpdates: false, withCapInsets: .zero) : nil
        let zona = ventanaApp.bounds.inset(by: ventanaApp.safeAreaInsets)
        // Mientras está abierto, la lista de detrás no se desplaza con el mismo dedo.
        var v = ancla.superview
        pausadas = []
        while let cur = v { if let s = cur as? UIScrollView, s.isScrollEnabled { pausadas.append(s) }; v = cur.superview }
        pausadas.forEach { $0.isScrollEnabled = false }

        mas = false; sub = nil; salida = 0; cerrando = false
        abierto = Abierto(entradas: entradas, marco: marco, foto: foto, zona: zona, arrastre: arrastre)
        apunta("menu")

        let w = ventanaLista(escena)
        w.overrideUserInterfaceStyle = ancla.traitCollection.userInterfaceStyle
        anterior = escena.windows.first { $0.isKeyWindow && $0 !== w }
        w.makeKeyAndVisible()
        golpe.impactOccurred()
        UIAccessibility.post(notification: .screenChanged, argument: nil)

        // El mismo dedo: si se mueve más de 10 pt y se puede ordenar, el menú se va y empieza el arrastre.
        inicioDedo = nil
        FingerTracker.shared.follow(near: CGPoint(x: marco.midX, y: marco.midY), onMove: { [weak self] p in
            guard let self, self.abierto != nil, !self.cerrando else { return }
            guard let inicio = self.inicioDedo else { self.inicioDedo = p; return }
            guard hypot(p.x - inicio.x, p.y - inicio.y) > OrderGesture.slop, let arrastre = self.abierto?.arrastre else { return }
            self.apunta("arrastra")
            self.pausaHastaSoltar = true
            self.cerrar(rapido: true)
            arrastre(p)
        }, onEnd: { _ in })
    }

    /// Cierra y, cuando ya no se ve, hace `despues` (lo que abra otra cosa, como un aviso o una hoja).
    func cerrar(rapido: Bool = false, despues: (() -> Void)? = nil) {
        guard abierto != nil, !cerrando else { return }
        cerrando = true
        let listas = pausadas
        pausadas = []
        if pausaHastaSoltar {
            pausaHastaSoltar = false
            FingerTracker.shared.cuandoNoHayaDedos { listas.forEach { $0.isScrollEnabled = true } }
        } else {
            listas.forEach { $0.isScrollEnabled = true }
        }
        let reducir = UIAccessibility.isReduceMotionEnabled
        let dura = rapido || reducir ? Tokens.Motion.fast : Tokens.Motion.back * 0.7
        withAnimation(reducir ? .easeOut(duration: dura) : .uiEaseOut(dura)) { salida = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + dura) { [weak self] in
            guard let self else { return }
            self.abierto = nil
            self.cerrando = false
            self.ventana?.isHidden = true
            self.anterior?.makeKey()
            self.apunta("cerrado")
            despues?()
        }
    }

    /// Tocar una opción: se cierra el menú y después se hace (así lo que abra no choca con el menú que se va).
    func elegir(_ a: AccionMenu) {
        apunta("elige \(a.texto)")
        cerrar(despues: a.hacer)
    }

    private func ventanaLista(_ escena: UIWindowScene) -> UIWindow {
        if let v = ventana, v.windowScene === escena { return v }
        let v = UIWindow(windowScene: escena)
        v.windowLevel = .alert
        v.backgroundColor = .clear
        let h = UIHostingController(rootView: CapaMenuPropio(modelo: self))
        h.view.backgroundColor = .clear
        v.rootViewController = h
        ventana = v
        return v
    }

    private func apunta(_ t: String) {
        guard Demo.current != nil else { return }
        registro = (registro.split(separator: " ").suffix(11) + [Substring(t.replacingOccurrences(of: " ", with: "_"))]).joined(separator: " ")
    }
}

// MARK: - Lo que se ve

/// La foto de lo tocado (una vista de instantánea de UIKit: no se vuelve a dibujar nada de la app).
private struct FotoTocado: UIViewRepresentable {
    let vista: UIView
    func makeUIView(context: Context) -> UIView { vista }
    func updateUIView(_ v: UIView, context: Context) {}
}

private struct CapaMenuPropio: View {
    @ObservedObject var modelo: MenuPropio
    @Environment(\.accessibilityReduceMotion) private var reducir

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let a = modelo.abierto {
                let p = modelo.salida
                // Fondo desenfocado y algo oscurecido, como el menú del sistema; tocarlo cierra.
                Rectangle().fill(.ultraThinMaterial).opacity(0.9 * p)
                    .overlay(Color.black.opacity(0.10 * p))
                    .contentShape(Rectangle())
                    .onTapGesture { modelo.cerrar() }
                    .accessibilityHidden(true)
                if let foto = a.foto {
                    FotoTocado(vista: foto)
                        .frame(width: a.marco.width, height: a.marco.height)
                        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.row, style: .continuous))
                        .shadow(color: .black.opacity(0.16 * p), radius: 14, y: 6)
                        .scaleEffect(reducir ? 1 : 1 + 0.02 * p)
                        .position(x: a.marco.midX, y: a.marco.midY)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                menu(a, p: p)
            }
        }
        .ignoresSafeArea()
        // La primera vez, la capa nace con el menú ya abierto y `onChange` no salta: sin `onAppear` se quedaba
        // transparente (en el árbol, pero sin verse ni poder tocarse).
        .onAppear { if modelo.abierto != nil { crecer() } }
        .onChange(of: modelo.abierto?.id) { id in
            if id != nil { crecer() }
        }
    }

    private func crecer() {
        modelo.salida = 0
        // Sólo los tests (`-menuProgreso 0.5`): el menú se queda a mitad de crecer, para la captura a mitad.
        if let quieto = Demo.menuProgreso { modelo.salida = quieto; return }
        DispatchQueue.main.async {
            withAnimation(reducir ? .easeOut(duration: Tokens.Motion.fast) : .uiEaseOut(Tokens.Motion.normal)) { modelo.salida = 1 }
        }
    }

    @ViewBuilder private func menu(_ a: MenuPropio.Abierto, p: Double) -> some View {
        let entradas = modelo.sub?.hijos ?? a.entradas
        let alto = MenuSitio.alto(entradas, mas: modelo.mas) + (modelo.sub == nil ? 0 : MenuSitio.fila)
        // El lado se elige con el menú plegado y no cambia al desplegar «Ver más» (como Android).
        let c = MenuSitio.colocar(marco: a.marco, zona: a.zona, alto: MenuSitio.alto(a.entradas, mas: false),
                                  ancho: MenuSitio.ancho)
        let ancho = min(MenuSitio.ancho, a.zona.width - 2 * MenuSitio.margen)
        let ancla: UnitPoint = c.debajo ? (c.x + ancho / 2 < a.marco.midX ? .topTrailing : .topLeading)
                                        : (c.x + ancho / 2 < a.marco.midX ? .bottomTrailing : .bottomLeading)
        CuerpoMenu(modelo: modelo, entradas: entradas, maximo: c.altoMax)
            .frame(width: ancho)
            .frame(maxHeight: min(alto, c.altoMax))
            .fixedSize(horizontal: false, vertical: alto <= c.altoMax)
            .scaleEffect(reducir ? 1 : 0.62 + 0.38 * p, anchor: ancla)
            .opacity(p)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: c.debajo ? .topLeading : .bottomLeading)
            .padding(.leading, c.x)
            .padding(.top, c.debajo ? c.y : 0)
            .padding(.bottom, c.debajo ? 0 : UIScreen.main.bounds.height - c.y)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("menuAbierto")
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { modelo.cerrar() }
    }
}

private struct CuerpoMenu: View {
    @ObservedObject var modelo: MenuPropio
    let entradas: [EntradaMenu]
    let maximo: CGFloat
    @AppStorage("theme") private var themeID = AppTheme.glass.rawValue

    var body: some View {
        ViewThatFits(in: .vertical) {
            lista
            ScrollView { lista }
        }
        .background { superficie }
    }

    private var lista: some View {
        VStack(spacing: 0) {
            if let s = modelo.sub {
                Button { withAnimation(.mover(Tokens.Motion.normal)) { modelo.sub = nil } } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.left").font(.body.weight(.semibold))
                        Text(s.texto).font(.body.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16 - MenuSitio.dentro)
                    .frame(minHeight: MenuSitio.fila)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Atrás"))
            }
            ForEach(Array(entradas.sinRayasSueltas.enumerated()), id: \.offset) { _, e in fila(e) }
        }
        .padding(MenuSitio.dentro)
    }

    @ViewBuilder private func fila(_ e: EntradaMenu) -> some View {
        switch e {
        case .accion(let a):
            boton(a.texto, icono: a.marcada ? "checkmark" : a.icono, imagen: a.imagen, destructiva: a.destructiva, activa: a.activa) {
                modelo.elegir(a)
            }
        case .sub(let texto, let icono, let hijos):
            boton(texto, icono: icono, flecha: true) {
                withAnimation(.mover(Tokens.Motion.normal)) { modelo.sub = (texto, hijos) }
            }
        case .mas(let hijos):
            if modelo.mas {
                ForEach(Array(hijos.sinRayasSueltas.enumerated()), id: \.offset) { _, h in AnyView(fila(h)) }
            } else {
                boton(L("Ver más"), icono: "chevron.down") {
                    withAnimation(.mover(Tokens.Motion.normal)) { modelo.mas = true }
                }
            }
        case .raya:
            Rectangle().fill(Color.primary.opacity(0.14)).frame(height: 1)
                .padding(.horizontal, 16 - MenuSitio.dentro)
                .frame(height: MenuSitio.raya)
                .accessibilityHidden(true)
        case .nota(let t):
            Text(t).font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16 - MenuSitio.dentro).padding(.vertical, 11)
        case .corro(let texto, let icono, let nombres, let elegir):
            boton(texto, icono: icono, flecha: true) {
                let marco = modelo.abierto?.marco ?? .zero
                modelo.cerrar { CorroArtistas.enseñar(nombres, desde: marco, elegir: elegir) }
            }
        }
    }

    private func boton(_ texto: String, icono: String?, imagen: UIImage? = nil, destructiva: Bool = false,
                       activa: Bool = true, flecha: Bool = false, hacer: @escaping () -> Void) -> some View {
        Button(action: hacer) {
            HStack(spacing: 10) {
                Text(texto).font(.body).lineLimit(2).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if let imagen {
                    Image(uiImage: imagen).resizable().scaledToFill().frame(width: 28, height: 28)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else if let icono {
                    Image(systemName: icono).font(.body).frame(width: 22)
                }
                if flecha {
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .foregroundStyle(destructiva ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
            .padding(.horizontal, 16 - MenuSitio.dentro)
            .frame(minHeight: MenuSitio.fila)
            .contentShape(Rectangle())
        }
        .buttonStyle(ResalteMenu())
        .disabled(!activa)
        .opacity(activa ? 1 : 0.4)
    }

    /// iOS 26: el cristal del sistema (como sus menús). iOS 16–25: el material grueso con borde fino y sombra. Neón: su
    /// superficie (fondo casi negro, borde y brillo del acento).
    @ViewBuilder private var superficie: some View {
        let forma = RoundedRectangle(cornerRadius: MenuSitio.radio, style: .continuous)
        if themeID == AppTheme.neon.rawValue {
            ThemeSurface(radius: MenuSitio.radio)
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

/// El resalte al pulsar una opción: concéntrico con el menú (radio − margen interior).
private struct ResalteMenu: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: MenuSitio.radio - MenuSitio.dentro, style: .continuous)
                .fill(Color.primary.opacity(configuration.isPressed ? 0.10 : 0)))
    }
}

// MARK: - Engancharlo a una vista

/// La vista de UIKit de lo tocado: de ella salen su sitio en pantalla, su foto y las listas que la contienen. También
/// pone `FingerTracker` en la ventana antes de que nadie toque (sin él, el dedo no se puede pasar al arrastre).
final class AnclaMenu {
    fileprivate weak var vista: UIView?
    /// Lo que hace mantenerla pulsada (abrir su menú); nil si no tiene menú al mantener.
    fileprivate var alMantener: (() -> Void)?
}

/// Mantener pulsado, visto desde la ventana con UIKit: mira los toques sin quedárselos, así que deslizar sobre una
/// portada o una fila sigue desplazando la lista. Con `LongPressGesture` de SwiftUI encima de los botones, la
/// cuadrícula de Playlists no se desplazaba si el dedo empezaba en una portada (lo vio la CI del 17-12-2026).
/// Abre el menú de la vista con menú más pequeña que hay bajo el dedo.
final class PulsacionLargaMenus: UILongPressGestureRecognizer, UIGestureRecognizerDelegate {
    static let shared = PulsacionLargaMenus()
    fileprivate static let anclas = NSHashTable<AnclaMenuVista.Instalador>.weakObjects()

    private init() {
        super.init(target: nil, action: nil)
        addTarget(self, action: #selector(cambia))
        minimumPressDuration = Pulsacion.larga
        allowableMovement = 10
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    static func install(on window: UIWindow) {
        guard shared.view !== window else { return }
        shared.view?.removeGestureRecognizer(shared)
        window.addGestureRecognizer(shared)
    }

    @objc private func cambia() {
        guard state == .began, MenuPropio.shared.abierto == nil, let ventana = view as? UIWindow else { return }
        let p = location(in: ventana)
        let bajo = Self.anclas.allObjects.filter { v in
            guard v.window === ventana, v.ancla?.alMantener != nil, v.seVe else { return false }
            return v.convert(v.bounds, to: nil).contains(p)
        }
        let elegida = bajo.min { a, b in a.bounds.width * a.bounds.height < b.bounds.width * b.bounds.height }
        elegida?.ancla?.alMantener?()
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otro: UIGestureRecognizer) -> Bool { true }
}

private struct AnclaMenuVista: UIViewRepresentable {
    let ancla: AnclaMenu
    func makeUIView(context: Context) -> UIView {
        let v = Instalador()
        v.isUserInteractionEnabled = false
        v.backgroundColor = .clear
        v.ancla = ancla
        ancla.vista = v
        PulsacionLargaMenus.anclas.add(v)
        return v
    }
    func updateUIView(_ v: UIView, context: Context) {
        ancla.vista = v
        (v as? Instalador)?.ancla = ancla
    }
    final class Instalador: UIView {
        weak var ancla: AnclaMenu?
        /// En pantalla de verdad: ni escondida ni transparente (las pantallas de detrás de la pila siguen en la ventana).
        var seVe: Bool {
            var v: UIView? = self
            while let cur = v {
                if cur.isHidden || cur.alpha < 0.01 { return false }
                v = cur.superview
            }
            return window?.bounds.intersects(convert(bounds, to: nil)) == true
        }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window { FingerTracker.install(on: window); PulsacionLargaMenus.install(on: window) }
        }
    }
}

/// Mantener pulsado 0,5 s abre el menú propio (el mismo umbral que `Pulsacion.larga`: soltar después nunca toca ni abre,
/// DECISIONS 121–123). El gesto va a la vez que el del botón (`simultaneousGesture`), que sigue midiendo la pulsación.
private struct MenuAlMantener: ViewModifier {
    let activo: Bool
    let entradas: () -> [EntradaMenu]
    let arrastre: ((CGPoint) -> Void)?
    @State private var ancla = AnclaMenu()
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    /// Lo que hace mantener pulsado (lo dispara `PulsacionLargaMenus`), con las entradas de ahora.
    private func alMantener() -> Bool {
        let ancla = ancla, entradas = entradas, arrastre = arrastre
        ancla.alMantener = {
            guard let v = ancla.vista else { return }
            MenuPropio.shared.abrir(entradas(), ancla: v, arrastre: arrastre)
        }
        return true
    }

    func body(content: Content) -> some View {
        if activo {
            let _ = alMantener()
            content
                .background(AnclaMenuVista(ancla: ancla))
                .modifier(AccionesDeMenu(activo: voiceOver, entradas: entradas))
        } else {
            content
        }
    }
}

/// Con VoiceOver, las opciones del menú son acciones de la vista (rotor «Acciones»).
private struct AccionesDeMenu: ViewModifier {
    let activo: Bool
    let entradas: () -> [EntradaMenu]
    func body(content: Content) -> some View {
        if activo {
            content.accessibilityActions {
                ForEach(Array(entradas().accionesPlanas.enumerated()), id: \.offset) { _, a in
                    Button(a.0) { a.1() }
                }
            }
        } else {
            content
        }
    }
}

extension View {
    /// El menú propio al mantener pulsado. `arrastre`: dónde se puede ordenar, qué hacer al mover el dedo sin soltar.
    func menuPropio(activo: Bool = true, arrastre: ((CGPoint) -> Void)? = nil,
                    _ entradas: @escaping () -> [EntradaMenu]) -> some View {
        modifier(MenuAlMantener(activo: activo, entradas: entradas, arrastre: arrastre))
    }
}

/// El ⋯ (u otro botón) que abre el menú propio de un toque, sin vista previa: el menú sale de la esquina del botón.
struct BotonMenuPropio<Etiqueta: View>: View {
    let entradas: () -> [EntradaMenu]
    @ViewBuilder let etiqueta: () -> Etiqueta
    @State private var ancla = AnclaMenu()

    var body: some View {
        Button {
            guard let v = ancla.vista else { return }
            MenuPropio.shared.abrir(entradas(), ancla: v, conFoto: false)
        } label: { etiqueta() }
        .background(AnclaMenuVista(ancla: ancla))
    }
}

/// Sólo en el escenario de los tests: lo que ha hecho el menú propio (`menu-propio`), como `OrderDebugLabel`.
struct MenuPropioRegistro: View {
    @ObservedObject private var modelo = MenuPropio.shared
    var body: some View {
        if Demo.current != nil {
            Text(modelo.registro).font(.system(size: 1)).opacity(0.01)
                .accessibilityIdentifier("menu-propio").accessibilityLabel(modelo.registro)
                .allowsHitTesting(false)
        }
    }
}
