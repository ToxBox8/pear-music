import Foundation

// Un valor JSON cualquiera (`JV`) y lo que esta versión no conoce de library.json (`JsonExtra`). Sólo Foundation: lo
// usan la sync (SyncModel.swift) y el modelo de la biblioteca (LibraryModel.swift), y se prueba en Linux
// (scripts/test-linux.sh). Android: los `JSONObject` de org.json y `JsonExtra` (data/JsonExtra.kt).

/// Un valor JSON cualquiera.
enum JV: Equatable, Codable {
    /// `int`: sólo un entero de |n| ≥ 9e15 (por encima, `Double` no lo guarda exacto y `canon` no lo escribe como entero); el resto, `num`. F-8 de la revisión del bloque 3:
    /// «lo desconocido se conserva tal cual» también para enteros de 64 bits (antes 9007199254740993 salía ...992).
    case null, bool(Bool), num(Double), int(Int64), str(String), arr([JV]), obj([String: JV])
    static let enteroExacto: UInt64 = 9_000_000_000_000_000 // 9e15, el mismo corte que `canon`

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let i = try? c.decode(Int64.self), i.magnitude >= JV.enteroExacto { self = .int(i) }
        else if let n = try? c.decode(Double.self) { self = .num(n) }
        else if let s = try? c.decode(String.self) { self = .str(s) }
        else if let a = try? c.decode([JV].self) { self = .arr(a) }
        else { self = .obj(try c.decode([String: JV].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .num(let n): if n == n.rounded(), abs(n) < 9e15 { try c.encode(Int64(n)) } else { try c.encode(n) }
        case .int(let i): try c.encode(i)
        case .str(let s): try c.encode(s)
        case .arr(let a): try c.encode(a)
        case .obj(let o): try c.encode(o)
        }
    }
    static func leer(_ data: Data) throws -> JV { try JSONDecoder().decode(JV.self, from: data) }
    func datos() -> Data { (try? JSONEncoder().encode(self)) ?? Data("null".utf8) }

    subscript(_ k: String) -> JV? {
        get { if case .obj(let o) = self { return o[k] }; return nil }
        set { if case .obj(var o) = self { o[k] = newValue; self = .obj(o) } }
    }
    var lista: [JV]? { if case .arr(let a) = self { return a }; return nil }
    var texto: String? { if case .str(let s) = self { return s }; return nil }
    var objeto: [String: JV]? { if case .obj(let o) = self { return o }; return nil }
    var esNulo: Bool { self == .null }

    /// Como `JSON.stringify` de JS con las claves ordenadas (el `canon` de la referencia): sirve para comparar
    /// contenidos igual en las tres implementaciones.
    var canon: String {
        switch self {
        case .null: return "null"
        case .bool(let b): return b ? "true" : "false"
        case .num(let n): return n == n.rounded() && abs(n) < 9e15 ? String(Int64(n)) : "\(n)"
        case .int(let i): return String(i)
        case .str(let s): return JV.citar(s)
        case .arr(let a): return "[" + a.map(\.canon).joined(separator: ",") + "]"
        case .obj(let o):
            return "{" + o.keys.sorted(by: JV.menorUtf16).map { JV.citar($0) + ":" + o[$0]!.canon }.joined(separator: ",") + "}"
        }
    }
    static func citar(_ s: String) -> String {
        var r = "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": r += "\\\""
            case "\\": r += "\\\\"
            case "\n": r += "\\n"
            case "\r": r += "\\r"
            case "\t": r += "\\t"
            case "\u{08}": r += "\\b"
            case "\u{0C}": r += "\\f"
            default:
                if u.value < 0x20 { r += String(format: "\\u%04x", u.value) } else { r.unicodeScalars.append(u) }
            }
        }
        return r + "\""
    }
    /// El `<` de las cadenas de JS (por unidades de UTF-16).
    static func menorUtf16(_ a: String, _ b: String) -> Bool { a.utf16.lexicographicallyPrecedes(b.utf16) }
    static func mayorOIgual(_ a: String, _ b: String) -> Bool { !menorUtf16(a, b) }
}

extension JV: Hashable {
    func hash(into h: inout Hasher) { h.combine(canon) }
}

/// Una clave de JSON cualquiera, para leer y escribir objetos con claves que no se conocen de antemano.
struct ClaveJSON: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(_ s: String) { stringValue = s }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

/// Lo que esta versión no conoce de library.json se conserva tal cual al guardar y al sincronizar (3-E; lo decidió
/// Toxbox el 2-12-2026: como `albumFolders`). Cada objeto del modelo (la biblioteca, una playlist, una canción, una
/// carpeta, un seguido, un álbum) guarda aquí sus claves desconocidas y las vuelve a escribir. Las marcas de la sync
/// (`a`, `v`, `vCanciones`) no: son de la sync y viven en lo último marcado. Casos: shared/library/campos-desconocidos.json.
/// Igual que `JsonExtra` de Android.
enum JsonExtra {
    /// Las marcas de la sync de cada elemento (sync.md §5.2): no se guardan como desconocidas.
    static let marcas: Set<String> = ["a", "v", "vCanciones"]

    /// Las claves del objeto que no están en `conocidas` (ni son marcas); nil si no hay ninguna.
    static func de(_ decoder: Decoder, conocidas: Set<String>) -> [String: JV]? {
        guard let c = try? decoder.container(keyedBy: ClaveJSON.self) else { return nil }
        var out: [String: JV] = [:]
        for k in c.allKeys where !conocidas.contains(k.stringValue) && !marcas.contains(k.stringValue) {
            if let v = try? c.decode(JV.self, forKey: k) { out[k.stringValue] = v }
        }
        return out.isEmpty ? nil : out
    }

    /// Escribe lo desconocido sin pisar lo que ya se ha escrito (`escritas`).
    static func poner(_ extra: [String: JV]?, en c: inout KeyedEncodingContainer<ClaveJSON>, escritas: Set<String>) throws {
        for (k, v) in extra ?? [:] where !escritas.contains(k) { try c.encode(v, forKey: ClaveJSON(k)) }
    }

    /// Une dos: lo de `mio` gana; lo que sólo tiene `otro` se añade (importar una copia).
    static func unir(_ mio: [String: JV]?, _ otro: [String: JV]?) -> [String: JV]? {
        guard let otro else { return mio }
        guard let mio else { return otro }
        return mio.merging(otro) { a, _ in a }
    }
}

/// Escribir un objeto clave a clave, apuntando cuáles van (para no pisarlas con lo desconocido).
struct EscritorJSON {
    var c: KeyedEncodingContainer<ClaveJSON>
    private(set) var escritas: Set<String> = []
    init(_ encoder: Encoder) { c = encoder.container(keyedBy: ClaveJSON.self) }
    mutating func pon<T: Encodable>(_ v: T, _ k: String) throws { try c.encode(v, forKey: ClaveJSON(k)); escritas.insert(k) }
    /// Sólo si no es nil (como `encodeIfPresent`).
    mutating func ponSiHay<T: Encodable>(_ v: T?, _ k: String) throws { if let v { try pon(v, k) } }
    /// nil se escribe como `null`.
    mutating func ponONulo<T: Encodable>(_ v: T?, _ k: String) throws {
        if let v { try pon(v, k) } else { try c.encodeNil(forKey: ClaveJSON(k)); escritas.insert(k) }
    }
    mutating func extra(_ e: [String: JV]?) throws { try JsonExtra.poner(e, en: &c, escritas: escritas) }
}
