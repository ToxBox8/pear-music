import Foundation

// «Descargar tus datos» (DECISIONS 119): PulsosModel.historialEntero junta todas las páginas de GET /v1/puntos sin
// repetir movimientos; una página mala, un cursor repetido o un movimiento sin id no dejan un historial a medias.
// Las mismas páginas que BorrarAhoraTest de Android (revisión del remate del bloque 3, punto 6).

// PulsosModel usa CuentaCripto (CryptoKit) para el código de fundador y el id_operacion, que aquí no se prueban: con
// sólo Foundation, lo justo para compilar. Lo de verdad lo pasan los vectores (tools/spec/swift/probar.sh).
enum CuentaCripto {
    static let alfabeto = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    static func sha256(_ d: Data) -> Data { fatalError("no se usa en este test") }
    static func aleatorio(_ n: Int) -> Data { fatalError("no se usa en este test") }
    static func base32(_ d: Data) -> String { fatalError("no se usa en este test") }
    static func normalizarGrupo(_ texto: String) -> String { fatalError("no se usa en este test") }
}

var fallos = 0, total = 0
func cierto(_ c: Bool, _ que: String) { total += 1; if !c { fallos += 1; print("FALLA: \(que)") } }

func pagina(_ ids: [String?], _ siguiente: String?) -> Data {
    let movs: [[String: Any]] = ids.map { id in
        var m: [String: Any] = ["cantidad": 1, "saldo_tras": 1, "ts": 1, "motivo": "nuevo", "ref": NSNull()]
        if let id { m["id"] = id }
        return m
    }
    return try! JSONSerialization.data(withJSONObject: ["saldo": 7, "movimientos": movs, "siguiente": siguiente ?? NSNull()] as [String: Any])
}
func falla(_ que: String, _ pedir: @escaping (String?) async throws -> Data) async {
    do { _ = try await PulsosModel.historialEntero(pedir); cierto(false, "\(que): tenía que fallar") }
    catch is PulsosModel.HistorialIncompleto { cierto(true, que) }
    catch { cierto(false, "\(que): falla con otro error, \(error)") }
}

func pruebas() async {
    let cursor = "1-01ARZ3NDEKTSV4RRFFQ69G5FAV"
    var pedidos: [String?] = []
    do {
        let datos = try await PulsosModel.historialEntero { c in pedidos.append(c); return c == nil ? pagina(["a", "b"], cursor) : pagina(["b", "c"], nil) }
        let todo = try JSONSerialization.jsonObject(with: datos) as! [String: Any]
        let m = todo["movimientos"] as! [[String: Any]]
        cierto(pedidos == [nil, cursor], "pide la primera y después la del cursor: \(pedidos)")
        cierto(m.map { $0["id"] as! String } == ["a", "b", "c"], "junta las páginas sin repetir: \(m.map { $0["id"] ?? "" })")
        cierto(m.first?["motivo"] as? String == "nuevo", "el motivo, tal cual")
        cierto((todo["saldo"] as? NSNumber)?.intValue == 7, "el saldo de la primera página")
    } catch { cierto(false, "el historial bueno falla: \(error)") }

    await falla("una página mala") { _ in Data("{}".utf8) }
    await falla("un cursor repetido") { _ in pagina(["a"], cursor) }
    await falla("un movimiento sin id") { _ in pagina(["a", nil], nil) }
    await falla("un movimiento sin id en la segunda página") { c in c == nil ? pagina(["a"], cursor) : pagina([nil], nil) }
}

let hecho = DispatchSemaphore(value: 0)
Task { await pruebas(); hecho.signal() }
hecho.wait()
print("Historial de pulsos: \(total - fallos)/\(total) bien")
exit(fallos == 0 ? 0 : 1)
