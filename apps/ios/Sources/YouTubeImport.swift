import Foundation

/// Importar desde YouTube Music por enlace (3-E bis, cambio 3; DECISIONS 111): una playlist o un álbum público u oculto,
/// sin iniciar sesión. Las canciones ya son de YouTube, así que llegan exactas: no hay que emparejar nada.
///
/// Enlaces que valen (de la app de YouTube Music, de YouTube o de la web):
/// - `music.youtube.com/playlist?list=PL…` (o `RDCLAK5uy_…`, las de YouTube Music; `VL…` también) → playlist;
/// - `…?list=OLAK5uy_…` → el álbum (su página `MPREb_…` se saca de la cola pública);
/// - `music.youtube.com/browse/MPREb_…` → el álbum.
/// Las listas privadas («Me gusta» `LL`, «Ver más tarde» `WL`) y las mezclas automáticas (`RD…`) no se pueden leer.
/// Leer el enlace es sólo Foundation (casos de `ImportarYPortadaTest` de Android en scripts/test-linux.sh); traerla, en
/// Client.swift (`YouTubeImport.traer`). Igual que `YouTubeImport` de Android.
enum YouTubeImport {
    enum Enlace: Equatable {
        case lista(String)
        case album(String)
        /// Álbum por su lista `OLAK5uy_…`.
        case listaDeAlbum(String)
    }

    struct NoSePuede: Error, LocalizedError {
        let mensaje: String
        var errorDescription: String? { mensaje }
    }

    private static func primero(_ re: String, _ t: String) -> String? {
        guard let r = try? NSRegularExpression(pattern: re),
              let m = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), m.numberOfRanges > 1,
              let g = Range(m.range(at: 1), in: t) else { return nil }
        return String(t[g])
    }

    /// Lo que es un enlace (o un id suelto), o nil si no es de YouTube. Lanza `NoSePuede` con las privadas y las mezclas.
    static func leer(_ texto: String) throws -> Enlace? {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let id = primero("[?&]list=([A-Za-z0-9_-]+)", t)
                ?? primero("/browse/((?:MPREb_|VL)[A-Za-z0-9_-]+)", t)
                ?? primero("^(?:VL)?((?:PL|OLAK5uy_|RDCLAK5uy_|MPREb_)[A-Za-z0-9_-]+)$", t) else { return nil }
        let limpio = id.hasPrefix("VL") ? String(id.dropFirst(2)) : id
        if limpio.hasPrefix("MPREb_") { return .album(limpio) }
        if limpio.hasPrefix("OLAK5uy_") { return .listaDeAlbum(limpio) }
        if ["LL", "WL", "LM"].contains(limpio) {
            throw NoSePuede(mensaje: L("Esa lista es privada: sólo se puede ver con tu cuenta. Hazla pública u oculta y copia el enlace otra vez."))
        }
        if limpio.hasPrefix("RD") && !limpio.hasPrefix("RDCLAK5uy_") {
            throw NoSePuede(mensaje: L("Es una mezcla automática y cambia cada vez. Guarda las canciones en una playlist tuya y copia su enlace."))
        }
        return .lista(limpio)
    }

    static func esDeYouTube(_ texto: String) -> Bool {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        return texto.contains("youtube.com") || texto.contains("youtu.be")
            || t.range(of: "^(?:VL)?(?:PL|OLAK5uy_|RDCLAK5uy_|MPREb_)[A-Za-z0-9_-]+$", options: .regularExpression) != nil
    }

    struct Leida { let nombre: String; let canciones: [Song]; let portada: URL?; let album: AlbumInfo? }
}
