#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation

/// Música propia (3-E; DECISIONS 110), las reglas sin interfaz: la huella de un archivo (su id), qué formatos se aceptan
/// en el iPhone, cómo se limpian las etiquetas y si cabe lo elegido. Foundation y CryptoKit: se prueba en Linux con
/// swift-crypto (`tools/spec/swift`, objetivo `CuentaApp`, con shared/library/canciones-locales.json). Igual que
/// `LocalMusic` de Android (data/LocalMusic.kt), salvo Ogg/Opus, que AVFoundation no reproduce (docs/ARCHITECTURE.md).
enum MusicaPropiaModel {
    /// Los formatos que se aceptan en iOS: extensión → formato guardado en `local.fmt`. Sin `ogg`/`oga`/`opus`.
    static let formatos = [
        "mp3": "mp3", "m4a": "m4a", "mp4": "m4a", "aac": "aac", "flac": "flac", "wav": "wav", "wave": "wav",
    ]
    /// Los que existen en library.json pero este dispositivo no puede escuchar (llegan de un Android).
    static let noSeEscuchan: Set<String> = ["ogg", "opus"]
    private static let porTipo = [
        "public.mp3": "mp3", "public.mpeg-4-audio": "m4a", "com.apple.m4a-audio": "m4a", "public.aac-audio": "aac",
        "org.xiph.flac": "flac", "com.microsoft.waveform-audio": "wav",
    ]
    /// Con DRM casi seguro: la tienda de iTunes antigua y los audiolibros de Audible.
    static let protegidos: Set<String> = ["m4p", "aa", "aax", "aaxc"]
    /// Margen de espacio: lo elegido + un 10 % (al menos 50 MB) tiene que quedar libre.
    static let margenMin: Int64 = 50 * 1024 * 1024

    // MARK: Huella

    private static let alfabeto = Array("abcdefghijklmnopqrstuvwxyz234567")
    /// base32 (RFC 4648) en minúsculas y sin «=».
    static func base32(_ bytes: Data) -> String {
        var out = "", valor = 0, bits = 0
        for b in bytes {
            valor = (valor << 8) | Int(b); bits += 8
            while bits >= 5 { out.append(alfabeto[(valor >> (bits - 5)) & 31]); bits -= 5 }
            valor &= (1 << bits) - 1
        }
        if bits > 0 { out.append(alfabeto[(valor << (5 - bits)) & 31]) }
        return out
    }
    /// El id de un archivo: `local:` + base32 de los 16 primeros bytes de su SHA-256.
    static func huella(sha256: Data) -> String { Song.prefijoLocal + base32(sha256.prefix(16)) }
    static func huella(de datos: Data) -> String { huella(sha256: Data(SHA256.hash(data: datos))) }
    /// La huella sin el prefijo tiene que ser esto (para no abrir rutas raras con un id que llega de fuera).
    static func esHuella(_ h: String) -> Bool { h.range(of: "^[a-z2-7]{26}\\z", options: .regularExpression) != nil }

    /// Copia `origen` a `destino` mientras calcula el SHA-256, por trozos (nunca el archivo entero en memoria).
    static func copiarConHuella(_ origen: URL, a destino: URL) throws -> String {
        guard let entrada = InputStream(url: origen), let salida = OutputStream(url: destino, append: false) else {
            throw CocoaError(.fileReadUnknown)
        }
        entrada.open(); salida.open()
        defer { entrada.close(); salida.close() }
        var h = SHA256()
        var buf = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let n = entrada.read(&buf, maxLength: buf.count)
            if n < 0 { throw entrada.streamError ?? CocoaError(.fileReadUnknown) }
            if n == 0 { break }
            h.update(data: Data(buf[0..<n]))
            var escrito = 0
            while escrito < n {
                let m = buf[escrito..<n].withUnsafeBufferPointer { salida.write($0.baseAddress!, maxLength: n - escrito) }
                if m <= 0 { throw salida.streamError ?? CocoaError(.fileWriteOutOfSpace) }
                escrito += m
            }
        }
        return huella(sha256: Data(h.finalize()))
    }

    // MARK: Etiquetas y formato

    /// Título, artista o álbum de una etiqueta: sin caracteres de control ni espacios a los lados, 200 como mucho.
    static func limpiar(_ texto: String?) -> String? {
        guard let texto else { return nil }
        var u = String.UnicodeScalarView()
        u.append(contentsOf: texto.unicodeScalars.filter { $0.properties.generalCategory != .control })
        let t = String(String(u).trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        return t.isEmpty ? nil : t
    }
    /// El formato de un archivo por su nombre o, si no, por su tipo (UTI). nil = no es uno de los que se aceptan aquí.
    static func formatoDe(nombre: String?, tipo: String?) -> String? {
        if let ext = nombre.map({ ($0 as NSString).pathExtension.lowercased() }), let f = formatos[ext] { return f }
        return tipo.flatMap { porTipo[$0] }
    }
    static func extension_(_ nombre: String?) -> String { nombre.map { ($0 as NSString).pathExtension.lowercased() } ?? "" }
    static func protegidoPorNombre(_ nombre: String?) -> Bool { protegidos.contains(extension_(nombre)) }
    /// Ogg u Opus (de un Android, o elegido aquí): se reconoce pero este dispositivo no lo escucha.
    static func esDeOtroDispositivo(_ nombre: String?) -> Bool { ["ogg", "oga", "opus"].contains(extension_(nombre)) }

    /// ¿Cabe lo elegido? Con `libre` bytes libres, hace falta lo que ocupa + un 10 % (al menos `margenMin`).
    static func cabe(_ tamanos: [Int64?], libre: Int64) -> Bool {
        let total = tamanos.reduce(Int64(0)) { $0 + ($1 ?? 0) }
        return total + Swift.max(total / 10, margenMin) <= libre
    }
    static func necesario(_ tamanos: [Int64?]) -> Int64 {
        let total = tamanos.reduce(Int64(0)) { $0 + ($1 ?? 0) }
        return total + Swift.max(total / 10, margenMin)
    }

    /// Qué se puede escuchar aquí: las de YouTube siempre; las propias, si está su archivo. Igual que `LocalPlayable`.
    static func sePuede(_ s: Song, aqui: Set<String>) -> Bool { !s.isLocal || aqui.contains(s.id) }
    static func filtrar(_ songs: [Song], aqui: Set<String>) -> [Song] { songs.filter { sePuede($0, aqui: aqui) } }
}
