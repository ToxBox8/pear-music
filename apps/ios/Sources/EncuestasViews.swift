import SwiftUI

// MARK: - Encuestas que dan pulsos (bloque 3, 3-D; puntos.md §6.8–§6.13 y §7; DECISIONS 109)
// Van dentro de «Pulsos» (una sección con las abiertas) y cada una se abre encima de Pulsos (Cuenta › Pulsos › la
// encuesta, como «Tengo un código»: el mapa de dos niveles no cambia). Al responder: la mascota «pensando», cada pregunta
// en su grupo y «Enviar» (el shu); al acabar, «+N pulsos» con «enamorada» y «Hecho». Siempre la línea de que las
// respuestas no van unidas a la cuenta. Igual que ui/EncuestasScreen.kt de Android.

/// Lo que se ve de las encuestas, sólo en memoria. Igual que `Encuestas.vista` de Android.
@MainActor
final class EncuestasEstado: ObservableObject {
    static let shared = EncuestasEstado()

    struct Vista: Equatable {
        var encuestas: [EncuestasModel.Encuesta]? = nil
        var cargando = false
        var error: String? = nil
        /// Las que aún puedes hacer.
        var pendientes: Int { encuestas?.filter { !$0.hecha }.count ?? 0 }
    }
    @Published private(set) var vista = Vista()
    private var dePrueba = false

    /// Sólo capturas y tests: una lista fija, sin red (nil = lo normal).
    func vistaDePrueba(_ v: Vista?) { dePrueba = v != nil; vista = v ?? Vista() }
    /// Sólo capturas y tests: lo que contesta «Enviar» (nil = la red).
    var responderDePrueba: ((EncuestasModel.Encuesta, String) throws -> EncuestasModel.Hecho)?

    func cargar() async {
        guard !vista.cargando, !dePrueba else { return }
        vista.cargando = true; vista.error = nil
        do {
            let datos = try await CuentaPear.shared.pedirEncuestas()
            guard !dePrueba else { return }
            if let l = EncuestasModel.leerLista(datos) { vista = Vista(encuestas: l) } else { vista.cargando = false; vista.error = "error_interno" }
        } catch {
            guard !dePrueba else { return }
            vista.cargando = false
            vista.error = (error as? CuentaPear.ErrorCuenta)?.codigo ?? "error_local"
        }
    }

    /// Envía las respuestas (firmadas con D). Si va bien, la encuesta pasa a «hecha» y el saldo y el movimiento entran en
    /// los pulsos sin volver a pedir nada. Con `encuesta_respondida` también la marca como hecha (ya la tenías).
    func responder(_ e: EncuestasModel.Encuesta, _ r: [String: EncuestasModel.Valor]) async throws -> EncuestasModel.Hecho {
        guard let cuerpo = EncuestasModel.cuerpo(e, r) else { throw CuentaPear.ErrorCuenta(codigo: "peticion_invalida") }
        let hecho: EncuestasModel.Hecho
        do {
            if let prueba = responderDePrueba { hecho = try prueba(e, cuerpo) } else {
                guard let h = EncuestasModel.leerHecho(try await CuentaPear.shared.responderEncuesta(e.id, cuerpo)) else {
                    throw CuentaPear.ErrorCuenta(codigo: "error_interno")
                }
                hecho = h
            }
        } catch let x as CuentaPear.ErrorCuenta {
            if x.codigo == "encuesta_respondida" { marcarHecha(e.id) }
            throw x
        }
        marcarHecha(e.id)
        PulsosEstado.shared.sumar(hecho.movimiento, saldo: hecho.saldo)
        return hecho
    }

    private func marcarHecha(_ id: String) {
        vista.encuestas = vista.encuestas?.map { var e = $0; if e.id == id { e.hecha = true }; return e }
    }

    /// Al salir de la cuenta.
    func olvidar() { if !dePrueba { vista = Vista() } }

    // MARK: Capturas (81–82 y la sección de 72), como `EncuestaDeEjemplo` de Android

    /// La de `tools/encuestas/encuesta-ejemplo.json` con fechas fijas, y otra ya hecha.
    static let ejemplo: [EncuestasModel.Encuesta] = {
        let texto = #"{"id":"prueba-diciembre","titulo":"¿Qué te parece Jiyu Pulse?","descripcion":"Dos minutos. Nos ayuda a decidir qué hacer después.","pulsos":100,"desde":1795046400,"hasta":1798758000,"hecha":false,"preguntas":[{"id":"p1","tipo":"unica","texto":"¿Qué reproductor usas más?","opciones":["Normal","Casete","Vinilo","Air"]},{"id":"p2","tipo":"multiple","texto":"¿Qué te gustaría que llegara antes?","opciones":["Temas","Marcos","Amigos","Widgets en iPhone"],"max":2},{"id":"p3","tipo":"escala","texto":"¿Cuánto se la recomendarías a alguien?","etiquetas":{"min":"Nada","max":"Mucho"}},{"id":"p4","tipo":"texto","texto":"¿Algo que quieras contarnos?","opcional":true}]}"# // i18n: no
        guard let a = EncuestasModel.leerEncuesta(texto, deLista: true) else { return [] }
        let b = EncuestasModel.Encuesta(id: "beta-noviembre", titulo: "Tu primera semana con la beta", descripcion: nil, pulsos: 50, // i18n: no
                                        desde: a.desde, hasta: a.hasta, minimo: nil, preguntas: a.preguntas, hecha: true)
        return [a, b]
    }()
    /// 81: las obligatorias contestadas («Enviar» encendido) y la de texto (opcional) en blanco.
    static let aMedias: [String: EncuestasModel.Valor] = ["p1": .una(2), "p2": .varias([0]), "p3": .escala(4)]
    static let hechoEjemplo = EncuestasModel.Hecho(pulsos: 100, saldo: 1350,
        movimiento: .init(id: "M9", cantidad: 100, motivo: "encuesta", ref: "prueba-diciembre", saldoTras: 1350, ts: 1795651200))
}

/// La línea de las respuestas anónimas, la misma en la lista y al responder.
private var lineaAnonima: String { L("Tus respuestas no van unidas a tu cuenta: se guardan aparte, sin tu nombre ni tu dispositivo.") }

/// Sección «Encuestas» de «Pulsos», con cuenta: las abiertas (las hechas, sin poder entrar) o por qué no hay.
struct SeccionEncuestas: View {
    let abrir: (EncuestasModel.Encuesta) -> Void
    @ObservedObject private var estado = EncuestasEstado.shared
    var body: some View {
        let v = estado.vista
        Section {
            if let lista = v.encuestas {
                if lista.isEmpty {
                    Fila(titulo: L("No hay encuestas ahora"), subtitulo: L("Cuando haya una nueva, saldrá aquí."))
                } else {
                    ForEach(lista) { e in
                        Button { abrir(e) } label: {
                            Fila(titulo: e.titulo,
                                 subtitulo: e.hecha ? L("Hecha. ¡Gracias!") : L("+{0} pulsos · hasta el {1}", e.pulsos, fechaEncuesta(e.hasta - 1)),
                                 icono: "checklist", flecha: !e.hecha)
                        }
                        .disabled(e.hecha)
                        .accessibilityIdentifier("encuesta-\(e.id)")
                    }
                }
            } else if let codigo = v.error {
                Fila(titulo: CuentaErrores.mensaje(codigo), icono: "checklist")
                Button { Task { await estado.cargar() } } label: { Label(L("Probar otra vez"), systemImage: "arrow.clockwise") }
            } else {
                Fila(titulo: L("Cargando…"))
            }
        } header: { Text(L("Encuestas")) } footer: { Text(lineaAnonima) }
        .filaDeHoja()
        .task { await estado.cargar() }
    }
}

/// Fecha en el idioma de la app, como en el historial de los pulsos.
func fechaEncuesta(_ ts: Int64) -> String {
    Date(timeIntervalSince1970: TimeInterval(ts))
        .formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: I18n.current == "va" ? "ca" : I18n.current)))
}

/// Sección «Encuestas» de «Pulsos», sin cuenta: qué son y «Crear cuenta» (en texto: el shu ya es el botón de arriba).
struct SeccionEncuestasSinCuenta: View {
    let crearCuenta: () -> Void
    var body: some View {
        Section {
            Button(action: crearCuenta) {
                HStack(spacing: 12) {
                    Image(systemName: "checklist").font(.body).frame(width: 28).accessibilityHidden(true)
                    Text(L("Crea tu cuenta para responderlas"))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(uiColor: .tertiaryLabel)).accessibilityHidden(true)
                }
                .foregroundStyle(.tint)
                .frame(minHeight: 44)
            }
            .accessibilityIdentifier("encuestasSinCuenta")
        } header: { Text(L("Encuestas")) } footer: {
            Text(L("Con una cuenta, respondes encuestas cortas y ganas pulsos. Las respuestas no van unidas a tu cuenta."))
        }
        .filaDeHoja()
    }
}

/// Cuenta › Pulsos › una encuesta: responderla y, al enviarla, las gracias. «Hecho» vuelve a «Pulsos».
struct EncuestaView: View {
    let id: String
    /// Sólo capturas: respuestas a medias (81) y ya enviada (82).
    var respuestasIniciales: [String: EncuestasModel.Valor] = [:]
    var hechoInicial: EncuestasModel.Hecho? = nil
    @ObservedObject private var estado = EncuestasEstado.shared
    @State private var respuestas: [String: EncuestasModel.Valor] = [:]
    @State private var hecho: EncuestasModel.Hecho?
    @State private var enviando = false
    @State private var error: String?
    @State private var listo = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form { contenido }
            .navigationTitle(L("Encuesta")).navigationBarTitleDisplayMode(.inline)
            .themed()
            .environment(\.defaultMinListHeaderHeight, 0)
            .onAppear { if !listo { listo = true; respuestas = respuestasIniciales; hecho = hechoInicial } }
    }

    @ViewBuilder private var contenido: some View {
        let e = estado.vista.encuestas?.first { $0.id == id }
        if let h = hecho {
            GraciasEncuesta(hecho: h) { dismiss() }
        } else if let e, !e.hecha {
            Section {
                Cabecera(pose: "pensando", titulo: e.titulo, texto: e.descripcion ?? L("Responde y gana {0} pulsos.", e.pulsos))
                    .listRowSeparator(.hidden)
                    .accessibilityIdentifier("encuesta")
                Text(lineaAnonima).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            ForEach(e.preguntas, id: \.id) { p in
                PreguntaEncuesta(pregunta: p, valor: respuestas[p.id]) { nuevo in
                    error = nil
                    if let nuevo { respuestas[p.id] = nuevo } else { respuestas[p.id] = nil }
                }
            }
            if let error { Section { Estado(ok: false, texto: error).accessibilityIdentifier("errorEncuesta") }.filaDeHoja() }
            let lista = EncuestasModel.contenido(e, respuestas) != nil
            Section {
                Button(enviando ? L("Enviando…") : L("Enviar · +{0} pulsos", e.pulsos)) { enviar(e) }
                    .buttonStyle(PillButtonStyle(prominent: true)).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    .disabled(!lista || enviando)
                    .accessibilityIdentifier("enviarEncuesta")
            } footer: {
                if !lista {
                    Text(L("Contesta las preguntas que no dicen «opcional» para enviarla.")).frame(maxWidth: .infinity).multilineTextAlignment(.center)
                }
            }
        } else {
            // Ya hecha (también si el servidor dice `encuesta_respondida` al enviarla) o ya no está en la lista.
            Section {
                if e != nil {
                    Cabecera(pose: "pensando", titulo: L("Ya respondiste esta encuesta"), texto: L("Sólo se responde una vez por cuenta. ¡Gracias!"))
                } else {
                    Cabecera(pose: "pensando", titulo: L("Esta encuesta ya no está"), texto: L("Puede que ya la hayas hecho o que se haya cerrado."))
                }
            }
            Section {
                Button(L("Volver a Pulsos")) { dismiss() }
                    .buttonStyle(PillButtonStyle(prominent: true)).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    .accessibilityIdentifier("volverEncuesta")
            }
        }
    }

    private func enviar(_ e: EncuestasModel.Encuesta) {
        enviando = true
        Task {
            defer { enviando = false }
            do { hecho = try await estado.responder(e, respuestas) }
            catch is CancellationError {} catch { self.error = CuentaPear.mensajeDe(error) }
        }
    }
}

/// Una pregunta en su grupo: única y múltiple con ✓, escala con un control segmentado y texto de una línea con su
/// contador y el aviso de datos personales.
private struct PreguntaEncuesta: View {
    let pregunta: EncuestasModel.Pregunta
    let valor: EncuestasModel.Valor?
    let cambiar: (EncuestasModel.Valor?) -> Void

    private var titulo: String { pregunta.opcional ? L("{0} (opcional)", pregunta.texto) : pregunta.texto }
    private var pie: String? {
        let p = pregunta
        switch p.tipo {
        case .multiple: return p.maximo < p.opciones.count ? L("Elige hasta {0}.", p.maximo) : L("Elige todas las que quieras.")
        case .escala: return p.etiquetas.map { L("1: {0} · 5: {1}", $0.min, $0.max) }
        case .texto:
            let t: String = { if case .texto(let s) = valor { return s }; return "" }()
            return L("No pongas tu nombre ni datos personales. {0} de {1}.", t.unicodeScalars.count, p.maximo)
        case .unica: return nil
        }
    }

    var body: some View {
        Section {
            switch pregunta.tipo {
            case .unica:
                ForEach(Array(pregunta.opciones.enumerated()), id: \.offset) { i, o in
                    let elegida: Bool = { if case .una(let x) = valor { return x == i }; return false }()
                    opcion(o, elegida: elegida, activa: true) {
                        cambiar(elegida && pregunta.opcional ? nil : .una(i))
                    }
                }
            case .multiple:
                let elegidas: Set<Int> = { if case .varias(let s) = valor { return s }; return [] }()
                ForEach(Array(pregunta.opciones.enumerated()), id: \.offset) { i, o in
                    let esta = elegidas.contains(i)
                    opcion(o, elegida: esta, activa: esta || elegidas.count < pregunta.maximo) {
                        let n = esta ? elegidas.subtracting([i]) : elegidas.union([i])
                        cambiar(n.isEmpty ? nil : .varias(n))
                    }
                }
            case .escala:
                let n: Int = { if case .escala(let x) = valor { return x }; return 0 }()
                Picker(titulo, selection: Binding(get: { n }, set: { cambiar(.escala($0)) })) {
                    ForEach(1...5, id: \.self) { Text("\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.vertical, 6)
                .accessibilityIdentifier("escala-\(pregunta.id)")
            case .texto:
                let t: String = { if case .texto(let s) = valor { return s }; return "" }()
                TextField(L("Escribe aquí"), text: Binding(get: { t }, set: { nuevo in
                    // Una sola línea (el Worker no acepta saltos) y como mucho `maximo` caracteres.
                    var limpio = nuevo.replacingOccurrences(of: "[\\r\\n]+", with: " ", options: .regularExpression)
                    if limpio.unicodeScalars.count > pregunta.maximo {
                        var u = String.UnicodeScalarView(); u.append(contentsOf: limpio.unicodeScalars.prefix(pregunta.maximo)); limpio = String(u)
                    }
                    cambiar(limpio.isEmpty ? nil : .texto(limpio))
                }))
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .accessibilityIdentifier("texto-\(pregunta.id)")
            }
        } header: { Text(titulo).textCase(nil) } footer: { if let pie { Text(pie) } }
        .filaDeHoja()
    }

    private func opcion(_ texto: String, elegida: Bool, activa: Bool, _ accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            HStack {
                Text(texto).foregroundStyle(activa ? Color(uiColor: .label) : Color(uiColor: .tertiaryLabel))
                Spacer(minLength: 8)
                if elegida { Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .disabled(!activa)
        .accessibilityAddTraits(elegida ? .isSelected : [])
    }
}

/// Al enviar: «+N pulsos», la mascota «enamorada» (me gusta · gracias, brandbook pág. 18) y «Hecho» (el shu).
private struct GraciasEncuesta: View {
    let hecho: EncuestasModel.Hecho
    let listo: () -> Void
    @ScaledMetric(relativeTo: .largeTitle) private var simbolo: CGFloat = 44
    var body: some View {
        Section {
            VStack(spacing: 2) {
                Mascota(pose: "enamorada").padding(.bottom, 10)
                HStack(spacing: 14) {
                    SimboloPulsos(lado: simbolo).foregroundStyle(.tint)
                    Text(PulsosEstado.cifraConSigno(Int64(hecho.pulsos))).displayTitle(Tokens.TypeSize.displayBalance).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.5)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("{0} pulsos más", PulsosEstado.cifra(Int64(hecho.pulsos))))
                Text(L("pulsos")).font(.headline).foregroundStyle(.secondary).accessibilityHidden(true)
                Text(L("¡Gracias por responder!")).font(.title3.bold()).multilineTextAlignment(.center).padding(.top, 14)
                    .accessibilityAddTraits(.isHeader)
                Text(L("Ahora tienes {0} pulsos.", PulsosEstado.cifra(hecho.saldo)))
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.top, 4)
            }
            .frame(maxWidth: .infinity).padding(.top, 12).listRowBackground(Color.clear)
            .accessibilityIdentifier("graciasEncuesta")
        }
        Section {
            Button(L("Hecho"), action: listo)
                .buttonStyle(PillButtonStyle(prominent: true)).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                .accessibilityIdentifier("hechoEncuesta")
        }
    }
}
