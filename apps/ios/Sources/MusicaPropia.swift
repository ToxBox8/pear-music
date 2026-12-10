import AVFoundation
import SwiftUI
import ImageIO
import UIKit
import UniformTypeIdentifiers

// MARK: - Música propia (bloque 3, 3-E; DECISIONS 110 y 111)
// Archivos de audio del usuario (mp3, m4a/aac, flac, wav; Ogg/Opus no: AVFoundation no los reproduce, diferencia aceptada
// en docs/ARCHITECTURE.md) que se COPIAN dentro de la app, en Application Support/musica/<huella>.<formato> (fuera de la
// copia de iCloud), con su carátula al lado (<huella>.jpg, 700 px). La app nunca borra nada fuera de ella: al acabar dice
// que se pueden borrar los originales. Igual que `LocalMusic` y ui/LocalMusicScreen.kt de Android.

/// Lo que se ve y se hace con la música propia en este dispositivo.
@MainActor
final class LocalMusic: ObservableObject {
    static let shared = LocalMusic()

    /// Los ids de las canciones propias cuyo archivo está en este dispositivo.
    @Published private(set) var aqui: Set<String> = []
    /// Mientras se añade: cuántas van de cuántas (la cápsula de arriba).
    @Published private(set) var progreso: (hechas: Int, total: Int)?
    /// Recién añadidas (para la llegada suave en «Música propia»; se gastan al pintarse).
    @Published var recienLlegadas: Set<String> = []
    /// Lo que llega por «Abrir con Jiyu Pulse» (o compartir): se añade en cuanto la app está a la vista.
    @Published var entrantes: [URL]?
    /// Abrir «Música propia» («Ver» del aviso del final): la Biblioteca la apila.
    @Published var abrirPantalla = false

    nonisolated static var dir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("musica", isDirectory: true)
    }

    private init() {
        var d = Self.dir
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        // Fuera de la copia de iCloud: son archivos grandes y el usuario ya tiene el original.
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? d.setResourceValues(v)
        // Una copia cortada (la app se cerró a mitad) no vale para nada.
        for f in (try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: nil)) ?? [] where f.lastPathComponent.hasPrefix(".tmp-") {
            try? FileManager.default.removeItem(at: f)
        }
        refrescar()
    }

    func refrescar() {
        let fs = (try? FileManager.default.contentsOfDirectory(at: Self.dir, includingPropertiesForKeys: nil)) ?? []
        let formatos = Set(MusicaPropiaModel.formatos.values)
        aqui = Set(fs.filter { !$0.lastPathComponent.hasPrefix(".") && formatos.contains($0.pathExtension) }
            .map { Song.prefijoLocal + $0.deletingPathExtension().lastPathComponent })
    }

    func estaAqui(_ id: String) -> Bool { aqui.contains(id) }

    private nonisolated static func huella(_ id: String) -> String? {
        guard id.hasPrefix(Song.prefijoLocal) else { return nil }
        let h = String(id.dropFirst(Song.prefijoLocal.count))
        return MusicaPropiaModel.esHuella(h) ? h : nil
    }
    /// El archivo de audio de `id` en este dispositivo, o nil.
    nonisolated static func archivo(_ id: String) -> URL? {
        guard let h = huella(id) else { return nil }
        return Set(MusicaPropiaModel.formatos.values).map { dir.appendingPathComponent("\(h).\($0)") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }
    /// La carátula de sus etiquetas (sólo en este dispositivo), o nil.
    nonisolated static func caratula(_ id: String) -> URL? {
        guard let h = huella(id) else { return nil }
        let u = dir.appendingPathComponent("\(h).jpg")
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }
    /// Lo que ocupa la música propia en este dispositivo (audio y carátulas).
    func ocupado() -> Int64 {
        let fs = (try? FileManager.default.contentsOfDirectory(at: Self.dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return fs.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }
    /// «Borrar el archivo de este dispositivo»: la canción se queda en la biblioteca («No está en este dispositivo»).
    func borrarArchivo(_ id: String) {
        if let a = Self.archivo(id) { try? FileManager.default.removeItem(at: a) }
        if let c = Self.caratula(id) { try? FileManager.default.removeItem(at: c) }
        refrescar()
    }
    /// Ajustes › Descargas › «Borrar la música propia de este dispositivo».
    func borrarTodo() {
        for f in (try? FileManager.default.contentsOfDirectory(at: Self.dir, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: f)
        }
        refrescar()
    }
    func libre() -> Int64 {
        let v = try? Self.dir.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return v?.volumeAvailableCapacityForImportantUsage ?? Int64.max
    }

    // MARK: Añadir

    /// Por qué no se ha podido añadir un archivo. Mismos textos que Android; Ogg/Opus en iOS: «formato».
    enum Problema: Error {
        case protegido, formato, danado, sinEspacio
        var motivo: String {
            switch self {
            case .protegido: return L("Está protegido con DRM y no se puede escuchar fuera de su tienda.")
            case .formato: return L("Este formato no se puede escuchar en este dispositivo.")
            case .danado: return L("El archivo está dañado o no se puede leer.")
            case .sinEspacio: return L("No queda espacio en el dispositivo.")
            }
        }
    }
    struct Resumen { var nuevas: [Song] = []; var yaEstaban = 0; var fallos: [(String, Problema)] = [] }

    /// Una sola tanda a la vez (fallo 1 del 3-E bis): se reserva al principio, antes de mirar el espacio.
    private var enMarcha = false
    func reservarTanda() -> Bool { if enMarcha { return false }; enMarcha = true; return true }
    func soltarTanda() { enMarcha = false }

    /// Añade `urls` (del selector o de «Abrir con»): primero mira si cabe (con margen) y, si no, avisa y no empieza;
    /// después copia, lee y apunta en la biblioteca, con la cápsula de progreso, y al acabar dice cómo ha ido.
    func anadir(_ urls: [URL], library: Library) {
        guard !urls.isEmpty, reservarTanda() else { return }
        Task {
            defer { soltarTanda() }
            let tamanos: [Int64?] = urls.map { u in
                let acceso = u.startAccessingSecurityScopedResource()
                defer { if acceso { u.stopAccessingSecurityScopedResource() } }
                return (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init)
            }
            let libre = libre()
            if !MusicaPropiaModel.cabe(tamanos, libre: libre) {
                AppAlert.show(L("No hay espacio suficiente"),
                              message: L("Para añadir lo que has elegido hacen falta unos {0} libres y quedan {1}. Libera espacio y vuelve a intentarlo.",
                                         Self.tamano(MusicaPropiaModel.necesario(tamanos)), Self.tamano(libre)))
                return
            }
            let conocidas = Dictionary(library.localSongs.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let r = await copiar(urls, conocidas: conocidas)
            refrescar()
            if !r.nuevas.isEmpty {
                recienLlegadas = Set(r.nuevas.map(\.id))
                library.addLocalSongs(r.nuevas)
            }
            Self.avisar(r) { [weak self] in self?.abrirPantalla = true }
        }
    }

    private func copiar(_ urls: [URL], conocidas: [String: Song]) async -> Resumen {
        var r = Resumen()
        var vistas = Set<String>()
        progreso = (0, urls.count)
        defer { progreso = nil }
        for (i, u) in urls.enumerated() {
            defer {
                progreso = (i + 1, urls.count)
                // Lo que llega por «Abrir con» es una copia en Documents/Inbox: ya está dentro, se quita.
                if u.path.contains("/Documents/Inbox/") { try? FileManager.default.removeItem(at: u) }
            }
            let nombre = u.lastPathComponent.isEmpty ? L("Archivo sin nombre") : u.lastPathComponent
            let tmp = Self.dir.appendingPathComponent(".tmp-" + UUID().uuidString)
            do {
                if MusicaPropiaModel.protegidoPorNombre(nombre) { throw Problema.protegido }
                let tipo = (try? u.resourceValues(forKeys: [.contentTypeKey]).contentType)?.identifier
                guard let fmt = MusicaPropiaModel.formatoDe(nombre: nombre, tipo: tipo) else { throw Problema.formato }
                let id: String
                do {
                    id = try await Task.detached(priority: .userInitiated) {
                        let acceso = u.startAccessingSecurityScopedResource()
                        defer { if acceso { u.stopAccessingSecurityScopedResource() } }
                        return try MusicaPropiaModel.copiarConHuella(u, a: tmp)
                    }.value
                } catch {
                    throw libre() < 1024 * 1024 ? Problema.sinEspacio : Problema.danado
                }
                let ya = Self.archivo(id)
                if vistas.contains(id) || (ya != nil && conocidas[id] != nil) {
                    // El mismo archivo dos veces, o uno que ya está aquí y en la biblioteca: no se duplica.
                    try? FileManager.default.removeItem(at: tmp)
                    r.yaEstaban += 1
                    continue
                }
                let et: Etiquetas
                if let ya {
                    // El archivo sigue aquí pero la canción se quitó de la biblioteca: se vuelve a poner con él.
                    try? FileManager.default.removeItem(at: tmp)
                    et = try await Self.leer(ya)
                } else {
                    // AVAsset decide por la extensión: el temporal se lee ya con su nombre definitivo.
                    let destino = Self.dir.appendingPathComponent("\(id.dropFirst(Song.prefijoLocal.count)).\(fmt)")
                    try FileManager.default.moveItem(at: tmp, to: destino)
                    do { et = try await Self.leer(destino) } catch { try? FileManager.default.removeItem(at: destino); throw error }
                    if let c = et.caratula {
                        // Reducir y guardar la carátula, fuera del hilo principal (DECISIONS 124).
                        let jpg = Self.dir.appendingPathComponent("\(id.dropFirst(Song.prefijoLocal.count)).jpg")
                        await Task.detached(priority: .userInitiated) { Self.guardarCaratula(c, en: jpg) }.value
                    }
                }
                vistas.insert(id)
                let sinExt = (nombre as NSString).deletingPathExtension
                // Si ya estaba la referencia (llega de otro dispositivo), se queda la suya: es la misma canción.
                r.nuevas.append(conocidas[id] ?? Song(
                    id: id,
                    title: MusicaPropiaModel.limpiar(et.titulo) ?? MusicaPropiaModel.limpiar(sinExt) ?? L("Sin título"),
                    artist: MusicaPropiaModel.limpiar(et.artista) ?? "",
                    thumbnail: nil,
                    local: LocalInfo(dur: et.durMs.flatMap { $0 > 0 ? $0 : nil }, album: MusicaPropiaModel.limpiar(et.album), fmt: fmt)))
            } catch let p as Problema {
                try? FileManager.default.removeItem(at: tmp)
                r.fallos.append((nombre, p))
            } catch {
                try? FileManager.default.removeItem(at: tmp)
                r.fallos.append((nombre, .danado))
                Logs.w("LocalMusic", "no se pudo añadir un archivo: \(type(of: error))") // sin nombres
            }
        }
        return r
    }

    struct Etiquetas { var titulo: String?, artista: String?, album: String?, durMs: Int64?, caratula: Data? }

    /// AVAsset: si se puede escuchar (y si lleva DRM) y las etiquetas comunes. Como `LectorAndroid`.
    private static func leer(_ u: URL) async throws -> Etiquetas {
        let a = AVURLAsset(url: u)
        guard let (playable, protegido, dur, meta) = try? await a.load(.isPlayable, .hasProtectedContent, .duration, .commonMetadata) else {
            throw Problema.danado
        }
        if protegido { throw Problema.protegido }
        if !playable { throw Problema.formato }
        func texto(_ k: AVMetadataKey) async -> String? {
            guard let item = AVMetadataItem.metadataItems(from: meta, withKey: k, keySpace: .common).first else { return nil }
            return try? await item.load(.stringValue)
        }
        var caratula: Data?
        if let item = AVMetadataItem.metadataItems(from: meta, withKey: AVMetadataKey.commonKeyArtwork, keySpace: .common).first {
            caratula = try? await item.load(.dataValue)
        }
        let s = dur.seconds
        return Etiquetas(titulo: await texto(.commonKeyTitle), artista: await texto(.commonKeyArtist), album: await texto(.commonKeyAlbumName),
                         durMs: s.isFinite && s > 0 ? Int64(s * 1000) : nil, caratula: caratula)
    }

    /// La carátula de las etiquetas, a JPEG de 700 px como mucho (como las portadas de las playlists).
    nonisolated static func guardarCaratula(_ datos: Data, en destino: URL, maximo: Int = 700) {
        guard let img = miniatura(datos, maximo: maximo) else { return }
        try? UIImage(cgImage: img).jpegData(compressionQuality: 0.85)?.write(to: destino, options: .atomic)
    }

    /// La carátula reducida a `maximo` px SIN decodificar la imagen entera (F-10 de la revisión del bloque 3): ImageIO baja
    /// el tamaño al leer, así que una carátula incrustada de 8000×8000 (~256 MB de bitmap) no tumba la app por memoria.
    /// Respeta la orientación EXIF. nil si no se puede leer.
    nonisolated static func miniatura(_ datos: Data, maximo: Int) -> CGImage? {
        guard let fuente = CGImageSourceCreateWithData(datos as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(fuente, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maximo,
        ] as CFDictionary)
    }

    /// Sólo el simulador de la CI (escenario `ui_caratula_enorme`, F-10): fabrica un PNG de 8000×8000 (gris, 64 MB en
    /// memoria un momento, pocos KB en el archivo), lo reduce con `miniatura` y dice qué ha salido («OK 700×700 from 8000×8000…»).
    nonisolated static func pruebaCaratulaEnorme() -> String {
        let lado = 8000
        let png: Data? = autoreleasepool {
            guard let ctx = CGContext(data: nil, width: lado, height: lado, bitsPerComponent: 8, bytesPerRow: lado,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
            ctx.setFillColor(gray: 0.6, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: lado, height: lado))
            ctx.setFillColor(gray: 0.2, alpha: 1); ctx.fill(CGRect(x: 1000, y: 1000, width: 3000, height: 3000))
            guard let img = ctx.makeImage() else { return nil }
            let datos = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(datos, UTType.png.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(dest, img, nil)
            return CGImageDestinationFinalize(dest) ? datos as Data : nil
        }
        guard let png else { return "FAIL could not build the test cover" } // i18n: no
        guard let mini = miniatura(png, maximo: 700) else { return "FAIL thumbnail is nil (PNG \(png.count) bytes)" } // i18n: no
        let ok = max(mini.width, mini.height) <= 700 && max(mini.width, mini.height) >= 600
        return "\(ok ? "OK" : "FAIL") \(mini.width)×\(mini.height) from \(lado)×\(lado) (PNG \(png.count) bytes)" // i18n: no
    }

    /// Tamaño legible («120 MB»), como `tamanoLegible` de Android.
    static func tamano(_ bytes: Int64) -> String {
        let mb = Double(bytes) / (1024 * 1024)
        if mb >= 1024 { return L("{0} GB", String(format: "%.1f", mb / 1024).replacingOccurrences(of: ".", with: ",")) }
        return L("{0} MB", String(max(1, Int(mb.rounded()))))
    }

    /// El aviso del final: lo añadido, lo que ya estaba y lo que no se ha podido, con su motivo. Igual que `resumenDe`.
    static func avisar(_ r: Resumen, ver: @escaping () -> Void) {
        var fallos = r.fallos.prefix(4).map { L("«{0}»: {1}", $0.0, $0.1.motivo) }.joined(separator: "\n")
        if r.fallos.count > 4 { fallos += "\n" + L("Y {0} más.", r.fallos.count - 4) }
        let ya = r.yaEstaban == 0 ? "" : r.yaEstaban == 1 ? L("Una ya la tenías: no se ha duplicado.") : L("{0} ya las tenías: no se han duplicado.", r.yaEstaban)
        if !r.nuevas.isEmpty {
            let m = [r.nuevas.count == 1 ? L("Está en Tu música › Música propia. Si quieres, puedes borrar el original para ahorrar espacio.")
                     : L("Están en Tu música › Música propia. Si quieres, puedes borrar los originales para ahorrar espacio."),
                     ya, r.fallos.isEmpty ? "" : L("No se han podido añadir:") + "\n" + fallos].filter { !$0.isEmpty }.joined(separator: "\n\n")
            AppAlert.opciones(r.nuevas.count == 1 ? L("Canción añadida") : L("{0} canciones añadidas", r.nuevas.count), message: m,
                              [(L("Ver"), .default, ver), (L("Vale"), .cancel, {})])
        } else if r.fallos.isEmpty {
            AppAlert.opciones(r.yaEstaban == 1 ? L("Ya la tenías") : L("Ya las tenías"),
                              message: r.yaEstaban == 1 ? L("Es el mismo archivo que ya está en Música propia. No se ha duplicado.")
                                : L("Son los mismos archivos que ya están en Música propia. No se ha duplicado nada."),
                              [(L("Ver"), .default, ver), (L("Vale"), .cancel, {})])
        } else {
            AppAlert.show(r.fallos.count == 1 ? L("No se ha podido añadir") : L("No se han podido añadir"),
                          message: [fallos, ya].filter { !$0.isEmpty }.joined(separator: "\n\n"))
        }
    }

    /// La línea de debajo del título de una propia: el artista (o «Artista desconocido») y el formato; si no está aquí,
    /// «No está en este dispositivo»; si es Ogg/Opus de un Android, «No se puede escuchar en iPhone».
    static func linea(_ s: Song, aqui: Bool) -> String {
        if let f = s.local?.fmt, MusicaPropiaModel.noSeEscuchan.contains(f) { return L("No se puede escuchar en iPhone") }
        if !aqui { return L("No está en este dispositivo") }
        return [s.artist.isEmpty ? L("Artista desconocido") : s.artist, s.local?.fmt?.uppercased()].compactMap { $0 }.joined(separator: " · ")
    }

    /// Tocar una propia que no está aquí: no se reproduce; se ofrece buscarla en YouTube o añadir su archivo (si es el
    /// mismo, la huella coincide y se enciende sola en todas tus playlists). Igual que `AppState.noEstaAqui`.
    static func noEstaAqui(_ s: Song, elegir: @escaping () -> Void) {
        AppAlert.opciones(L("No está en este dispositivo"),
                          message: L("«{0}» es un archivo de otro de tus dispositivos. Puedes buscarla en YouTube o añadir aquí el mismo archivo.", s.title), [
            (L("Buscar en YouTube"), .default, { Navegar.shared.buscar = [s.title, s.artist].filter { !$0.isEmpty }.joined(separator: " ") }),
            (L("Añadir el archivo…"), .default, elegir),
            (L("Cancelar"), .cancel, {}),
        ])
    }
}

/// Para ir a otra parte de la app desde un aviso: buscar en YouTube (Inicio o la pestaña Buscar) o abrir «Música propia».
@MainActor
final class Navegar: ObservableObject {
    static let shared = Navegar()
    /// Lo que hay que buscar: la raíz cambia de pestaña e Inicio (o Buscar) lo escribe en su buscador.
    @Published var buscar: String?
}

extension Library {
    /// Las nuevas van arriba de «Música propia», en el orden elegido; las que ya estaban no se duplican.
    func addLocalSongs(_ songs: [Song]) {
        var vistas = Set(localSongs.map(\.id))
        let nuevas = songs.filter { $0.isLocal && vistas.insert($0.id).inserted }
        guard !nuevas.isEmpty else { return }
        localSongs = nuevas + localSongs
    }
    /// «Quitar de la biblioteca»: de «Música propia», de todas las playlists, de favoritos y de recientes (en todos tus
    /// dispositivos, con sus bajas), y su archivo de este dispositivo.
    func removeLocalSong(_ id: String) {
        localSongs.removeAll { $0.id == id }
        favorites.removeAll { $0.id == id }
        quitarDeRecientes(id)
        for i in playlists.indices where playlists[i].songs.contains(where: { $0.id == id }) { playlists[i].songs.removeAll { $0.id == id } }
        LocalMusic.shared.borrarArchivo(id)
    }
    /// La referencia completa de una propia (con su formato y duración), si está en la biblioteca.
    func localSong(_ id: String) -> Song? { localSongs.first { $0.id == id } }
}

extension AppAlert {
    /// Un aviso con varios botones (el de cancelar, aparte).
    static func opciones(_ title: String, message: String?, _ botones: [(String, UIAlertAction.Style, () -> Void)]) {
        Task { @MainActor in
            guard let top = topController() else { return }
            let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
            for (t, s, a) in botones { alert.addAction(UIAlertAction(title: t, style: s) { _ in a() }) }
            alert.view.tintColor = .label
            top.present(alert, animated: true)
        }
    }
}

// MARK: Elegir archivos

/// Los tipos de audio que deja elegir el selector de Archivos (varios a la vez: en iOS se toca «Seleccionar»).
let tiposAudio: [UTType] = [.audio, .mp3, .mpeg4Audio, UTType("org.xiph.flac"), .wav].compactMap { $0 }

/// El selector de Archivos para la música propia, colgado de cualquier vista: `mostrar` lo abre. Sin permisos.
struct ElegirMusica: ViewModifier {
    @Binding var mostrar: Bool
    var despues: ([URL]) -> Void = { _ in }
    @EnvironmentObject var library: Library
    func body(content: Content) -> some View {
        content.fileImporter(isPresented: $mostrar, allowedContentTypes: tiposAudio, allowsMultipleSelection: true) { r in
            guard case .success(let urls) = r else { return }
            LocalMusic.shared.anadir(urls, library: library)
            despues(urls)
        }
    }
}
extension View {
    func elegirMusica(_ mostrar: Binding<Bool>, despues: @escaping ([URL]) -> Void = { _ in }) -> some View {
        modifier(ElegirMusica(mostrar: mostrar, despues: despues))
    }
}

/// La cápsula de arriba mientras se añade («Añadiendo 3 de 10…»), como la de la sincronización.
struct AvisoMusicaPropia: View {
    @ObservedObject private var musica = LocalMusic.shared
    var body: some View {
        Group {
            if let p = musica.progreso {
                HStack(spacing: 10) {
                    Image(systemName: "music.note.house").font(.subheadline).foregroundStyle(.secondary)
                    Text(p.total == 1 ? L("Añadiendo tu canción…") : L("Añadiendo {0} de {1}…", min(p.hechas + 1, p.total), p.total))
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.thickMaterial, in: Capsule())
                .padding(.top, 8)
                .transition(.opacity)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("avisoMusicaPropia")
            }
        }
        .animation(.uiEaseOut(0.25), value: musica.progreso?.total)
    }
}

/// La portada de «Música propia»: el degradado de una paleta de playlist con el móvil encima (como Descargadas).
struct LocalMusicCover: View {
    let size: CGFloat
    var body: some View {
        ZStack {
            PlaylistStyle.gradient(5)
            Image(systemName: "iphone").font(.system(size: size * 0.34, weight: .semibold)).foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
