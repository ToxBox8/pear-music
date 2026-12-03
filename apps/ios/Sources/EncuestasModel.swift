import Foundation

/// Encuestas que dan pulsos (docs/spec/puntos.md §6.8–§6.13; bloque 3, 3-D). Leer la lista de
/// `GET /v1/puntos/encuestas`, comprobar las respuestas como el Worker (`encuestas-formato.js`) antes de enviarlas y el
/// cuerpo de la respuesta. Sólo Foundation: pasa los vectores de `puntos.json › encuestas` en Linux
/// (`tools/spec/swift`, objetivo `CuentaApp`). Igual que `Encuestas` de Android (data/Encuestas.kt).
enum EncuestasModel {
    static let ruta = "/v1/puntos/encuestas"
    static func rutaRespuestas(_ id: String) -> String { "\(ruta)/\(id)/respuestas" }

    enum Tipo: String { case unica, multiple, escala, texto }
    struct Pregunta: Equatable {
        let id: String
        let tipo: Tipo
        let texto: String
        var opcional = false
        var opciones: [String] = []
        var max: Int? = nil
        var etiquetas: (min: String, max: String)? = nil
        /// Cuántas opciones como mucho (múltiple) o cuántos caracteres (texto).
        var maximo: Int { max ?? (tipo == .multiple ? opciones.count : textoPorDefecto) }
        static func == (a: Pregunta, b: Pregunta) -> Bool {
            a.id == b.id && a.tipo == b.tipo && a.texto == b.texto && a.opcional == b.opcional && a.opciones == b.opciones
                && a.max == b.max && a.etiquetas?.min == b.etiquetas?.min && a.etiquetas?.max == b.etiquetas?.max
        }
    }
    struct Encuesta: Equatable, Identifiable {
        let id: String
        let titulo: String
        let descripcion: String?
        let pulsos: Int
        let desde: Int64
        let hasta: Int64
        let minimo: Int?
        let preguntas: [Pregunta]
        var hecha = false
    }

    /// Una respuesta mientras se rellena: índice, índices, 1–5 o texto.
    enum Valor: Equatable {
        case una(Int)
        case varias(Set<Int>)
        case escala(Int)
        case texto(String)
    }

    static let textoPorDefecto = 140
    private static let reId = "^[a-z0-9][a-z0-9-]{2,39}$"
    private static let reIdPregunta = "^[a-z0-9]{1,12}$"
    private static func casa(_ s: String, _ re: String) -> Bool { s.range(of: re, options: .regularExpression) != nil }

    /// Como `RE_CONTROL` del Worker: controles, DEL, C1 y los separadores de línea y de párrafo.
    private static func control(_ c: UInt32) -> Bool { c <= 0x1f || (0x7f...0x9f).contains(c) || c == 0x2028 || c == 0x2029 }
    private static func conControl(_ s: String) -> Bool { s.unicodeScalars.contains { control($0.value) } }
    private static func largo(_ s: String) -> Int { s.unicodeScalars.count }
    /// Lo que quita `trim()` de JS (también U+FEFF y los espacios de Unicode).
    private static func espacioJs(_ c: Unicode.Scalar) -> Bool {
        switch c.value {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF: return true
        default: return false
        }
    }
    static func trimJs(_ s: String) -> String {
        var u = Array(s.unicodeScalars)
        while let f = u.first, espacioJs(f) { u.removeFirst() }
        while let l = u.last, espacioJs(l) { u.removeLast() }
        var r = String.UnicodeScalarView(); r.append(contentsOf: u)
        return String(r)
    }
    /// Igual escalar a escalar (el `==` de Swift da por iguales NFC y NFD; el Worker no).
    private static func mismo(_ a: String, _ b: String) -> Bool { Array(a.unicodeScalars) == Array(b.unicodeScalars) }
    private static func esTexto(_ v: Any?, _ min: Int, _ max: Int) -> Bool {
        guard let s = v as? String else { return false }
        return !conControl(s) && mismo(s, trimJs(s)) && (min...max).contains(largo(s))
    }
    /// Un número entero de JSON (no `true`, no 1.5, no "10").
    private static func entero(_ v: Any?) -> Int64? {
        guard let n = v as? NSNumber, !esBooleano(n) else { return nil }
        let d = n.doubleValue
        guard d.rounded() == d, abs(d) <= 9_007_199_254_740_991 else { return nil }
        return n.int64Value
    }
    private static func esBooleano(_ n: NSNumber) -> Bool {
        #if canImport(Darwin)
        return CFGetTypeID(n) == CFBooleanGetTypeID()
        #else
        return String(cString: n.objCType) == "c" // __NSCFBoolean (un entero de JSON es «i», «q» o «d»)
        #endif
    }
    /// `true` o `false` de JSON (no 1 ni 0).
    private static func booleano(_ v: Any?) -> Bool? {
        guard let n = v as? NSNumber, esBooleano(n) else { return nil }
        return n.boolValue
    }
    private static func objeto(_ texto: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(texto.utf8), options: [.fragmentsAllowed])) as? [String: Any]
    }

    // MARK: Leer (§6.9 y §6.10)

    /// Una encuesta (lo que publica Toxbox o lo que llega en la lista), con las mismas reglas que `leerEncuesta` del
    /// Worker; nil si algo no cuadra. `deLista`: la de `GET /v1/puntos/encuestas` (sin `minimo` y con `hecha`).
    static func leerEncuesta(_ o: [String: Any], deLista: Bool = false) -> Encuesta? {
        let permitidas = Set(["id", "titulo", "descripcion", "pulsos", "desde", "hasta", "preguntas", deLista ? "hecha" : "minimo"])
        let k = Set(o.keys)
        guard k.isSubset(of: permitidas), ["id", "titulo", "pulsos", "desde", "hasta", "preguntas"].allSatisfy(k.contains) else { return nil }
        guard let id = o["id"] as? String, casa(id, reId) else { return nil }
        guard esTexto(o["titulo"], 1, 80), let titulo = o["titulo"] as? String else { return nil }
        if k.contains("descripcion"), !esTexto(o["descripcion"], 1, 300) { return nil }
        guard let pulsos = entero(o["pulsos"]), (1...1000).contains(pulsos) else { return nil }
        guard let desde = entero(o["desde"]), (0...100_000_000_000).contains(desde) else { return nil }
        guard let hasta = entero(o["hasta"]), (0...100_000_000_000).contains(hasta), hasta > desde else { return nil }
        var minimo: Int? = deLista ? nil : 20
        if k.contains("minimo") {
            guard let m = entero(o["minimo"]), (5...1000).contains(m) else { return nil }
            minimo = Int(m)
        }
        var hecha = false
        if deLista { guard let h = booleano(o["hecha"]) else { return nil }; hecha = h }
        guard let lista = o["preguntas"] as? [Any], (1...20).contains(lista.count) else { return nil }
        var ids = Set<String>()
        var preguntas: [Pregunta] = []
        for p in lista {
            guard let po = p as? [String: Any], let pr = leerPregunta(po, &ids) else { return nil }
            preguntas.append(pr)
        }
        return Encuesta(id: id, titulo: titulo, descripcion: o["descripcion"] as? String, pulsos: Int(pulsos), desde: desde,
                        hasta: hasta, minimo: minimo, preguntas: preguntas, hecha: hecha)
    }

    private static func leerPregunta(_ p: [String: Any], _ ids: inout Set<String>) -> Pregunta? {
        let k = Set(p.keys)
        guard k.isSubset(of: ["id", "tipo", "texto", "opcional", "opciones", "max", "etiquetas"]),
              ["id", "tipo", "texto"].allSatisfy(k.contains) else { return nil }
        guard let id = p["id"] as? String, casa(id, reIdPregunta), ids.insert(id).inserted else { return nil }
        guard let t = p["tipo"] as? String, let tipo = Tipo(rawValue: t) else { return nil }
        guard esTexto(p["texto"], 1, 200), let texto = p["texto"] as? String else { return nil }
        var opcional = false
        if k.contains("opcional") { guard let b = booleano(p["opcional"]) else { return nil }; opcional = b }
        switch tipo {
        case .unica, .multiple:
            if k.contains("etiquetas") { return nil }
            guard let arr = p["opciones"] as? [Any], (2...10).contains(arr.count) else { return nil }
            var op: [String] = []
            for v in arr { guard esTexto(v, 1, 80), let s = v as? String else { return nil }; op.append(s) }
            if Set(op.map { Array($0.utf8) }).count != op.count { return nil }
            if tipo == .unica && k.contains("max") { return nil }
            var max: Int? = nil
            if k.contains("max") {
                guard let m = entero(p["max"]), (1...Int64(op.count)).contains(m) else { return nil }
                max = Int(m)
            }
            return Pregunta(id: id, tipo: tipo, texto: texto, opcional: opcional, opciones: op, max: max == op.count ? nil : max)
        case .escala:
            if k.contains("opciones") || k.contains("max") { return nil }
            var et: (min: String, max: String)? = nil
            if k.contains("etiquetas") {
                guard let e = p["etiquetas"] as? [String: Any], Set(e.keys) == ["min", "max"], esTexto(e["min"], 1, 30), esTexto(e["max"], 1, 30),
                      let a = e["min"] as? String, let b = e["max"] as? String else { return nil }
                et = (a, b)
            }
            return Pregunta(id: id, tipo: tipo, texto: texto, opcional: opcional, etiquetas: et)
        case .texto:
            if k.contains("opciones") || k.contains("etiquetas") { return nil }
            var max: Int? = nil
            if k.contains("max") {
                guard let m = entero(p["max"]), (1...280).contains(m) else { return nil }
                max = Int(m)
            }
            return Pregunta(id: id, tipo: tipo, texto: texto, opcional: opcional, max: max == textoPorDefecto ? nil : max)
        }
    }

    static func leerEncuesta(_ texto: String, deLista: Bool = false) -> Encuesta? { objeto(texto).flatMap { leerEncuesta($0, deLista: deLista) } }

    /// La lista de `GET /v1/puntos/encuestas`, o nil si algo no cuadra (entonces no se enseña ninguna).
    static func leerLista(_ datos: Data) -> [Encuesta]? {
        guard let o = (try? JSONSerialization.jsonObject(with: datos)) as? [String: Any], let arr = o["encuestas"] as? [Any] else { return nil }
        var l: [Encuesta] = []
        for v in arr { guard let e = (v as? [String: Any]).flatMap({ leerEncuesta($0, deLista: true) }) else { return nil }; l.append(e) }
        return l
    }

    /// La forma canónica de una encuesta (para los vectores: igual que `JSON.stringify(leerEncuesta(…))` del Worker).
    static func canonica(_ e: Encuesta) -> String {
        var s = "{\"id\":\(js(e.id)),\"titulo\":\(js(e.titulo))"
        if let d = e.descripcion { s += ",\"descripcion\":\(js(d))" }
        s += ",\"pulsos\":\(e.pulsos),\"desde\":\(e.desde),\"hasta\":\(e.hasta)"
        if let m = e.minimo { s += ",\"minimo\":\(m)" }
        s += ",\"preguntas\":["
        for (i, p) in e.preguntas.enumerated() {
            if i > 0 { s += "," }
            s += "{\"id\":\(js(p.id)),\"tipo\":\(js(p.tipo.rawValue)),\"texto\":\(js(p.texto))"
            if p.opcional { s += ",\"opcional\":true" }
            if !p.opciones.isEmpty { s += ",\"opciones\":[" + p.opciones.map(js).joined(separator: ",") + "]" }
            if let m = p.max { s += ",\"max\":\(m)" }
            if let et = p.etiquetas { s += ",\"etiquetas\":{\"min\":\(js(et.min)),\"max\":\(js(et.max))}" }
            s += "}"
        }
        return s + "]}"
    }

    // MARK: Responder (§6.10)

    /// Lo que se escribe en una respuesta de texto: NFC y sin espacios a los lados (como el Worker).
    static func normalizar(_ t: String) -> String { trimJs(t.precomposedStringWithCanonicalMapping) }

    /// El contenido canónico de unas respuestas (lo que guardará el servidor), o nil si no valen: las mismas reglas que
    /// `contenidoRespuestas` del Worker. La app lo usa para encender «Enviar» y no mandar lo que el Worker rechazaría.
    static func contenido(_ e: Encuesta, _ r: [String: Valor]) -> String? {
        let porId = Set(e.preguntas.map(\.id))
        guard Set(r.keys).isSubset(of: porId) else { return nil }
        var partes: [String] = []
        for p in e.preguntas {
            guard let v = r[p.id] else { if p.opcional { continue } else { return nil } }
            let json: String
            switch (p.tipo, v) {
            case (.unica, .una(let i)):
                guard p.opciones.indices.contains(i) else { return nil }
                json = "\(i)"
            case (.multiple, .varias(let s)):
                guard (1...p.maximo).contains(s.count), s.allSatisfy(p.opciones.indices.contains) else { return nil }
                json = "[" + s.sorted().map(String.init).joined(separator: ",") + "]"
            case (.escala, .escala(let n)):
                guard (1...5).contains(n) else { return nil }
                json = "\(n)"
            case (.texto, .texto(let bruto)):
                let t = normalizar(bruto)
                if t.isEmpty { if p.opcional { continue } else { return nil } }
                guard !conControl(t), largo(t) <= p.maximo else { return nil }
                json = js(t)
            default: return nil
            }
            partes.append(js(p.id) + ":" + json)
        }
        guard !partes.isEmpty else { return nil }
        return "{" + partes.joined(separator: ",") + "}"
    }

    /// Lee el cuerpo de una respuesta como lo leería el Worker (para los vectores): `{"respuestas":{…}}` → valores.
    static func valoresDeCuerpo(_ e: Encuesta, _ texto: String) -> [String: Valor]? {
        guard let o = objeto(texto), Set(o.keys) == ["respuestas"], let r = o["respuestas"] as? [String: Any] else { return nil }
        let porId = Dictionary(e.preguntas.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var vals: [String: Valor] = [:]
        for (k, v) in r {
            guard let p = porId[k] else { return nil }
            switch p.tipo {
            case .unica:
                guard let n = entero(v), (0...1000).contains(n) else { return nil }
                vals[k] = .una(Int(n))
            case .multiple:
                guard let a = v as? [Any] else { return nil }
                var l: [Int] = []
                for x in a { guard let n = entero(x), (0...1000).contains(n) else { return nil }; l.append(Int(n)) }
                guard Set(l).count == l.count else { return nil }
                vals[k] = .varias(Set(l))
            case .escala:
                guard let n = entero(v), (-1000...1000).contains(n) else { return nil }
                vals[k] = .escala(Int(n))
            case .texto:
                guard let s = v as? String else { return nil }
                vals[k] = .texto(s)
            }
        }
        return vals
    }

    /// El cuerpo que envía la app: `{"respuestas":<contenido>}` (el servidor lo reescribe igual, §6.10).
    static func cuerpo(_ e: Encuesta, _ r: [String: Valor]) -> String? { contenido(e, r).map { "{\"respuestas\":\($0)}" } }

    /// Un texto como lo escribe `JSON.stringify`: escapa `"`, `\` y los controles; el resto, tal cual.
    static func js(_ s: String) -> String {
        var r = "\""
        for c in s.unicodeScalars {
            switch c {
            case "\"": r += "\\\""
            case "\\": r += "\\\\"
            case "\u{08}": r += "\\b"
            case "\u{0C}": r += "\\f"
            case "\n": r += "\\n"
            case "\r": r += "\\r"
            case "\t": r += "\\t"
            default:
                if c.value < 0x20 { r += String(format: "\\u%04x", c.value) } else { r.unicodeScalars.append(c) }
            }
        }
        return r + "\""
    }

    /// Lo que devuelve `POST …/respuestas`: `{pulsos, movimiento, saldo}`.
    struct Hecho: Equatable { let pulsos: Int; let saldo: Int64; let movimiento: PulsosModel.Movimiento }
    static func leerHecho(_ datos: Data) -> Hecho? {
        guard let o = (try? JSONSerialization.jsonObject(with: datos)) as? [String: Any],
              let pulsos = entero(o["pulsos"]), (1...1000).contains(pulsos),
              let saldo = entero(o["saldo"]), saldo >= 0, let m = o["movimiento"] else { return nil }
        let pagina: [String: Any] = ["saldo": saldo, "movimientos": [m], "siguiente": NSNull()]
        guard let d = try? JSONSerialization.data(withJSONObject: pagina),
              let mov = PulsosModel.leer(d)?.movimientos.first else { return nil }
        return Hecho(pulsos: Int(pulsos), saldo: saldo, movimiento: mov)
    }
}
