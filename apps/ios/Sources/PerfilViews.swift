import SwiftUI
import UIKit

// MARK: - Cabecera de Inicio, «Tu perfil» y Cuenta fuera de Ajustes (bloque 3, 3-C; DECISIONS 108)
// Igual que `BotonPerfil`, `MenuInicio` (ui/Home.kt) y `PerfilScreen` (ui/PerfilScreen.kt) de Android.

/// La primera letra (o emoji) del nombre de la cuenta, en mayúscula; nil si no tiene nombre. `Character` ya es un grafema
/// entero (como `BreakIterator.getCharacterInstance()` en Android).
func inicialDe(_ nombre: String) -> String? {
    let t = nombre.trimmingCharacters(in: .whitespacesAndNewlines)
    return t.first.map { String($0).uppercased() }
}

/// El círculo con la inicial (cabecera de Inicio y «Tu perfil»): «elegido sin acento» (washi con texto sumi; en oscuro,
/// washi al 16 % con texto washi), nunca relleno shu: el shu de Inicio es el número de la campana (docs/COLOR.md). En la
/// 3.1 llevará la foto dentro y el marco alrededor.
struct CirculoInicial: View {
    /// La inicial; nil dibuja la persona (sin cuenta o sin nombre).
    let inicial: String?
    let lado: CGFloat
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let oscuro = scheme == .dark
        ZStack {
            Circle().fill(oscuro ? Tokens.Brand.washi.opacity(0.16) : Tokens.Brand.washi)
            Circle().strokeBorder(Color(.separator), lineWidth: 0.5)
            if let inicial {
                Text(inicial).font(lado > 60 ? .largeTitle : .headline).lineLimit(1)
                    .foregroundStyle(oscuro ? Tokens.Brand.washi : Tokens.Brand.sumi)
            } else {
                Image(systemName: "person.fill").font(.system(size: lado * 0.42))
                    .foregroundStyle(oscuro ? Tokens.Brand.washi : Tokens.Brand.sumi)
            }
        }
        .frame(width: lado, height: lado)
    }
}

/// Tu círculo de la cabecera de Inicio (3-C): tu inicial; sin cuenta, o con la cuenta sin nombre, una persona en el mismo
/// botón que el Jam.
struct BotonPerfil: View {
    let abrir: () -> Void
    @ObservedObject private var cuenta = CuentaPear.shared
    @AppStorage("accountName") private var nombre = ""
    var body: some View {
        Button(action: abrir) {
            if cuenta.tieneCuenta, let inicial = inicialDe(nombre) {
                CirculoInicial(inicial: inicial, lado: 32)
            } else {
                Image(systemName: "person.crop.circle")
            }
        }
        .frame(minWidth: 44, minHeight: 44)
        .accessibilityLabel(L("Tu perfil"))
        .accessibilityIdentifier("botonPerfil")
    }
}

/// ⋯ de Inicio (3-C): el `Menu` del sistema (los menús de iOS son los del sistema, DECISIONS 102) con Ajustes, Cuenta y
/// Pulsos. El símbolo de los pulsos no es un SF Symbol: se pinta una vez a imagen plantilla.
struct MenuInicio: View {
    let ajustes: () -> Void
    let cuenta: () -> Void
    let pulsos: () -> Void
    var body: some View {
        Menu {
            Button(action: ajustes) { Label(L("Ajustes"), systemImage: "gearshape") }
            Button(action: cuenta) { Label(L("Cuenta"), systemImage: "person.crop.circle") }
            Button(action: pulsos) {
                Label { Text(L("Pulsos")) } icon: { Image(uiImage: SimboloPulsos.imagen) }
            }
        } label: {
            Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(L("Más opciones"))
        .accessibilityIdentifier("menuInicio")
    }
}

extension SimboloPulsos {
    /// El símbolo como imagen plantilla (para los `Menu` del sistema, que sólo aceptan imágenes).
    @MainActor static let imagen: UIImage = {
        let r = ImageRenderer(content: SimboloPulsos(lado: 20).foregroundStyle(Color.black).padding(1))
        r.scale = UIScreen.main.scale
        return (r.uiImage ?? UIImage()).withRenderingMode(.alwaysTemplate)
    }()
}

/// Para abrir Cuenta (o Pulsos) desde fuera de Inicio (p. ej. al acabar la bienvenida con «Crear cuenta»): Inicio lo
/// recoge y la apila. Antes era una hoja propia; desde el 3-C va en la pila de Inicio, como en Android.
@MainActor
final class CuentaAbrir: ObservableObject {
    static let shared = CuentaAbrir()
    enum Pedida { case cuenta, pulsos }
    @Published var pedida: Pedida?
}

/// Una pantalla de la cuenta abierta SIN Cuenta debajo (⋯ › Pulsos en Inicio, 3-C): atrás vuelve a Inicio. Lleva su
/// propio `NavCuenta`: `cambiar` la sustituye (Pulsos › «Crear cuenta»), `ir` abre una encima y, al acabar un recorrido
/// (`alInicio`), se queda Cuenta en su sitio, como `NavCuenta.alInicio` de Android («deja Cuenta debajo»).
struct CuentaSuelta: View {
    let inicio: PantallaCuenta
    /// nil = Cuenta (tras acabar un recorrido).
    @State private var actual: PantallaCuenta??
    @State private var encima: PantallaCuenta?

    private var ahora: PantallaCuenta? { actual ?? inicio }
    private var nav: NavCuenta {
        NavCuenta(ir: { encima = $0 },
                  cambiar: { p in if encima != nil { encima = p } else { actual = .some(p) } },
                  alInicio: { encima = nil; actual = .some(nil) })
    }

    var body: some View {
        Group {
            if let p = ahora {
                CuentaPantalla(p).id(p)
                    .navigationDestination(isPresented: Binding(get: { encima != nil }, set: { if !$0 { encima = nil } })) {
                        if let e = encima { CuentaPantalla(e).id(e).environment(\.navCuenta, nav) }
                    }
            } else {
                CuentaView()
            }
        }
        .environment(\.navCuenta, nav)
    }
}

// MARK: «Tu perfil»

/// «Tu perfil» (3-C, lo decidió Toxbox): se abre con el círculo de arriba a la derecha de Inicio. Con cuenta: arriba tú
/// (el círculo con tu inicial, el nombre de la cuenta y la insignia «Fundador» si la tienes), sin mascota; debajo, tu
/// saldo (abre Pulsos), Cuenta y Estadísticas. Sin cuenta: la mascota «victoria», qué es y «Crear cuenta» (el único
/// shu), Pulsos y Estadísticas. Sitio reservado para la 3.1, sin dibujar: la foto dentro del círculo, el marco
/// alrededor, el apodo debajo del nombre, «Tu marco» en la sección de Cuenta y «Amigos» al final.
struct PerfilView: View {
    @ObservedObject private var cuenta = CuentaPear.shared
    /// Lo que se abre encima (el `navigationDestination` va fuera del `Form`, que es perezoso).
    @State private var abierta: DesdePerfil?
    var body: some View {
        Form {
            if cuenta.tieneCuenta { PerfilConCuenta(abrir: { abierta = $0 }) } else { PerfilSinCuenta(abrir: { abierta = $0 }) }
        }
        .navigationTitle(L("Tu perfil"))
        .navigationBarTitleDisplayMode(.inline)
        .themed()
        .environment(\.defaultMinListHeaderHeight, 0) // F-4: sin el hueco de arriba (como Android)
        .navigationDestination(isPresented: Binding(get: { abierta != nil }, set: { if !$0 { abierta = nil } })) {
            switch abierta {
            case .pulsos: CuentaSuelta(inicio: .pulsos)
            case .cuenta: CuentaView()
            case .crear: CuentaView(abrir: .crear)
            case .estadisticas: StatsView()
            case nil: EmptyView()
            }
        }
    }
}

private enum DesdePerfil: Hashable { case pulsos, cuenta, crear, estadisticas }

private struct PerfilConCuenta: View {
    @ObservedObject private var pulsos = PulsosEstado.shared
    @AppStorage("accountName") private var nombre = ""
    let abrir: (DesdePerfil) -> Void

    var body: some View {
        let v = pulsos.vista
        Section {
            VStack(spacing: 0) {
                CirculoInicial(inicial: inicialDe(nombre), lado: 96) // 3.1: la foto dentro y el marco alrededor
                Text(nombre.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? L("Tu cuenta") : nombre.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.title2.bold()).multilineTextAlignment(.center).padding(.top, 12)
                    .accessibilityAddTraits(.isHeader)
                // 3.1: el apodo, aquí.
                if nombre.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(L("Ponle nombre en Cuenta › Seguridad y cuenta.")).font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).padding(.top, 2)
                }
                if v.fundador { InsigniaFundador().padding(.top, 10) }
            }
            .frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 6)
            .listRowBackground(Color.clear)
            .accessibilityIdentifier("perfilConCuenta")
        }
        Section {
            // El saldo es el acceso a Pulsos.
            Button { abrir(.pulsos) } label: {
                Fila(titulo: v.saldo.map { $0 == 1 ? L("1 pulso") : L("{0} pulsos", PulsosEstado.cifra($0)) } ?? L("Pulsos"),
                     subtitulo: L("Movimientos y qué son"), pulsos: true, flecha: true)
            }
            .accessibilityIdentifier("perfilSaldo")
        }
        .filaDeHoja()
        Section {
            Button { abrir(.cuenta) } label: {
                Fila(titulo: L("Cuenta"), subtitulo: L("Dispositivos, sincronización y seguridad"), icono: "person.crop.circle", flecha: true)
            }
            .accessibilityIdentifier("perfilCuenta")
            // 3.1: «Tu marco» (elegir marco), aquí. Y debajo de esta sección, «Amigos».
        }
        .filaDeHoja()
        FilaEstadisticas(abrir: { abrir(.estadisticas) })
            .task { await pulsos.cargar() }
    }
}

private struct PerfilSinCuenta: View {
    let abrir: (DesdePerfil) -> Void
    var body: some View {
        Section {
            Cabecera(pose: "victoria", titulo: L("Tu perfil va con tu cuenta"),
                     texto: L("Créala gratis y sin contraseña: tu música viaja cifrada entre tus dispositivos y ganas pulsos."))
                .listRowSeparator(.hidden)
                .accessibilityIdentifier("perfilSinCuenta")
            // «Crear cuenta» se abre encima de Cuenta: al acabar, se llega a Cuenta; atrás, aquí… como en Android.
            Button(L("Crear cuenta")) { abrir(.crear) }
                .buttonStyle(PillButtonStyle(prominent: true))
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 0, trailing: 0)) // F-4: a todo el ancho de las filas
                .accessibilityIdentifier("crearCuentaPerfil")
            Button { abrir(.cuenta) } label: {
                Text(L("Ya tengo cuenta")).foregroundStyle(.tint).frame(maxWidth: .infinity, minHeight: 44)
            }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            .accessibilityIdentifier("yaTengoCuenta")
        }
        Section {
            Button { abrir(.pulsos) } label: {
                Fila(titulo: L("Pulsos"), subtitulo: L("Qué son y cómo se ganan"), pulsos: true, flecha: true)
            }
        }
        .filaDeHoja()
        FilaEstadisticas(abrir: { abrir(.estadisticas) })
    }
}

/// Estadísticas (cambio 6 del 3-E bis, lo pidió Toxbox): salió de «Tu música» y está aquí, con cuenta y sin ella (son
/// del dispositivo). Dice las escuchas de este mes, como decía su fila. Igual que `FilaEstadisticas` de Android.
private struct FilaEstadisticas: View {
    let abrir: () -> Void
    @ObservedObject private var stats = PlayStats.shared
    var body: some View {
        let mes = stats.plays.filter { $0.at >= PlayStats.since(.month) }.count
        Section {
            Button(action: abrir) {
                Fila(titulo: L("Estadísticas"), subtitulo: mes == 1 ? L("1 escucha este mes") : L("{0} escuchas este mes", mes),
                     icono: "chart.bar", flecha: true)
            }
            .accessibilityIdentifier("estadisticasPerfil")
        }
        .filaDeHoja()
    }
}

/// Insignia «Fundador»: cápsula sumi con texto washi (COLOR.md: insignia; no gasta el shu). Como `NewBadge`.
private struct InsigniaFundador: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "rosette").font(.footnote)
            Text(L("Fundador")).font(.footnote.weight(.semibold))
        }
        .foregroundStyle(Tokens.Brand.washi)
        .padding(.leading, 8).padding(.trailing, 12).padding(.vertical, 4)
        .background(Capsule().fill(Tokens.Brand.sumi))
        .overlay(Capsule().strokeBorder(Tokens.Brand.washi.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("insigniaFundador")
    }
}
