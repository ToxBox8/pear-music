import Foundation

// Música propia (3-E, DECISIONS 110), sólo Foundation: scripts/test-linux.sh. Lo que no se conoce de library.json se
// conserva al guardar y al pasar por la sync (shared/library/campos-desconocidos.json), cómo se lee una canción propia
// (canciones-locales.json › lectura) y que una playlist mezclada llega a otro dispositivo. Con el código de verdad
// (LibraryModel.swift, JsonValor.swift, SyncModel.swift). Igual que `MusicaPropiaTest` de Android. Las huellas (SHA-256)
// van con CryptoKit / swift-crypto en tools/spec/swift (objetivo CuentaApp).

var fallos = 0, total = 0
func comprobar(_ ok: Bool, _ que: String) { total += 1; if !ok { fallos += 1; print("FALLA: \(que)") } }

let dir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "../../shared/library")
func leer(_ n: String) -> JV { try! JV.leer(try! Data(contentsOf: dir.appendingPathComponent(n))) }

/// `Library.exportData` sin portadas, con los órdenes de `ajustes`.
func exportar(_ lib: LibraryFile, _ ajustes: UserDefaults) -> JV {
    var dict = (try! JSONSerialization.jsonObject(with: try! JSONEncoder().encode(lib))) as! [String: Any]
    LibraryFile.ponerOrdenes(en: &dict, de: ajustes)
    return try! JV.leer(try! JSONSerialization.data(withJSONObject: dict))
}
/// `Library.adoptarSync`: de la más antigua a la más nueva, con `localSongs` y lo desconocido.
func adoptar(_ datos: Data, _ ajustes: UserDefaults) -> LibraryFile {
    let f = try! LibraryFile.decode(datos)
    LibraryFile.adoptarOrdenes((try! JSONSerialization.jsonObject(with: datos)) as! [String: Any], en: ajustes)
    return LibraryFile(favorites: f.favorites, playlists: f.playlists.reversed(), recents: f.recents, folders: (f.folders ?? []).reversed(),
                       followedArtists: f.followedArtists, albumFolders: (f.albumFolders ?? []).reversed(),
                       localSongs: f.localSongs, extra: f.extra)
}
func ajustes(_ n: String) -> UserDefaults { let d = UserDefaults(suiteName: n)!; d.removePersistentDomain(forName: n); return d }

/// «playlists/0/ritmo»: el número es el sitio en `original`; en otra biblioteca se busca el elemento con el mismo id.
func ruta(_ v: JV?, _ r: String, _ original: JV?) -> JV? {
    var x = v, o = original
    for k in r.split(separator: "/").map(String.init) {
        guard let i = Int(k) else { x = x?[k]; o = o?[k]; continue }
        let enOriginal = o?.lista.flatMap { i < $0.count ? $0[i] : nil }
        let id = enOriginal?["id"]?.texto ?? enOriginal?["browseId"]?.texto
        if let id { x = x?.lista?.first { ($0["id"]?.texto ?? $0["browseId"]?.texto) == id } }
        else { x = x?.lista.flatMap { i < $0.count ? $0[i] : nil } }
        o = enOriginal
    }
    return x
}

// MARK: Lo desconocido se conserva al guardar (dos vueltas)
let d = leer("campos-desconocidos.json")
let entrada = d["biblioteca"]!
let leida = try! LibraryFile.decode(entrada.datos())
let guardada = try! JV.leer(try! JSONEncoder().encode(leida))
comprobar(guardada.canon == entrada.canon, "guardar da lo mismo\n  sale:     \(guardada.canon)\n  entrada:  \(entrada.canon)")
let otraVez = try! JV.leer(try! JSONEncoder().encode(try! LibraryFile.decode(guardada.datos())))
comprobar(otraVez.canon == entrada.canon, "guardar dos veces da lo mismo")
// F-8 (revisión del bloque 3): los enteros de 64 bits que Double no guarda exactos salen tal cual.
comprobar(entrada["futuro"]?["i64"]?.canon == "9007199254740993", "se lee 9007199254740993 sin perder el último dígito")
comprobar(guardada["futuro"]?["i64"]?.canon == "9007199254740993" && guardada["futuro"]?["negativo"]?.canon == "-9007199254740993", "y se guarda igual (también negativo)")
comprobar(String(data: guardada.datos(), encoding: .utf8)?.contains("9007199254740993") == true, "escrito como número de 64 bits, no como ...992")
comprobar(try! JV.leer(Data(#"{"a":9007199254740992,"b":-9007199254740992,"c":9223372036854775807,"d":1.5,"e":3}"#.utf8)).canon == #"{"a":9007199254740992,"b":-9007199254740992,"c":9223372036854775807,"d":1.5,"e":3}"#, "los bordes: 2^53 y Int64.max")

// MARK: … y al sincronizar (A sube; B vacío baja, une, lo pone en la app y lo vuelve a exportar)
let rutas = d["rutas"]!.lista!.compactMap(\.texto).filter { !$0.hasPrefix("recents") }
let ajA = ajustes("musica-propia-A"), ajB = ajustes("musica-propia-B")
let marcadaA = SyncModel.marcar(nil, exportar(leida, ajA), t: 1_763_400_000_000, c: 1, d: "TJJTHK2B").lib
let nube = SyncModel.unir(marcadaA, nil, ahora: 1_763_400_000_000).lib
for r in rutas { comprobar(ruta(nube, r, entrada) != nil, "sube \(r)") }
comprobar(nube["futuro"]?["i64"]?.canon == "9007199254740993", "sube el entero de 64 bits exacto")
let vacia = LibraryFile(favorites: [], playlists: [], recents: [], folders: nil)
let marcadaB = SyncModel.marcar(nil, exportar(vacia, ajB), t: 1_763_400_001_000, c: 1, d: "WR85D13C").lib
let unida = SyncModel.unir(marcadaB, nube, ahora: 1_763_400_001_000).lib
let enB = adoptar(unida.datos(), ajB)
let exportB = exportar(enB, ajB)
for r in rutas { comprobar(ruta(exportB, r, entrada) != nil, "en B \(r)") }
comprobar(exportB["futuro"]?["i64"]?.canon == "9007199254740993" && exportB["futuro"]?["negativo"]?.canon == "-9007199254740993", "en B, el entero de 64 bits exacto")
let remarcada = SyncModel.marcar(unida, exportB, t: 1_763_400_002_000, c: 9, d: "WR85D13C").lib
comprobar(remarcada["deleted"] == nil, "B no deja bajas")
comprobar(SyncModel.mismoContenido(SyncModel.unir(remarcada, unida, ahora: 1_763_400_002_000).lib, unida), "B no cambia lo de A")

// MARK: Cómo se lee una canción propia (canciones-locales.json › lectura)
for c in leer("canciones-locales.json")["lectura"]!.lista! {
    let nombre = c["nombre"]!.texto!, ve = c["ve"]!
    let s = try! JSONDecoder().decode(Song.self, from: c["entrada"]!.datos())
    comprobar(s.isLocal == (ve["propia"] == .bool(true)), "\(nombre): propia")
    let dur: Int64? = { if case .num(let n)? = ve["dur"] { return Int64(n) }; return nil }()
    comprobar(s.local?.dur == dur, "\(nombre): dur \(String(describing: s.local?.dur))")
    comprobar(s.local?.album == ve["album"]?.texto, "\(nombre): álbum")
    comprobar(s.local?.fmt == ve["fmt"]?.texto, "\(nombre): formato")
    let otra = try! JV.leer(try! JSONEncoder().encode(s))
    comprobar(otra.canon == c["entrada"]!.canon, "\(nombre): al guardarla sale igual\n  sale:    \(otra.canon)\n  entrada: \(c["entrada"]!.canon)")
}

// MARK: «localSongs»: sólo las propias, sin repetir; y una playlist mezclada llega a otro dispositivo
let conRaras = #"{"favorites":[],"playlists":[],"localSongs":[{"id":"local:aaaa","title":"A","artist":""},{"id":"local:aaaa","title":"A2","artist":""},{"id":"yt1","title":"B","artist":""}]}"#
let lr = try! LibraryFile.decode(Data(conRaras.utf8))
comprobar(lr.localSongs?.map(\.id) == ["local:aaaa"], "localSongs sin repetidas ni de YouTube")
let propia = Song(id: "local:xj4bnp4pahh6uqkbidpf3lrcem", title: "Maqueta", artist: "Los Lunes", thumbnail: nil,
                  local: LocalInfo(dur: 215000, album: "Demos 2019", fmt: "flac"))
let yt = Song(id: "dQw4w9WgXcQ", title: "Never Gonna Give You Up", artist: "Rick Astley", thumbnail: nil)
let mezcla = LibraryFile(favorites: [propia], playlists: [Playlist(name: "Mezcla", songs: [yt, propia])], recents: [], folders: nil, localSongs: [propia])
let m1 = SyncModel.marcar(nil, exportar(mezcla, ajA), t: 1_763_400_000_000, c: 1, d: "TJJTHK2B").lib
let n1 = SyncModel.unir(m1, nil, ahora: 1_763_400_000_000).lib
let en2 = adoptar(SyncModel.unir(SyncModel.marcar(nil, exportar(vacia, ajB), t: 1_763_400_001_000, c: 1, d: "WR85D13C").lib, n1,
                                 ahora: 1_763_400_001_000).lib.datos(), ajB)
comprobar(en2.playlists.first?.songs.map(\.id) == [yt.id, propia.id], "la mezclada llega entera, en su orden")
comprobar(en2.playlists.first?.songs.last?.local?.fmt == "flac", "con su referencia")
comprobar(en2.localSongs?.first?.id == propia.id && en2.favorites.first?.id == propia.id, "y en Música propia y favoritos")

print(fallos == 0 ? "Música propia: \(total) comprobaciones, todo bien." : "Música propia: \(fallos) de \(total) fallan.")
exit(fallos == 0 ? 0 : 1)
