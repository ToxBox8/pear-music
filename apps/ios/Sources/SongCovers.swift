import PhotosUI
import SwiftUI
import UIKit

/// Portada propia de una canción (3-E bis, cambio 4; DECISIONS 111): para TODAS las canciones (de YouTube y propias),
/// elegida con `PhotosPicker` (iOS 16, sin pedir permiso de fotos) y guardada **sólo en este dispositivo**, en
/// Application Support/portadas-canciones/<id>.jpg, reducida a 700 px como las portadas de las playlists. No va en
/// library.json ni en la sincronización (la app lo dice en una línea). Manda sobre la carátula de YouTube y la de las
/// etiquetas (`Song.thumb`). Igual que `SongCovers` de Android.
@MainActor
final class SongCovers: ObservableObject {
    static let shared = SongCovers()
    /// Sube al cambiar una portada: las vistas que la observan vuelven a pintar la carátula.
    @Published private(set) var version = 0
    /// La canción cuya portada se quiere elegir: lo recoge el selector de la raíz de la app.
    @Published var pedir: Song?

    nonisolated static var dir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("portadas-canciones", isDirectory: true)
    }
    static let lado: CGFloat = 700

    nonisolated static func archivo(_ id: String) -> URL? {
        guard id.range(of: "^[A-Za-z0-9_:-]{1,64}\\z", options: .regularExpression) != nil else { return nil }
        return dir.appendingPathComponent(id.replacingOccurrences(of: ":", with: "_") + ".jpg")
    }
    nonisolated static func tiene(_ id: String) -> Bool { archivo(id).map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
    /// La dirección de la portada propia (con su fecha, para que la caché de imágenes no enseñe la vieja), o nil.
    nonisolated static func url(_ id: String) -> URL? {
        guard let f = archivo(id), let fecha = try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { return nil }
        var c = URLComponents(url: f, resolvingAgainstBaseURL: false)
        c?.queryItems = [URLQueryItem(name: "v", value: String(Int(fecha.timeIntervalSince1970 * 1000)))]
        return c?.url ?? f
    }

    /// Guarda la foto como portada de `id`, a 700 px como mucho (JPEG 85). false si no se puede leer.
    func poner(_ id: String, _ datos: Data) -> Bool {
        guard let destino = Self.archivo(id), let img = UIImage(data: datos), img.size.width > 0 else { return false }
        try? FileManager.default.createDirectory(at: Self.dir, withIntermediateDirectories: true)
        let escala = min(1, Self.lado / max(img.size.width, img.size.height))
        let tam = CGSize(width: max(1, (img.size.width * escala).rounded()), height: max(1, (img.size.height * escala).rounded()))
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let out = UIGraphicsImageRenderer(size: tam, format: f).image { _ in img.draw(in: CGRect(origin: .zero, size: tam)) }
        guard let jpeg = out.jpegData(compressionQuality: 0.85), (try? jpeg.write(to: destino, options: .atomic)) != nil else { return false }
        version += 1
        return true
    }
    func quitar(_ id: String) {
        if let f = Self.archivo(id) { try? FileManager.default.removeItem(at: f) }
        version += 1
    }
    /// Ajustes › Tus datos › Borrar todo.
    func borrarTodo() { try? FileManager.default.removeItem(at: Self.dir); version += 1 }

    /// «Cambiar portada» (menú de canción): elegir una foto o quitar la que hay. Igual que `AppState.portadaDe`.
    func preguntar(_ song: Song) {
        var botones: [(String, UIAlertAction.Style, () -> Void)] = [(L("Elegir una foto"), .default, { [weak self] in self?.pedir = song })]
        if Self.tiene(song.id) { botones.append((L("Quitar portada"), .destructive, { [weak self] in self?.quitar(song.id) })) }
        botones.append((L("Cancelar"), .cancel, {}))
        AppAlert.opciones(L("Portada de «{0}»", song.title), message: L("Sólo se guarda en este dispositivo: no se sincroniza."), botones)
    }
}

/// El selector de fotos para la portada pedida con `SongCovers.preguntar` (en la raíz de la app).
struct ElegirPortadaCancion: ViewModifier {
    @ObservedObject private var covers = SongCovers.shared
    @State private var item: PhotosPickerItem?
    @State private var para: Song?
    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: Binding(get: { covers.pedir != nil }, set: { if !$0 { para = covers.pedir; covers.pedir = nil } }),
                          selection: $item, matching: .images)
            .onChange(of: covers.pedir?.id) { _ in if let s = covers.pedir { para = s } }
            .onChange(of: item) { nuevo in
                guard let nuevo, let s = para else { return }
                item = nil
                Task {
                    let datos = try? await nuevo.loadTransferable(type: Data.self)
                    if datos.map({ SongCovers.shared.poner(s.id, $0) }) != true {
                        AppAlert.show(L("No se ha podido usar esa foto"), message: L("Prueba con otra imagen (JPEG, PNG o WebP)."))
                    }
                }
            }
    }
}
