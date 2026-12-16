import SwiftUI

// MARK: - Carpetas de playlists (3.0, bloque 1; DECISIONS 35)
// Piezas de la interfaz de las carpetas: portada, cabecera, «Mover a…» y textos. La cuadrícula está en
// PlaylistsListView (LibraryViews.swift) y las reglas en PlaylistFolders (LibraryModel.swift). Igual que
// ui/PlaylistFolders.kt en Android.

/// Textos de las carpetas.
enum FolderText {
    /// «3 playlists · 1 carpeta»; «Vacía» si no tiene nada.
    static func contents(playlists: Int, folders: Int) -> String {
        var parts: [String] = []
        if playlists > 0 { parts.append(playlists == 1 ? L("1 playlist") : L("{0} playlists", playlists)) }
        if folders > 0 { parts.append(folders == 1 ? L("1 carpeta") : L("{0} carpetas", folders)) }
        return parts.isEmpty ? L("Vacía") : parts.joined(separator: " · ")
    }
}

/// Qué se mueve con «Mover a…».
enum MoveItem: Identifiable {
    case playlist(UUID)
    case folder(String)
    var id: String {
        switch self {
        case .playlist(let id): return "p-" + id.uuidString
        case .folder(let id): return "f-" + id
        }
    }
}

/// Silueta de la carpeta de atrás: rectángulo con la pestaña arriba a la izquierda.
private struct FolderBackShape: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        let c = min(14, w * 0.08)
        let tabEnd = w * 0.36, tabH = h * 0.11
        var p = Path()
        p.move(to: CGPoint(x: 0, y: c))
        p.addQuadCurve(to: CGPoint(x: c, y: 0), control: .zero)
        p.addLine(to: CGPoint(x: tabEnd - 10, y: 0))
        p.addCurve(to: CGPoint(x: tabEnd + 8, y: tabH), control1: CGPoint(x: tabEnd, y: 0), control2: CGPoint(x: tabEnd, y: tabH))
        p.addLine(to: CGPoint(x: w - c, y: tabH))
        p.addQuadCurve(to: CGPoint(x: w, y: tabH + c), control: CGPoint(x: w, y: tabH))
        p.addLine(to: CGPoint(x: w, y: h - c))
        p.addQuadCurve(to: CGPoint(x: w - c, y: h), control: CGPoint(x: w, y: h))
        p.addLine(to: CGPoint(x: c, y: h))
        p.addQuadCurve(to: CGPoint(x: 0, y: h - c), control: CGPoint(x: 0, y: h))
        p.closeSubpath()
        return p
    }
}

/// Portada de una carpeta: papel washi con la pestaña en kincha y un mosaico con las 4 primeras portadas de lo que
/// guarda (también de sus subcarpetas). Sin insignia: lo eligió Claude entre «sin insignia» y «en sumi» a tamaño real
/// (DECISIONS 35). Mientras se arrastra una playlist encima, se marca para soltarla dentro.
struct FolderCover: View {
    let folder: PlaylistFolder
    @EnvironmentObject var library: Library
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dropInto) private var dropTarget
    @Environment(\.accentFill) private var accentFill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dark = scheme == .dark
        let tab = dark ? Tokens.FolderDark.tab : Tokens.FolderLight.tab
        let paper = dark ? Tokens.FolderDark.paper : Tokens.FolderLight.paper
        let edge = dark ? Tokens.FolderDark.edge : Tokens.FolderLight.edge
        let well = dark ? Tokens.FolderDark.well : Tokens.FolderLight.well
        let inside = Array(library.playlists(inFolder: folder.id).prefix(4))
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                GeometryReader { g in
                    let side = g.size.width
                    let top = side * 0.15
                    let pad = side * 0.055, gap = side * 0.035
                    let cell = min((side - pad * 2 - gap) / 2, (side - top - pad * 2 - gap) / 2)
                    ZStack(alignment: .bottom) {
                        FolderBackShape().fill(tab)
                        RoundedRectangle(cornerRadius: Tokens.Radius.row, style: .continuous)
                            .fill(paper)
                            .overlay {
                                // Con icono propio (prompt 2-0; LIBRARY_FORMAT › «Icono y color de carpeta»): el icono
                                // sobre el degradado de su color, o sobre el washi si no tiene.
                                if let t = folder.shownTint {
                                    RoundedRectangle(cornerRadius: Tokens.Radius.row, style: .continuous).fill(PlaylistStyle.gradient(t))
                                }
                            }
                            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.row, style: .continuous).strokeBorder(edge, lineWidth: 1))
                            .overlay {
                                if let icon = folder.shownIcon {
                                    Image(systemName: icon)
                                        .font(.system(size: (side - top) * 0.36, weight: .semibold))
                                        .foregroundStyle(folder.shownTint != nil ? Color.white : Color.secondary)
                                        .shadow(color: .black.opacity(folder.shownTint != nil ? 0.2 : 0), radius: 2, y: 1)
                                } else {
                                VStack(spacing: gap) {
                                    ForEach(0..<2, id: \.self) { row in
                                        HStack(spacing: gap) {
                                            ForEach(0..<2, id: \.self) { col in
                                                let i = row * 2 + col
                                                if i < inside.count {
                                                    PlaylistCover(playlist: inside[i], size: cell, radius: 7)
                                                } else {
                                                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(well).frame(width: cell, height: cell)
                                                }
                                            }
                                        }
                                    }
                                }
                                }
                            }
                            .frame(height: side - top)
                    }
                }
            }
            .shadow(color: .black.opacity(0.14), radius: 12, y: 6)
            .overlay {
                if dropTarget {
                    RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                        .strokeBorder(accentFill, lineWidth: 3)
                        .padding(-4)
                }
            }
            .overlay(alignment: .top) {
                if dropTarget {
                    Text(L("Soltar en {0}", folder.name))
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .foregroundStyle(Tokens.Brand.washi)
                        .background(Capsule().fill(Tokens.Brand.sumi))
                        .offset(y: -14)
                        .transition(.opacity)
                }
            }
            .scaleEffect(dropTarget && !reduceMotion ? 1.04 : 1)
            .animation(.uiEaseOut(0.22), value: dropTarget)
    }
}

/// Cabecera de una carpeta: qué tiene y Reproducir / Aleatorio con todo lo de dentro (sin repetir canciones).
struct FolderHeader: View {
    let folder: PlaylistFolder
    @EnvironmentObject var library: Library

    var body: some View {
        let lists = library.playlists(inFolder: folder.id)
        var seen = Set<String>()
        let songs = lists.flatMap(\.songs).filter { seen.insert($0.id).inserted }
        let contents = FolderText.contents(playlists: library.userPlaylists.filter { $0.folder == folder.id }.count,
                                           folders: library.folders.filter { $0.parent == folder.id }.count)
        VStack(alignment: .leading, spacing: 14) {
            Text(songs.isEmpty ? contents : "\(contents) · \(songCount(songs.count))")
                .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            if !songs.isEmpty { PlayShuffleBar(songs: songs) }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 12)
    }
}

/// «Mover a…»: las carpetas en árbol, con la actual marcada. Al mover una carpeta, donde no cabe sale apagado y
/// dice por qué. «Nueva carpeta» la crea arriba del todo y mete ahí lo que se mueve. Igual que `MoveToFolderSheet`
/// en Android.
struct MoveToFolderSheet: View {
    let item: MoveItem
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) private var dismiss

    private var current: String? {
        switch item {
        case .playlist(let id): return library.playlists.first { $0.id == id }?.folder
        case .folder(let id): return library.folders.first { $0.id == id }?.parent
        }
    }

    private var itemName: String {
        switch item {
        case .playlist(let id): return library.playlists.first { $0.id == id }?.name ?? ""
        case .folder(let id): return library.folders.first { $0.id == id }?.name ?? ""
        }
    }

    /// Las carpetas de arriba abajo, cada una con su nivel (0 = arriba del todo), por nombre.
    private var tree: [(PlaylistFolder, Int)] {
        var out: [(PlaylistFolder, Int)] = []
        func walk(_ parent: String?, _ level: Int) {
            let children = library.folders.filter { $0.parent == parent }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            for f in children where level < PlaylistFolders.maxDepth {
                out.append((f, level))
                walk(f.id, level + 1)
            }
        }
        walk(nil, 0)
        return out
    }

    private var canUseNewFolder: Bool {
        guard case .folder(let id) = item else { return true }
        return PlaylistFolders.canMoveIntoNew(id, folders: library.folders)
    }

    /// Por qué no se puede mover aquí (nil = se puede).
    private func blocked(_ target: String?) -> String? {
        guard case .folder(let id) = item else { return nil }
        if target == id { return L("Es la que mueves") }
        if let target, PlaylistFolders.subtree(id, in: library.folders).contains(target) { return L("Está dentro de la que mueves") }
        if !PlaylistFolders.canMove(id, to: target, folders: library.folders) { return L("No cabe: pasaría de 3 niveles") }
        return nil
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row(nil, title: L("Playlists"), subtitle: L("Fuera de las carpetas"), level: 0, symbol: "music.note.list")
                    ForEach(tree, id: \.0.id) { f, level in
                        row(f.id, title: f.name, subtitle: nil, level: level, symbol: "folder.fill")
                    }
                } header: {
                    if let place = current.flatMap({ c in library.folders.first { $0.id == c }?.name }) {
                        Text(L("«{0}» está en {1}.", itemName, place)).textCase(nil)
                    }
                } footer: {
                    Text(L("Caben hasta 3 niveles de carpetas."))
                }
                .filaDeHoja()
                // Una carpeta que ya ocupa 3 niveles no cabe en ninguna otra: sin «Nueva carpeta» (antes la creaba
                // vacía y no movía nada).
                if canUseNewFolder {
                    Section {
                        Button {
                            NamePrompt.ask(L("Nueva carpeta")) { name in if let id = library.createFolder(name) { move(to: id) } }
                        } label: { Label(L("Nueva carpeta"), systemImage: "folder.badge.plus") }
                    }
                    .filaDeHoja()
                }
            }
            // El fondo del tema y las filas de Ajustes (DECISIONS 113, PROVISIONAL), como `HojaConTema` en Android.
            .hojaConTema()
            .navigationTitle(L("Mover a…"))
            .navigationBarTitleDisplayMode(.inline)
            .conAtras()
        }
    }

    private func row(_ target: String?, title: String, subtitle: String?, level: Int, symbol: String) -> some View {
        let reason = blocked(target)
        let here = target == current
        return Button { move(to: target) } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 30, height: 30)
                    .background(ThemeSurface(radius: 8))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(.primary).lineLimit(1)
                    if let line = reason ?? subtitle { Text(line).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if here { Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityHidden(true) }
            }
            .padding(.leading, CGFloat(level) * 24)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        // Filas de 52 pt, como las de Android y los formularios de iOS 26 de la app.
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        // Sin el tinte de los botones de una lista: el único color es la marca de dónde está ahora.
        .buttonStyle(.plain)
        .disabled(reason != nil)
        .opacity(reason != nil ? 0.45 : 1)
        .accessibilityAddTraits(here ? .isSelected : [])
    }

    private func move(to target: String?) {
        switch item {
        case .playlist(let id): library.movePlaylist(id, to: target)
        case .folder(let id): library.moveFolder(id, to: target)
        }
        dismiss()
    }
}

extension String {
    /// nil si está vacío (para elegir un texto por defecto).
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Elegir el icono y el color de una carpeta (prompt 2-0, lo pidió Toxbox). Los mismos 24 iconos y 8 paletas que las
/// playlists; «Mosaico» vuelve a la portada de siempre. El color sólo se pinta con icono, así que sin él se apaga.
/// Igual que `FolderLookEditor` en Android.
struct FolderLookEditor: View {
    let folderID: String
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    /// Cómo estaba al abrir: «Cerrar» sin guardar vuelve a esto (bloque N, DECISIONS 127). Se ve al momento en la portada.
    @State private var alAbrir: (icon: String?, tint: Int?)?

    private var folder: PlaylistFolder? { library.folders.first { $0.id == folderID } }
    private func hayCambios(_ f: PlaylistFolder) -> Bool { alAbrir.map { $0.icon != f.icon || $0.tint != f.tint } ?? false }

    var body: some View {
        NavigationStack {
            if let f = folder {
                Form {
                    Section {
                        HStack { Spacer(); FolderCover(folder: f).frame(width: 150); Spacer() }
                            .listRowBackground(Color.clear)
                            .accessibilityHidden(true)
                    }
                    Section(L("Icono")) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 10) {
                            choice(L("Mosaico"), symbol: "square.grid.2x2", on: f.shownIcon == nil) {
                                library.setFolderLook(f.id, icon: nil, tint: f.tint)
                            }
                            ForEach(PlaylistStyle.icons, id: \.self) { icon in
                                choice(nil, symbol: icon, on: f.shownIcon == icon) {
                                    library.setFolderLook(f.id, icon: icon, tint: f.tint)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .font(.title3)
                    }
                    Section {
                        HStack(spacing: 10) {
                            Button { library.setFolderLook(f.id, icon: f.icon, tint: nil) } label: {
                                Circle().fill(scheme == .dark ? Tokens.FolderDark.paper : Tokens.FolderLight.paper)
                                    .overlay(Circle().strokeBorder(Color(.separator), lineWidth: 1))
                                    .frame(width: 30, height: 30)
                                    .overlay(Circle().strokeBorder(.primary, lineWidth: f.tint == nil ? 2.5 : 0).padding(-3))
                            }
                            .accessibilityLabel(L("Sin color"))
                            .accessibilityIdentifier("color-ninguno")
                            .accessibilityAddTraits(f.tint == nil ? .isSelected : [])
                            ForEach(PlaylistStyle.palettes.indices, id: \.self) { i in
                                Button { library.setFolderLook(f.id, icon: f.icon, tint: i) } label: {
                                    Circle().fill(PlaylistStyle.gradient(i))
                                        .frame(width: 30, height: 30)
                                        .overlay(Circle().strokeBorder(.primary, lineWidth: f.tint == i ? 2.5 : 0))
                                }
                                .accessibilityLabel(L("Color {0}", "\(i + 1)"))
                                .accessibilityIdentifier("color-\(i)")
                                .accessibilityAddTraits(f.tint == i ? .isSelected : [])
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(f.shownIcon == nil)
                        .opacity(f.shownIcon == nil ? 0.4 : 1)
                    } header: { Text(L("Color")) } footer: {
                        if f.shownIcon == nil { Text(L("El color se ve cuando la carpeta tiene icono.")) }
                    }
                }
                .navigationTitle(L("Icono de la carpeta"))
                .navigationBarTitleDisplayMode(.inline)
                .interactiveDismissDisabled(hayCambios(f))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L("Cerrar")) {
                            guard hayCambios(f), let a = alAbrir else { dismiss(); return }
                            AppAlert.descartar { library.setFolderLook(f.id, icon: a.icon, tint: a.tint); dismiss() }
                        }
                        .foregroundStyle(.primary)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("Guardar")) { dismiss() }.fontWeight(.semibold).disabled(!hayCambios(f))
                    }
                }
                .onAppear { if alAbrir == nil { alAbrir = (f.icon, f.tint) } }
            }
        }
    }

    /// `label`: sólo para «Mosaico»; los iconos los lee VoiceOver con el nombre del sistema. El identificador es el
    /// nombre del icono, para los tests.
    private func choice(_ label: String?, symbol: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 44, height: 44)
                .background(Circle().fill(.tint).opacity(on ? 0.25 : 0))
        }
        .accessibilityLabel(label.map { Text($0) } ?? Text(Image(systemName: symbol)))
        .accessibilityIdentifier("icono-\(label == nil ? symbol : "mosaico")")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
