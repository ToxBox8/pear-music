import SwiftUI
import UIKit

// Los artistas de una canción en círculos (bloque N, DECISIONS 132; como `ui/CorroArtistas.kt` de Android): salen del
// nombre o de la fila del menú, dan una vuelta rápida y se quedan quietos; tocar uno lo elige y tocar fuera los devuelve.
// Con uno solo se abre directo, sin círculos; con más de `CorroArtistas.maximo`, un menú con sus fotos.

/// Separa los artistas de una canción («A, B y C», «A & B» no: es un grupo). Como `artistasDe` de Android (DECISIONS 133).
func artistasDe(_ s: String) -> [String] {
    let patron = #",\s+(?!the creator\b|wind & fire\b)|\s+(?:y|e|and)\s+"#
    guard let re = try? NSRegularExpression(pattern: patron, options: [.caseInsensitive]) else { return [s] }
    var out: [String] = []
    var inicio = s.startIndex
    for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)) {
        guard let r = Range(m.range, in: s) else { continue }
        out.append(String(s[inicio..<r.lowerBound]))
        inicio = r.upperBound
    }
    out.append(String(s[inicio...]))
    var vistos = Set<String>()
    return out.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && vistos.insert($0).inserted }
}

/// Los artistas ya buscados en esta sesión: la foto del corro y su perfil salen de la misma búsqueda (`ArtistasVistos`).
@MainActor
enum ArtistasVistos {
    private static var vistos: [String: RemoteArtist] = [:]
    static let esperas: [Double] = [0, 0.7, 2.5]

    static func ya(_ nombre: String) -> RemoteArtist? { vistos[nombre] }

    /// Con reintentos: YouTube contesta a veces sin artistas cuando recibe muchas preguntas seguidas.
    static func insistir(_ nombre: String) async -> RemoteArtist? {
        if let a = vistos[nombre] { return a }
        for espera in esperas {
            if espera > 0 { try? await Task.sleep(nanoseconds: UInt64(espera * 1_000_000_000)) }
            if let a = await YTClient.findArtist(nombre) { vistos[nombre] = a; return a }
        }
        return nil
    }
}

/// La foto de un artista con su inicial debajo (lo que se ve mientras llega o si no tiene).
struct FotoArtista: View {
    let nombre: String
    var lado: CGFloat = 32
    @State private var url: URL?

    var body: some View {
        ZStack {
            CirculoInicial(inicial: inicialDe(nombre) ?? "?", lado: lado)
            if let url { CoverImage(url: url, placeholder: false).clipShape(Circle()) }
        }
        .frame(width: lado, height: lado)
        .task(id: nombre) {
            let a = await ArtistasVistos.insistir(nombre)
            url = a?.thumbnail
        }
        .accessibilityHidden(true)
    }
}

/// «Ir al artista» en un menú: directo con uno, en círculos con varios, en un submenú con fotos si son muchos.
@MainActor
func irAlArtista(_ nombres: [String], abrir: @escaping (String) -> Void) -> EntradaMenu? {
    switch nombres.count {
    case 0: return nil
    case 1: return .accion(AccionMenu(L("Ir al artista"), icono: "person") { abrir(nombres[0]) })
    case 2...CorroArtistas.maximo: return .corro(texto: L("Ir al artista"), icono: "person", nombres: nombres, elegir: abrir)
    default:
        return .sub(texto: L("Ir al artista"), icono: "person",
                    hijos: nombres.map { n in .accion(AccionMenu(n, icono: "person") { abrir(n) }) })
    }
}

@MainActor
enum CorroArtistas {
    /// Con más, el menú de siempre: los círculos ya no cabrían bien.
    static let maximo = 6
    /// Cada círculo tarda lo que cualquier cosa que se abre; el último sale `escalon` después.
    static let escalon = 0.06

    private static var ventana: UIWindow?

    /// Enseña los círculos saliendo de `desde` (coordenadas de la pantalla). Tocar uno llama a `elegir`.
    static func enseñar(_ nombres: [String], desde: CGRect, elegir: @escaping (String) -> Void) {
        guard let escena = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else { return }
        let w = UIWindow(windowScene: escena)
        w.windowLevel = .alert
        w.backgroundColor = .clear
        let anterior = escena.windows.first { $0.isKeyWindow }
        w.overrideUserInterfaceStyle = anterior?.traitCollection.userInterfaceStyle ?? .unspecified
        let vista = CapaCorro(nombres: nombres, de: CGPoint(x: desde.midX, y: desde.midY)) { elegido in
            w.isHidden = true
            anterior?.makeKey()
            ventana = nil
            if let elegido { elegir(elegido) }
        }
        let h = UIHostingController(rootView: vista)
        h.view.backgroundColor = .clear
        w.rootViewController = h
        ventana = w
        w.makeKeyAndVisible()
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }

    /// Dónde va el centro de cada círculo respecto al del corro, y su lado. En fila si la pantalla es baja.
    static func sitios(_ n: Int, ancho: CGFloat, alto: CGFloat) -> (lado: CGFloat, sitios: [CGPoint]) {
        if alto < 480 {
            let paso = min(140, (ancho - 32) / CGFloat(n))
            return (min(108, max(44, paso - 24)), (0..<n).map { CGPoint(x: (CGFloat($0) - CGFloat(n - 1) / 2) * paso, y: -14) })
        }
        let (lado, radio, inicio): (CGFloat, CGFloat, CGFloat) = {
            switch n {
            case 2: return (124, 84, 180)
            case 3: return (108, 100, -90)
            case 4: return (104, 112, -135)
            case 5: return (96, 120, -90)
            default: return (88, 130, -90)
            }
        }()
        let k = min(1, (ancho - 16) / (2 * radio + 112))
        return (lado * k, (0..<n).map { i in
            let a = (inicio + CGFloat(i) * 360 / CGFloat(n)) * .pi / 180
            return CGPoint(x: cos(a) * radio * k, y: sin(a) * radio * k)
        })
    }
}

/// Un círculo saliendo: `t` va de 0 (en el nombre) a 1 (en su sitio); el corro gira, las caras no.
private struct SalidaCirculo: GeometryEffect {
    var t: CGFloat
    let de: CGPoint
    let centro: CGPoint
    let sitio: CGPoint
    let medio: CGFloat
    let reducir: Bool
    var animatableData: CGFloat {
        get { t }
        set { t = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        let s = reducir ? 1 : max(0, t)
        let giro = reducir ? 0 : -(1 - s) * 2 * .pi
        let vx = sitio.x * s, vy = sitio.y * s
        let x = de.x + (centro.x - de.x) * s + vx * cos(giro) - vy * sin(giro)
        let y = de.y + (centro.y - de.y) * s + vx * sin(giro) + vy * cos(giro)
        let escala = reducir ? 1 : 0.14 + 0.86 * s
        var tr = CGAffineTransform(translationX: x - size.width / 2, y: y - medio)
        tr = tr.translatedBy(x: size.width / 2, y: medio).scaledBy(x: escala, y: escala).translatedBy(x: -size.width / 2, y: -medio)
        return ProjectionTransform(tr)
    }
}

private struct CapaCorro: View {
    let nombres: [String]
    let de: CGPoint
    let fin: (String?) -> Void
    @State private var salido = false
    @State private var cerrando = false
    @Environment(\.accessibilityReduceMotion) private var reducir

    var body: some View {
        GeometryReader { geo in
            let n = nombres.count
            let corro = CorroArtistas.sitios(n, ancho: geo.size.width, alto: geo.size.height)
            let centro = CGPoint(x: geo.size.width / 2, y: geo.size.height * (geo.size.height < 480 ? 0.5 : 0.45))
            let ancho = max(corro.lado, geo.size.height < 480 ? corro.lado + 16 : 112)
            ZStack(alignment: .topLeading) {
                Rectangle().fill(.ultraThinMaterial)
                    .overlay(Color(.systemBackground).opacity(0.5))
                    .opacity(salido ? 1 : 0)
                    .contentShape(Rectangle())
                    .onTapGesture { cerrar(nil) }
                    .accessibilityLabel(L("Cerrar"))
                    .accessibilityAddTraits(.isButton)
                ForEach(Array(nombres.enumerated()), id: \.offset) { i, nombre in
                    Button { cerrar(nombre) } label: {
                        VStack(spacing: 8) {
                            FotoArtista(nombre: nombre, lado: corro.lado)
                                .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
                            Text(nombre).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                                .lineLimit(n <= 3 ? 2 : 1).foregroundStyle(.primary)
                                .opacity(salido ? 1 : 0)
                                .animation(.uiEaseOut(Tokens.Motion.fast).delay(salido ? Tokens.Motion.slow * 0.8 : 0), value: salido)
                        }
                        .frame(width: ancho)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TactileButtonStyle())
                    .accessibilityLabel(nombre)
                    .modifier(SalidaCirculo(t: salido ? 1 : 0, de: de, centro: centro, sitio: corro.sitios[i],
                                            medio: corro.lado / 2, reducir: reducir))
                    .opacity(salido || reducir ? (salido ? 1 : 0) : 0)
                    .animation(reducir ? .easeOut(duration: Tokens.Motion.fast)
                               : .timingCurve(0.3, 0.2, 0.1, 1, duration: Tokens.Motion.slow)
                                   .delay(cerrando ? 0 : (n > 1 ? CorroArtistas.escalon * Double(i) / Double(n - 1) : 0)),
                               value: salido)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { cerrar(nil) }
        .onAppear { DispatchQueue.main.async { salido = true } }
    }

    private func cerrar(_ elegido: String?) {
        guard !cerrando else { return }
        cerrando = true
        if elegido != nil {
            // Elegido: se va de un fundido corto y se abre el perfil.
            fin(elegido)
            return
        }
        salido = false
        DispatchQueue.main.asyncAfter(deadline: .now() + (reducir ? Tokens.Motion.fast : Tokens.Motion.back)) { fin(nil) }
    }
}

/// El artista en los reproductores (bloque N, DECISIONS 132): tocarlo abre su perfil; con varios, salen en círculos con
/// su foto (hasta `CorroArtistas.maximo`; con más, el menú de siempre). Al ir, el reproductor se cierra (`IrA`).
struct ArtistaTocable: View {
    let song: Song
    @State private var marco: CGRect = .zero

    var body: some View {
        let nombres = artistasDe(song.artist)
        let abrir: (String) -> Void = { IrA.shared.abrir(.artista($0)) }
        Group {
            if song.local != nil || nombres.isEmpty {
                Text(song.artist)
            } else if nombres.count > CorroArtistas.maximo {
                BotonMenuPropio(entradas: { nombres.map { n in .accion(AccionMenu(n, icono: "person") { abrir(n) }) } }) {
                    Text(song.artist)
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    if nombres.count == 1 { abrir(nombres[0]) }
                    else { CorroArtistas.enseñar(nombres, desde: marco, elegir: abrir) }
                } label: { Text(song.artist) }
                .buttonStyle(.plain)
                .background(GeometryReader { g in
                    Color.clear.onAppear { marco = g.frame(in: .global) }
                        .onChange(of: g.frame(in: .global)) { marco = $0 }
                })
            }
        }
        .accessibilityHint(nombres.count > 1 ? L("Elige a qué artista ir") : L("Abre su perfil"))
        .accessibilityIdentifier("artistaReproductor")
    }
}
