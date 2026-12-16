import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Copia automática de la biblioteca: una vez al día (al abrir o salir de la app), `library.json` se copia a una
/// carpeta que elige la persona (iCloud Drive, Google Drive…) como `JiyuPulse-copia-AAAA-MM-DD.json`, y se dejan las
/// 7 últimas. Mismo archivo que «Exportar copia» y mismas reglas que `AutoBackup` en Android.
@MainActor
final class AutoBackup: ObservableObject {
    static let shared = AutoBackup()
    static let prefix = "JiyuPulse-copia-"
    /// Prefijo de antes del cambio de nombre (Pear Music → Jiyu Pulse): se sigue reconociendo para limpiar las copias viejas.
    static let oldPrefix = "PearMusic-copia-"
    static let keep = 7

    @Published private(set) var folderName: String?
    @Published private(set) var lastDay: String? = UserDefaults.standard.string(forKey: "backupLast")
    @Published private(set) var error: String?

    private var bookmark: Data? = UserDefaults.standard.data(forKey: "backupBookmark")
    var enabled: Bool { bookmark != nil }

    private init() { folderName = UserDefaults.standard.string(forKey: "backupFolderName") }

    static func fileName(_ day: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return "\(prefix)\(f.string(from: day)).json"
    }

    /// Las copias que sobran (las más antiguas) de `names`, dejando `keep`. Cuentan los dos prefijos y se ordena por
    /// fecha (no por nombre, que mezclaría `JiyuPulse-` con `PearMusic-`); a igual fecha va primero la de nombre nuevo.
    static func toPrune(_ names: [String], keep: Int = keep) -> [String] {
        func day(_ n: String) -> String { String(n.dropFirst(n.hasPrefix(prefix) ? prefix.count : oldPrefix.count).dropLast(5)) }
        func key(_ n: String) -> (String, Int) { (day(n), n.hasPrefix(prefix) ? 1 : 0) }
        let mine = names.filter { ($0.hasPrefix(prefix) || $0.hasPrefix(oldPrefix)) && $0.hasSuffix(".json") }
        return Array(mine.sorted { key($0) > key($1) }.dropFirst(keep))
    }

    func setFolder(_ url: URL, library: Library) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? url.bookmarkData() else { error = L("No se pudo usar esa carpeta."); return }
        bookmark = data
        folderName = url.lastPathComponent
        UserDefaults.standard.set(data, forKey: "backupBookmark")
        UserDefaults.standard.set(folderName, forKey: "backupFolderName")
        UserDefaults.standard.removeObject(forKey: "backupLast")
        lastDay = nil
        backup(library: library, force: true)
    }

    func disable() {
        bookmark = nil; folderName = nil; lastDay = nil; error = nil
        ["backupBookmark", "backupFolderName", "backupLast"].forEach { UserDefaults.standard.removeObject(forKey: $0) }
    }

    /// Hace la copia de hoy si toca (o siempre, con `force`). Devuelve true si se ha escrito.
    @discardableResult
    func backup(library: Library, force: Bool = false) -> Bool {
        guard let bookmark else { return false }
        // Si library.json no se pudo leer, lo que hay en memoria no es la biblioteca: no se copia encima de las buenas.
        guard library.unreadableCopy == nil else { return false }
        let name = Self.fileName(Date())
        let today = String(name.dropFirst(Self.prefix.count).dropLast(5))
        if !force && lastDay == today { return false }
        var stale = false
        guard let folder = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale) else {
            error = L("No se pudo guardar la copia. Vuelve a elegir la carpeta.")
            return false
        }
        let ok = folder.startAccessingSecurityScopedResource()
        defer { if ok { folder.stopAccessingSecurityScopedResource() } }
        do {
            try library.exportData().write(to: folder.appendingPathComponent(name), options: .atomic)
            let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            for old in Self.toPrune(names) { try? FileManager.default.removeItem(at: folder.appendingPathComponent(old)) }
            if stale, let fresh = try? folder.bookmarkData() { self.bookmark = fresh; UserDefaults.standard.set(fresh, forKey: "backupBookmark") }
            lastDay = today
            error = nil
            UserDefaults.standard.set(today, forKey: "backupLast")
            return true
        } catch {
            self.error = L("No se pudo guardar la copia. Vuelve a elegir la carpeta.")
            return false
        }
    }
}

/// Sección «Copia automática» de Ajustes › Biblioteca.
struct BackupSection: View {
    @EnvironmentObject var library: Library
    @ObservedObject private var backup = AutoBackup.shared
    @State private var picking = false
    @State private var message: String?

    var body: some View {
        Section {
            if backup.enabled {
                Button { picking = true } label: {
                    SettingsRow(icon: "folder", teja: Tokens.IconTiles.asagi, title: "Carpeta", value: backup.folderName ?? "Elegida",
                                subtitle: backup.lastDay.map { L("Última copia: {0}", $0) } ?? L("Aún sin copia"))
                }
                .buttonStyle(.plain)
                Button { message = backup.backup(library: library, force: true) ? L("Copia guardada") : L("No se pudo guardar la copia") } label: {
                    Label(L("Hacer copia ahora"), systemImage: "externaldrive.badge.checkmark")
                }
                Button(L("Desactivar"), role: .destructive) { backup.disable() }
            } else {
                Button { picking = true } label: { Label(L("Elegir carpeta"), systemImage: "folder.badge.plus") }
            }
        } header: { Text(L("Copia automática")) } footer: {
            Text(backup.error ?? message ?? (backup.enabled
                ? L("Se guarda una al día y se dejan las {0} últimas. Para recuperarla: Biblioteca › + › Importar música › Importar copia.", AutoBackup.keep)
                : L("Una copia al día de tus favoritos, playlists y álbumes en la carpeta que elijas. Elige una que se sincronice (iCloud Drive, Google Drive…) para no perder nada al cambiar de móvil.")))
        }
        .glassRow()
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { backup.setFolder(url, library: library) }
        }
    }
}
