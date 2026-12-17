import SwiftUI
import PhotosUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Biblioteca
/// Un solo diseño (la biblioteca 1.1), igual en iOS y Android.
struct LibraryView: View {
    var body: some View { LibraryV11View() }
}

struct ArtistGroup: Identifiable {
    var id: String { name }
    let name: String
    let songs: [Song]
}

extension Library {
    /// Canciones únicas guardadas en favoritos y playlists (+ descargas).
    func allSongs(including extra: [Song] = []) -> [Song] {
        var seen = Set<String>()
        return (favorites + playlists.flatMap(\.songs) + extra).filter { seen.insert($0.id).inserted }
    }
}

/// Artista principal: «Clarent y Quevedo» → «Clarent» (también limpia el formato antiguo «Artista · Álbum»).
func primaryArtist(_ s: String) -> String {
    let name = s.replacingOccurrences(of: #"\s*(,| y | & | x | feat\.? | ft\.? | · ).*$"#, with: "",
                                      options: [.regularExpression, .caseInsensitive])
    return name.isEmpty ? L("Desconocido") : name
}

struct RowHighlightStyle: ButtonStyle {
    /// Avisa al pulsar y al soltar (`BotonEnlace`, DECISIONS 122).
    var alPulsar: ((Bool) -> Void)? = nil
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.primary.opacity(configuration.isPressed ? 0.08 : 0))
            .animation(.uiEaseOut(0.15), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { alPulsar?($0) }
    }
}

// MARK: - Buscador local (Playlists, Artistas, Álbumes y demás «Ver todas»)

/// Filtro de listas de la biblioteca: ignora mayúsculas y acentos («beyonce» encuentra «Beyoncé»).
/// Mismas reglas que `LocalSearch` en Android.
enum LocalSearch {
    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespaces)
    }
    /// Los elementos cuyo texto contiene todas las palabras de la búsqueda, en cualquier orden.
    static func filter<T>(_ items: [T], _ query: String, text: (T) -> String) -> [T] {
        let words = fold(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return items }
        return items.filter { item in
            let t = fold(text(item))
            return words.allSatisfy { t.contains($0) }
        }
    }
}

/// «Sin resultados» del buscador local, con el texto buscado.
struct NoMatchesView: View {
    let query: String
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.secondary)
            Text(L("Nada coincide con «{0}»", query.trimmingCharacters(in: .whitespaces))).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center).padding(.horizontal, 32)
    }
}

/// Playlists (2.9 de x.1.1): la carpeta de «Tu música», en cuadrícula como «Tus álbumes». Es el único sitio de las
/// playlists: el carrusel de Biblioteca lo ocupa ahora Fijados. Con Descargadas y Favoritos «en Playlists» (Ajustes ›
/// Biblioteca), van aquí con su portada.
/// Menús y gestos (paso B; DECISIONS 40): mantener pulsada una portada abre su menú y nada más; el orden se cambia en
/// el modo «Ordenar» (del ⋯ o del menú de una portada), arrastrando la portada entera (paso C; DECISIONS 42 y 43), y
/// pasa a «A mano». El + crea una playlist (y la abre) o una carpeta.
/// Carpetas (3.0, bloque 1; DECISIONS 35): con `folderID` es la pantalla de una carpeta, con Reproducir y Aleatorio
/// de todo lo de dentro. En cada nivel van primero las carpetas y después las playlists. Igual que `PlaylistsScreen`
/// en Android.
struct PlaylistsListView: View {
    var folderID: String? = nil
    /// El nivel de la pantalla de debajo (la que abrió ésta), si es otra de Playlists: a él se sube al sacar una
    /// playlist arrastrando (prompt 2-0b). nil si no se sabe (p. ej. el escenario de capturas que abre la carpeta
    /// directamente): entonces no hay zona «Sacar de …».
    var below: PlaylistLevel? = nil
    @EnvironmentObject var library: Library
    @EnvironmentObject var downloads: DownloadStore
    @AppStorage("playlistSort") private var sort = "recent"
    @AppStorage("playlistOrder") private var orderRaw = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    /// Modo «Ordenar» (sólo se arrastra; DECISIONS 42 y 43).
    @State private var ordering = Demo.current?.playlistsOrdering == true
    @State private var moving: MoveItem?
    @State private var deleting: PlaylistFolder?
    /// La carpeta cuyo icono se está eligiendo (prompt 2-0).
    @State private var lookFolder: PlaylistFolder?
    @State private var deletingPlaylist: Playlist?
    @State private var editingPlaylist: Playlist?
    @State private var opened: Entry?
    /// Sacar de una carpeta (prompt 2-0b): la portada cogida, si el dedo está en la zona de arriba, dónde está la zona
    /// (ventana) y la portada que llega cogida desde una carpeta de debajo.
    @State private var lifted: String?
    @State private var overLeave = false
    @State private var listTop: CGFloat = 0
    @State private var adopting: OrderAdopt<String>?
    @ObservedObject private var handoff = OrderHandoff.shared
    /// La playlist recién creada: se abre para que se vea que existe y añadirle canciones.
    @State private var created: UUID?
    /// La carpeta recién creada: la cuadrícula se desplaza hasta ella.
    @State private var reveal: String?
    /// Si se entra en «Ordenar» desde el menú de una portada, ésa se queda a la vista.
    @State private var keepVisible: String?

    /// Una casilla de la cuadrícula: una playlist, una lista inteligente o una carpeta. `key` es su clave en
    /// `playlistOrder` (el id de la playlist o de la carpeta, o "downloads" / "favorites").
    struct Entry: Identifiable {
        let key: String
        var id: String { key }
        let title: String
        let subtitle: String
        var playlist: Playlist? = nil
        var smart: SmartList? = nil
        var folder: PlaylistFolder? = nil
    }

    private static var sorts: [(String, String)] { [
        ("recent", L("Añadidas recientemente")), ("name", L("Nombre (A-Z)")), ("nameDesc", L("Nombre (Z-A)")),
        ("count", L("Nº de canciones")), ("custom", L("A mano")),
    ] }

    private var folder: PlaylistFolder? { folderID.flatMap { id in library.folders.first { $0.id == id } } }
    /// Descargadas y Favoritos ya no van en Playlists (cambio 5 del 3-E bis): siempre son filas de «Tu música».
    private var smartHere: Bool { false }

    private var keys: [String] {
        LibraryOrder.level(folderID, playlists: library.userPlaylists, folders: library.folders, sort: sort,
                           order: LibraryOrder.decode(orderRaw), smartInPlaylists: smartHere)
    }

    private func entry(_ key: String, path: Bool) -> Entry? {
        switch key {
        case LibraryOrder.downloads:
            return Entry(key: key, title: SmartList.downloads.title, subtitle: songCount(downloads.songs.count), smart: .downloads)
        case LibraryOrder.favorites:
            return Entry(key: key, title: SmartList.favorites.title, subtitle: songCount(library.favorites.count), smart: .favorites)
        default:
            if let id = LibraryOrder.folderID(key) {
                guard let f = library.folders.first(where: { $0.id == id }) else { return nil }
                return Entry(key: key, title: f.name, subtitle: path ? place(f.parent) ?? folderContents(f) : folderContents(f), folder: f)
            }
            guard let p = library.userPlaylists.first(where: { $0.id.uuidString == key }) else { return nil }
            return Entry(key: key, title: p.name, subtitle: path ? place(p.folder) ?? songCount(p.songs.count) : songCount(p.songs.count), playlist: p)
        }
    }

    /// «En Gimnasio › Pierna» (buscando: dónde está cada cosa). nil si está arriba del todo.
    private func place(_ parent: String?) -> String? {
        let names = PlaylistFolders.path(parent, in: library.folders).map(\.name)
        return names.isEmpty ? nil : L("En {0}", names.joined(separator: " › "))
    }

    /// «3 playlists · 1 carpeta»: lo que hay justo dentro.
    private func folderContents(_ f: PlaylistFolder) -> String {
        FolderText.contents(playlists: library.userPlaylists.filter { $0.folder == f.id }.count,
                            folders: library.folders.filter { $0.parent == f.id }.count)
    }

    /// Buscando: todo lo que hay en este nivel y por debajo, con su ruta.
    private func searchEntries() -> [Entry] {
        let inside: Set<String>? = folderID.map { PlaylistFolders.subtree($0, in: library.folders) }
        let folders = library.folders.filter { f in f.id != folderID && (inside.map { s in f.parent.map(s.contains) ?? false } ?? true) }
        let lists = library.userPlaylists.filter { p in inside.map { s in p.folder.map(s.contains) ?? false } ?? true }
        let smart = smartHere ? [LibraryOrder.downloads, LibraryOrder.favorites] : []
        let all = (smart + folders.map { LibraryOrder.key(folder: $0.id) } + lists.map(\.id.uuidString)).compactMap { entry($0, path: true) }
        return LocalSearch.filter(all, query) { $0.title }
    }

    var body: some View {
        let all = keys.compactMap { entry($0, path: false) }
        // En el modo «Ordenar» se ve el nivel entero: ordenar sólo lo encontrado no tendría sentido.
        let shown = query.isEmpty || ordering ? all : searchEntries()
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // El buscador es la primera fila de la lista, como en Android, y no se dibuja mientras se ordena
                    // (DECISIONS 42 y 47): la lista no se vuelve a crear y se queda donde estaba.
                    if !ordering && !all.isEmpty {
                        ListSearchField(text: $query, prompt: folder.map { L("Buscar en {0}", $0.name) } ?? L("Buscar en playlists"))
                    }
                    if let folder, !ordering { FolderHeader(folder: folder) }
                    if !shown.isEmpty {
                        if ordering { OrderHint() }
                        ReorderGrid(items: shown, ordering: ordering, onMoved: saveOrder,
                                    canDropInto: canDropInto, canSwap: canSwap, onDropInto: dropInto,
                                    leave: leaveZone, adopt: adopting, onAdopted: { adopting = nil },
                                    onLiftState: { key, over in lifted = key; overLeave = over },
                                    menu: { menu($0) }, onEditar: { startOrdering() },
                                    destination: { e in
                                        if let p = e.playlist { PlaylistV11View(playlistID: p.id) }
                                        else if let f = e.folder { PlaylistsListView(folderID: f.id, below: PlaylistLevel(folder: folderID)) }
                                        else if let k = e.smart { SmartListV11View(kind: k) }
                                    }) { e in cell(e) }
                            // Al entrar y salir de «Ordenar» se vuelve a crear sólo la cuadrícula (no la lista, que
                            // se queda donde estaba): el arrastre empieza con sus celdas recién medidas.
                            .id(ordering)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .background(GeometryReader { g in
                Color.clear.onAppear { listTop = g.frame(in: .global).minY }
                    .onChange(of: g.frame(in: .global).minY) { listTop = $0 }
            })
            // Sacar de la carpeta (prompt 2-0b): mientras se arrastra una playlist aquí dentro.
            .overlay(alignment: .top) {
                if let title = leaveTitle, let key = lifted, canLeave(key) {
                    OrderLeaveZone(title: title, active: overLeave)
                        .padding(.top, 8)
                        .transition(OrderWiggle.reduced(reduceMotion) ? AnyTransition.identity : AnyTransition.opacity.combined(with: .offset(y: -8)))
                }
            }
            .animation(OrderWiggle.reduced(reduceMotion) ? nil : .uiEaseOut(0.2), value: lifted.map(canLeave) == true)
            .animation(OrderWiggle.reduced(reduceMotion) ? nil : .uiEaseOut(0.15), value: overLeave)
            .overlay(alignment: .topLeading) {
                if ordering { OrderDebugLabel(text: leaveLog, id: "orden-sacar") }
            }
            .onChange(of: reveal) { key in
                guard let key else { return }
                withAnimation(reduceMotion ? nil : .uiEaseOut(0.3)) { proxy.scrollTo(key, anchor: .center) }
                reveal = nil
            }
            // Sin ancla: lo mínimo para que se vea entera (si ya se ve, no se mueve).
            .onChange(of: keepVisible) { key in
                guard let key else { return }
                proxy.scrollTo(key)
                keepVisible = nil
            }
        }
        .overlay {
            if all.isEmpty && query.isEmpty {
                EmptyCreate(folder: folderID != nil) { newPlaylist(in: folderID) }
            } else if shown.isEmpty { NoMatchesView(query: query) }
        }
        .themed()
        .navigationTitle(ordering ? L("Ordenar") : folder?.name ?? L("Playlists"))
        .navigationBarBackButtonHidden(ordering)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if ordering {
                    Button(L("Hecho")) { setOrdering(false) }.fontWeight(.semibold)
                } else {
                    BotonMenuPropio(entradas: { addMenu }) { Image(systemName: "plus").frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel(L("Nueva playlist o carpeta"))
                    if !keys.isEmpty { OrderPencil { startOrdering() } }
                    BotonMenuPropio(entradas: { toolbarMenu }) { Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel(L("Más opciones"))
                }
            }
        }
        .sheet(item: $moving) { MoveToFolderSheet(item: $0) }
        .sheet(item: $editingPlaylist) { PlaylistEditor(playlistID: $0.id) }
        .sheet(item: $lookFolder) { FolderLookEditor(folderID: $0.id) }
        .navigationDestination(isPresented: Binding(get: { opened != nil }, set: { if !$0 { opened = nil } })) {
            if let p = opened?.playlist { PlaylistV11View(playlistID: p.id) }
            else if let f = opened?.folder { PlaylistsListView(folderID: f.id, below: PlaylistLevel(folder: folderID)) }
            else if let k = opened?.smart { SmartListV11View(kind: k) }
        }
        .navigationDestination(isPresented: Binding(get: { created != nil }, set: { if !$0 { created = nil } })) {
            if let created { PlaylistV11View(playlistID: created) }
        }
        .deletePlaylistAlert($deletingPlaylist, library: library)
        .alert(L("¿Eliminar la carpeta «{0}»?", deleting?.name ?? ""), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button(L("Eliminar carpeta"), role: .destructive) {
                if let f = deleting {
                    library.deleteFolder(f.id)
                    if f.id == folderID { dismiss() }
                }
                deleting = nil
            }
            Button(L("Cancelar"), role: .cancel) { deleting = nil }
        } message: {
            Text(L("Lo que tiene dentro pasa a «{0}». No se borra ninguna playlist ni canción.", destinationName(deleting)))
        }
        // La carpeta abierta ya no existe (borrada desde otro sitio o al importar): se vuelve atrás.
        .onChange(of: library.folders.map(\.id)) { ids in if let folderID, !ids.contains(folderID) { dismiss() } }
        // Una playlist sacada arrastrando de una carpeta de encima llega aquí cogida (prompt 2-0b).
        .onReceive(handoff.$pending) { p in
            guard let p, p.level == folderID else { return }
            handoff.pending = nil
            query = ""
            setOrdering(true)
            adopting = OrderAdopt(token: p.token, key: p.key, finger: p.finger, grab: p.grab)
        }
        // Escribir en el buscador sale del modo «Ordenar».
        .onChange(of: query) { q in if !q.isEmpty && ordering { setOrdering(false) } }
        .task { if Demo.current?.showMove == true, folderID != nil, let p = library.userPlaylists.first(where: { $0.folder == folderID }) { moving = .playlist(p.id) } }
        .miniPlayer()
    }

    // MARK: Celdas y menús

    @ViewBuilder private func cell(_ e: Entry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if let f = e.folder { FolderCover(folder: f) }
                else if let p = e.playlist { PlaylistCover(playlist: p, size: nil).shadow(color: .black.opacity(0.14), radius: 12, y: 6) }
                else if let k = e.smart {
                    SmartCover(kind: k, size: nil)
                        .aspectRatio(1, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: .black.opacity(0.14), radius: 12, y: 6)
                }
            }
            Text(e.title).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(e.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .foregroundStyle(.primary)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(e.folder != nil ? L("Carpeta {0}", e.title) : e.title)
        .accessibilityValue(e.subtitle)
        // Con VoiceOver no se arrastra: la carpeta se mueve con esta acción (en los menús ya no está, bloque N).
        .accessibilityAction(named: L("Mover carpeta a…")) { if let f = e.folder { moving = .folder(f.id) } }
    }

    /// El menú propio de una portada (bloque N, como Android): sin «Ordenar» (se ordena arrastrando desde el menú o con
    /// el lápiz, DECISIONS 132) y sin «Mover carpeta a…» (una carpeta se mete en otra soltándola encima).
    private func menu(_ e: Entry) -> [EntradaMenu] {
        var out: [EntradaMenu] = [.accion(AccionMenu(L("Abrir"), icono: "arrow.up.right.square") { opened = e })]
        if let p = e.playlist {
            out.append(.accion(AccionMenu(L("Mover a…"), icono: "folder") { moving = .playlist(p.id) }))
            if let current = p.folder, let f = library.folders.first(where: { $0.id == current }) {
                out.append(.accion(AccionMenu(L("Sacar de «{0}»", f.name), icono: "arrow.up.forward.square") { library.movePlaylist(p.id, to: f.parent) }))
            }
            out.append(p.pinned == true
                ? .accion(AccionMenu(L("Soltar de arriba"), icono: "pin.slash") { library.update(p.id) { $0.pinned = nil } })
                : .accion(AccionMenu(L("Fijar arriba"), icono: "pin") { library.update(p.id) { $0.pinned = true } }))
            out.append(.raya)
            out.append(.accion(AccionMenu(L("Editar"), icono: "pencil") { editingPlaylist = p }))
            out.append(.accion(AccionMenu(L("Eliminar…"), icono: "trash", destructiva: true) { deletingPlaylist = p }))
        } else if let f = e.folder {
            out.append(.accion(AccionMenu(L("Renombrar"), icono: "pencil") { rename(f) }))
            out.append(.accion(AccionMenu(L("Cambiar icono…"), icono: "paintpalette") { lookFolder = f }))
            out.append(f.pinned
                ? .accion(AccionMenu(L("Soltar de arriba"), icono: "pin.slash") { library.setFolderPinned(f.id, false) })
                : .accion(AccionMenu(L("Fijar arriba"), icono: "pin") { library.setFolderPinned(f.id, true) }))
            out.append(.raya)
            out.append(.accion(AccionMenu(L("Eliminar carpeta…"), icono: "trash", destructiva: true) { deleting = f }))
        }
        return out
    }

    /// El + de la barra: crear aquí.
    private var addMenu: [EntradaMenu] {
        var out: [EntradaMenu] = [.accion(AccionMenu(folderID == nil ? L("Nueva playlist") : L("Nueva playlist aquí"), icono: "plus.rectangle.on.rectangle") {
            newPlaylist(in: folderID)
        })]
        if PlaylistFolders.canCreate(in: folderID, folders: library.folders) {
            out.append(.accion(AccionMenu(folderID == nil ? L("Nueva carpeta") : L("Nueva carpeta aquí"), icono: "folder.badge.plus") {
                newFolder(in: folderID)
            }))
        }
        return out
    }

    /// El ⋯: sólo el criterio (para ordenar a mano están el lápiz y arrastrar, DECISIONS 131) y, en una carpeta, lo suyo.
    private var toolbarMenu: [EntradaMenu] {
        var out: [EntradaMenu] = [.nota(L("Ordenar por"))]
        out += Self.sorts.map { item in .accion(AccionMenu(item.1, marcada: sort == item.0) { sort = item.0 }) }
        if let folder {
            out.append(.raya)
            out.append(.accion(AccionMenu(L("Renombrar"), icono: "pencil") { rename(folder) }))
            out.append(.accion(AccionMenu(L("Cambiar icono…"), icono: "paintpalette") { lookFolder = folder }))
            out.append(folder.pinned
                ? .accion(AccionMenu(L("Soltar de arriba"), icono: "pin.slash") { library.setFolderPinned(folder.id, false) })
                : .accion(AccionMenu(L("Fijar arriba"), icono: "pin") { library.setFolderPinned(folder.id, true) }))
            out.append(.accion(AccionMenu(L("Eliminar carpeta…"), icono: "trash", destructiva: true) { deleting = folder }))
        }
        return out
    }

    // MARK: Modo «Ordenar»

    /// Entra o sale de «Ordenar»; `keep`, la portada que tiene que quedar a la vista. La lista es la misma y se queda
    /// donde estaba. Sin animación: la cuadrícula cambia de una perezosa a una que no lo es (un fundido enseñaría dos).
    private func setOrdering(_ on: Bool, keep: String? = nil) {
        ordering = on
        if let keep { keepVisible = keep }
    }

    /// Entra en el modo «Ordenar» (del ⋯ o, con `key`, del menú de esa portada): se borra lo buscado y se ve el nivel
    /// entero.
    private func startOrdering(_ key: String? = nil) {
        query = ""
        setOrdering(true, keep: key)
    }

    /// Guarda el orden de este nivel; al mover algo, Playlists pasa a ordenarse «A mano».
    private func saveOrder(_ moved: [String]) {
        guard moved != keys else { return }
        orderRaw = LibraryOrder.reorder(level: moved, playlists: library.userPlaylists, folders: library.folders,
                                        sort: sort, order: LibraryOrder.decode(orderRaw)).joined(separator: "\n")
        sort = "custom"
    }

    private func isFolder(_ key: String) -> Bool { LibraryOrder.folderID(key) != nil }

    private func canDropInto(_ dragged: String, _ target: String) -> Bool {
        // Playlists y carpetas entran en una carpeta al soltarlas encima (bloque N, DECISIONS 131). Una carpeta, sólo si
        // con ella dentro no se pasa de 3 niveles; si no, se cambian el sitio y ninguna se marca.
        guard let en = LibraryOrder.folderID(target) else { return false }
        if let carpeta = LibraryOrder.folderID(dragged) { return PlaylistFolders.canMove(carpeta, to: en, folders: library.folders) }
        return library.userPlaylists.contains { $0.id.uuidString == dragged }
    }

    /// Carpetas y playlists se ordenan juntas, como las apps y carpetas del iPhone (prompt 2-0b, lo decidió Toxbox).
    private func canSwap(_ dragged: String, _ target: String) -> Bool { true }

    // MARK: Sacar de la carpeta (prompt 2-0b)

    /// «Sacar de «Gimnasio»»: sólo dentro de una carpeta abierta desde otra pantalla de Playlists.
    private var leaveTitle: String? {
        guard below != nil, let folder else { return nil }
        return L("Sacar de «{0}»", folder.name)
    }

    /// Salen las playlists y las carpetas de este nivel (bloque N: ya no hay «Mover carpeta a…» en los menús).
    private func canLeave(_ key: String) -> Bool {
        guard leaveTitle != nil else { return false }
        if let f = LibraryOrder.folderID(key) { return library.folders.contains { $0.id == f && $0.parent == folderID } }
        return library.userPlaylists.contains { $0.id.uuidString == key && $0.folder == folderID }
    }

    /// La zona, en la ventana: de arriba de la pantalla hasta `leaveBand` por debajo de la barra de navegación.
    private var leaveZone: OrderLeave<String>? {
        guard leaveTitle != nil else { return nil }
        return OrderLeave(rect: CGRect(x: 0, y: 0, width: 10_000, height: listTop + OrderGesture.leaveBand),
                          canLeave: canLeave, onLeave: leave)
    }

    /// Para los tests de interfaz (`orden-sacar`): si hay zona, si el dedo está en ella, si se anima y cuántas han salido.
    private var leaveLog: String {
        OrderLog.leave(zone: leaveTitle != nil && lifted.map(canLeave) == true, over: overLeave,
                       animated: !OrderWiggle.reduced(reduceMotion), count: handoff.count)
    }

    /// El dedo lleva `leaveSeconds` en la zona: la playlist pasa al nivel de debajo, justo detrás de la carpeta de la
    /// que sale (con «A mano»), esa pantalla la recoge cogida y ésta se cierra sin animación.
    private func leave(_ key: String, finger: CGPoint, grab: CGSize) {
        guard let below, let folderID else { return }
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            if let f = LibraryOrder.folderID(key) { _ = library.moveFolder(f, to: below.folder) }
            else if let id = UUID(uuidString: key) { library.movePlaylist(id, to: below.folder) }
            else { return }
            if sort == "custom", let anchor = PlaylistFolders.ancestor(of: folderID, at: below.folder, in: library.folders) {
                orderRaw = LibraryOrder.placing(key, after: LibraryOrder.key(folder: anchor), in: LibraryOrder.decode(orderRaw))
                    .joined(separator: "\n")
            }
            handoff.send(key: key, level: below.folder, finger: finger, grab: grab)
            dismiss()
        }
    }

    private func dropInto(_ dragged: String, _ target: String) {
        guard let folder = LibraryOrder.folderID(target) else { return }
        withAnimation(reduceMotion ? nil : .uiEaseOut(0.25)) {
            if let carpeta = LibraryOrder.folderID(dragged) { _ = library.moveFolder(carpeta, to: folder) }
            else if let id = UUID(uuidString: dragged) { library.movePlaylist(id, to: folder) }
        }
    }

    // MARK: Nombres

    private func newPlaylist(in folder: String?) {
        NamePrompt.ask(L("Nueva playlist")) { name in created = library.createPlaylist(name, in: folder) }
    }

    private func newFolder(in parent: String?) {
        NamePrompt.ask(L("Nueva carpeta")) { name in
            if let id = library.createFolder(name, in: parent) { reveal = LibraryOrder.key(folder: id) }
        }
    }

    private func rename(_ f: PlaylistFolder) {
        NamePrompt.ask(L("Renombrar carpeta"), initial: f.name, confirm: L("Guardar")) { library.renameFolder(f.id, to: $0) }
    }

    private func destinationName(_ f: PlaylistFolder?) -> String {
        f?.parent.flatMap { p in library.folders.first { $0.id == p }?.name } ?? L("Playlists")
    }
}

/// Un nivel de Tu música › Playlists (`folder` nil = arriba del todo).
struct PlaylistLevel: Hashable {
    let folder: String?
}

/// Sin nada todavía (Playlists o una carpeta): qué es y un botón para empezar.
private struct EmptyCreate: View {
    let folder: Bool
    let create: () -> Void
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: folder ? "folder" : "music.note.list").font(.system(size: 40, weight: .regular)).foregroundStyle(.secondary)
            Text(folder ? L("Carpeta vacía") : L("Todavía no hay playlists")).font(.headline)
            if folder {
                Text(L("Crea una playlist aquí o trae una con «Mover a…» de su menú."))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Button(action: create) { Text(L("Crear playlist")) }
                .buttonStyle(PillButtonStyle(prominent: true))
                .frame(maxWidth: 220)
                .padding(.top, 8)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 40)
    }
}

/// «Tus álbumes»: los álbumes guardados o descargados desde su página, en cuadrícula y con buscador. Mantener pulsado
/// abre el menú; «Ordenar» entra en el mismo modo que Playlists, sin «Mover a…» (paso B; DECISIONS 40).
struct AlbumsListView: View {
    @EnvironmentObject var library: Library
    @AppStorage("albumSort") private var albumSort = "recent"
    @AppStorage("albumOrder") private var albumOrder = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    @State private var ordering = false
    /// Como en Playlists: la portada del menú se queda a la vista al entrar en «Ordenar».
    @State private var keepVisible: UUID?
    @State private var deleting: Playlist?
    @State private var opened: Playlist?

    /// Los criterios del ⋯, los mismos que Playlists.
    private static var sorts: [(String, String)] { [
        ("recent", L("Añadidos recientemente")), ("name", L("Nombre (A-Z)")), ("nameDesc", L("Nombre (Z-A)")),
        ("count", L("Nº de canciones")), ("custom", L("A mano")),
    ] }

    var body: some View {
        let albums = LibraryOrder.albums(library.albums, sort: albumSort, order: LibraryOrder.decode(albumOrder))
        let shown = ordering ? albums : LocalSearch.filter(albums, query) { "\($0.name) \($0.album?.artist ?? "")" }
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    // El buscador, primera fila de la lista; no se dibuja mientras se ordena (DECISIONS 42 y 47).
                    if !ordering && !albums.isEmpty { ListSearchField(text: $query, prompt: L("Buscar en tus álbumes")) }
                    if !shown.isEmpty {
                        if ordering { OrderHint() }
                        ReorderGrid(items: shown, ordering: ordering, onMoved: save,
                                    menu: { menu($0) }, onEditar: { start() },
                                    destination: { p in PlaylistV11View(playlistID: p.id) }) { p in
                            GridCover(playlist: p, subtitle: p.album?.line ?? songCount(p.songs.count))
                        }
                        // Como en Playlists: al cambiar de modo se vuelve a crear sólo la cuadrícula.
                        .id(ordering)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: keepVisible) { id in
                guard let id else { return }
                proxy.scrollTo(id)
                keepVisible = nil
            }
        }
        .overlay {
            if albums.isEmpty { AlbumsEmptyView() }
            else if shown.isEmpty { NoMatchesView(query: query) }
        }
        .themed()
        .navigationTitle(ordering ? L("Ordenar") : L("Tus álbumes"))
        .navigationBarBackButtonHidden(ordering)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if ordering {
                    Button(L("Hecho")) { setOrdering(false) }.fontWeight(.semibold)
                } else if albums.count > 1 {
                    OrderPencil { start() }
                    // El mismo ⋯ que Playlists: «Ordenar» y el criterio (prompt 2-0, lo pidió Toxbox).
                    BotonMenuPropio(entradas: {
                        [.nota(L("Ordenar por"))] + Self.sorts.map { item in
                            .accion(AccionMenu(item.1, marcada: albumSort == item.0) { albumSort = item.0 })
                        }
                    }) { Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel(L("Más opciones"))
                }
            }
        }
        .navigationDestination(isPresented: Binding(get: { opened != nil }, set: { if !$0 { opened = nil } })) {
            if let opened { PlaylistV11View(playlistID: opened.id) }
        }
        .deletePlaylistAlert($deleting, library: library)
        .onChange(of: query) { q in if !q.isEmpty && ordering { setOrdering(false) } }
        .miniPlayer()
    }

    private func menu(_ p: Playlist) -> [EntradaMenu] {
        [
            .accion(AccionMenu(L("Abrir"), icono: "arrow.up.right.square") { opened = p }),
            p.pinned == true
                ? .accion(AccionMenu(L("Soltar de arriba"), icono: "pin.slash") { library.update(p.id) { $0.pinned = nil } })
                : .accion(AccionMenu(L("Fijar arriba"), icono: "pin") { library.update(p.id) { $0.pinned = true } }),
            .raya,
            .accion(AccionMenu(L("Eliminar…"), icono: "trash", destructiva: true) { deleting = p }),
        ]
    }

    private func setOrdering(_ on: Bool, keep: UUID? = nil) {
        ordering = on
        if let keep { keepVisible = keep }
    }

    private func start(_ keep: UUID? = nil) {
        query = ""
        setOrdering(true, keep: keep)
    }

    private func save(_ moved: [UUID]) {
        // Las claves `folder:` de las carpetas de álbumes (T15) se quedan, aunque aún no se pinten.
        albumOrder = LibraryOrder.savingAlbums(moved.map(\.uuidString), into: LibraryOrder.decode(albumOrder)).joined(separator: "\n")
        albumSort = "custom"
    }
}

/// Portada grande con nombre y una línea, para las cuadrículas de Playlists y Tus álbumes.
private struct GridCover: View {
    let playlist: Playlist
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PlaylistCover(playlist: playlist, size: nil)
                .shadow(color: .black.opacity(0.14), radius: 12, y: 6)
            Text(playlist.name).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .foregroundStyle(.primary)
        .accessibilityElement(children: .combine)
    }
}

/// El buscador de Playlists, de una carpeta y de Tus álbumes: la primera fila de la lista (DECISIONS 47), con el mismo
/// aspecto que `SearchField` en Android (36 de alto, relleno del sistema atenuado, lupa y botón de borrar). No es
/// `.searchable`: iOS 16 no deja esconder ése sin volver a crear la lista, que acababa arriba al entrar y salir de
/// «Ordenar». Sin shu: el cursor va del color del texto.
struct ListSearchField: View {
    @Binding var text: String
    let prompt: String
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .font(.body)
                .tint(Color.primary)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit { focused = false }
                .accessibilityAddTraits(.isSearchField)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.tertiary)
                        // El dibujo mide como en Android; la zona táctil, los 44 pt de siempre.
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, -13)
                .accessibilityLabel(L("Borrar"))
            }
        }
        .padding(.horizontal, 8)
        // 36 como en Android; crece con el tamaño de letra del sistema.
        .frame(minHeight: 36)
        // El mismo relleno que Android: `fill` de tokens.json (el relleno del sistema) al 45 % en claro y al 60 % en oscuro.
        .background(Color(uiColor: .systemFill).opacity(scheme == .dark ? 0.6 : 0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }
}

/// La celda sobre la que se está soltando algo para meterlo dentro (una carpeta). La lee `FolderCover`.
private struct DropIntoKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var dropInto: Bool {
        get { self[DropIntoKey.self] }
        set { self[DropIntoKey.self] = newValue }
    }
}

/// Cuadrícula de dos columnas de Playlists, de una carpeta y de Tus álbumes. Fuera de «Ordenar», tocar abre y
/// mantener pulsado abre el menú (`menu`). En «Ordenar» (`ordering`) sólo se arrastra: el dedo quieto 0,2 s levanta la
/// portada entera (deslizar antes desplaza la lista), la copia levantada sigue al dedo sin animación y deja su hueco
/// marcado, las demás se apartan, soltar sobre una carpeta (`canDropInto`) la mete dentro y cerca del borde de arriba o
/// de abajo la lista se desplaza sola (`OrderLift`). Tocar no hace nada. Igual que `ReorderGrid` en Android.
struct ReorderGrid<Item: Identifiable, Destination: View, Cell: View>: View {
    let items: [Item]
    let ordering: Bool
    let onMoved: ([Item.ID]) -> Void
    /// ¿Se puede soltar `arrastrado` dentro de `celda`? (carpetas; por defecto, nada es contenedor).
    var canDropInto: (Item.ID, Item.ID) -> Bool = { _, _ in false }
    /// ¿Se aparta `celda` al pasar `arrastrado` por encima? (las carpetas van siempre delante de las playlists).
    var canSwap: (Item.ID, Item.ID) -> Bool = { _, _ in true }
    var onDropInto: (Item.ID, Item.ID) -> Void = { _, _ in }
    /// Sacar de una carpeta (prompt 2-0b): la zona de arriba (sólo dentro de una carpeta), la portada que llega
    /// cogida desde una carpeta de debajo y a quién avisar de qué está cogido y si el dedo está en la zona.
    var leave: OrderLeave<Item.ID>? = nil
    var adopt: OrderAdopt<Item.ID>? = nil
    var onAdopted: () -> Void = {}
    var onLiftState: (_ lifted: Item.ID?, _ leaving: Bool) -> Void = { _, _ in }
    /// Menú propio al mantener pulsado (si no se da, nada).
    var menu: ((Item) -> [EntradaMenu])? = nil
    /// Entrar en la edición: si se da, mover el dedo sin soltar tras el menú entra y deja la portada cogida (DECISIONS 131).
    var onEditar: (() -> Void)? = nil
    @ViewBuilder let destination: (Item) -> Destination
    @ViewBuilder let cell: (Item) -> Cell
    @StateObject private var lift = OrderLift<Item.ID>()
    @GestureState private var pressing = false
    /// La portada o carpeta abierta con un toque (DECISIONS 122).
    @State private var abierta = Apertura<Item.ID>()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let columns = [GridItem(.flexible(), spacing: 16, alignment: .top), GridItem(.flexible(), spacing: 16, alignment: .top)]
    private let space = "order-grid"

    var body: some View {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let shown = lift.order.compactMap { byID[$0] }
        let list = shown.count == items.count ? shown : items
        Group {
            if ordering {
                // Sin pereza mientras se ordena: la portada cogida no puede desaparecer a mitad del gesto.
                OrderGridLayout { ForEach(list) { p in orderCell(p).id(p.id) } }
            } else {
                LazyVGrid(columns: columns, spacing: 22) {
                    ForEach(list) { p in
                        // Un toque abre; mantener pulsado sólo da el menú, aunque tarde (DECISIONS 122).
                        BotonEnlace(id: p.id, apertura: $abierta) { cell(p) }
                            .background(GeometryReader { g in
                                Color.clear.preference(key: OrderFrameKey<Item.ID>.self, value: [p.id: g.frame(in: .named(space))])
                            })
                            .menuPropio(activo: menu != nil, arrastre: onEditar == nil ? nil : { cogerDesdeMenu(p.id, $0) }) {
                                menu?(p) ?? []
                            }
                            .id(p.id)
                    }
                }
            }
        }
        // Fuera del LazyVGrid: dentro, iOS no hace caso a `.navigationDestination`.
        .destinoAbierto($abierta) { id in if let p = items.first(where: { $0.id == id }) { destination(p) } }
        .coordinateSpace(name: space)
        .background(OrderAnchorView(anchor: lift.anchor))
        .background(GeometryReader { g in
            let o = g.frame(in: .global).origin
            Color.clear
                .onAppear { lift.anchor.origen = o }
                .onChange(of: o) { lift.anchor.origen = $0 }
        })
        .onPreferenceChange(OrderFrameKey<Item.ID>.self) { lift.frames = $0; tryAdopt() }
        .overlay(alignment: .topLeading) { liftedCopy(byID) }
        .overlay(alignment: .topLeading) { if ordering { OrderDebugLabel(text: lift.debug) } }
        .overlay(alignment: .topLeading) { if ordering { OrderDebugLabel(text: wiggleLog(list.count), id: "orden-temblor") } }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, ordering ? 12 : 0)
        .onAppear { lift.order = items.map(\.id); lift.leave = ordering ? leave : nil; tryAdopt() }
        .onChange(of: items.map(\.id)) { ids in if lift.drag == nil { lift.order = ids }; tryAdopt() }
        .onChange(of: leave?.rect) { _ in lift.leave = ordering ? leave : nil }
        .onChange(of: adopt) { _ in tryAdopt() }
        .onChange(of: lift.drag?.id) { id in onLiftState(id, lift.leaving) }
        .onChange(of: lift.leaving) { on in onLiftState(lift.drag?.id, on) }
        .onChange(of: pressing) { on in if !on { finish() } }
        // Salir de «Ordenar» (o irse la pantalla) con una portada cogida la suelta donde está y guarda el orden.
        .onChange(of: ordering) { on in if !on { finish() } }
        .onDisappear { finish() }
    }

    /// Una celda en el modo «Ordenar»: no se toca; se coge con el dedo quieto y, mientras está levantada, en su sitio
    /// queda el hueco.
    private func orderCell(_ p: Item) -> some View {
        let lifted = lift.drag?.id == p.id
        let still = OrderWiggle.reduced(reduceMotion)
        return ZStack(alignment: .top) {
            // Tiemblan todas menos la cogida; con «Reducir movimiento», un borde en vez del temblor.
            cell(p).orderWiggle(!lifted && !still, seed: p.id.hashValue).opacity(lifted ? 0 : 1)
            if lifted { OrderHole() } else if still { OrderMark() }
        }
        .environment(\.dropInto, lift.drag?.into == p.id)
        .contentShape(Rectangle())
        .gesture(OrderGesture.lift(pressing: $pressing,
                                   onLift: { lift.lift(p.id, axis: .vertical, reduceMotion: reduceMotion, canDropInto: canDropInto, canSwap: canSwap) },
                                   // Sólo manda el dedo que la cogió (un segundo dedo en otra portada no la mueve).
                                   onMove: { if lift.drag?.id == p.id { lift.move(start: $0, now: $1) } },
                                   onEnd: finish))
        .background(GeometryReader { g in
            Color.clear.preference(key: OrderFrameKey<Item.ID>.self, value: [p.id: g.frame(in: .named(space))])
        })
    }

    /// La portada levantada, encima de la cuadrícula y en el sitio del dedo, sin animación.
    @ViewBuilder private func liftedCopy(_ byID: [Item.ID: Item]) -> some View {
        if let d = lift.drag, let item = byID[d.id], let r = d.slots[d.start] {
            cell(item)
                .frame(width: r.width, height: r.height, alignment: .top)
                .orderLifted(reduceMotion: reduceMotion)
                .opacity(d.into != nil ? 0.85 : 1)
                .offset(x: r.minX + lift.shift.width, y: r.minY + lift.shift.height)
                .accessibilityHidden(true)
        }
    }

    /// Para los tests de interfaz (`orden-temblor`): cuántas portadas tiemblan y cuántas llevan el borde.
    private func wiggleLog(_ count: Int) -> String {
        let moving = count - (lift.drag == nil ? 0 : 1)
        return OrderLog.wiggle(moving: moving, reduced: OrderWiggle.reduced(reduceMotion))
    }

    /// La portada que llega cogida desde una carpeta (prompt 2-0b): en cuanto está medida, se levanta bajo el dedo y
    /// sus movimientos llegan de `FingerTracker` (el gesto de SwiftUI empezó en la pantalla que se ha ido).
    /// Tras el menú, con el dedo moviéndose: a la edición, con la portada cogida por el centro bajo el dedo.
    private func cogerDesdeMenu(_ id: Item.ID, _ dedo: CGPoint) {
        let marco = lift.frames[id] ?? CGRect(x: 0, y: 0, width: 160, height: 200)
        // La cuadrícula se vuelve a crear al entrar en la edición (`.id(ordering)`): lo cogido espera fuera de ella.
        ArrastreDesdeMenu.shared.dejar(OrderAdopt(token: ArrastreDesdeMenu.shared.ficha(), key: id, finger: dedo,
                                                  grab: CGSize(width: marco.width / 2, height: marco.width / 2)))
        onEditar?()
    }

    private func tryAdopt(retries: Int = 40) {
        let delMenu = ArrastreDesdeMenu.shared.pendiente as? OrderAdopt<Item.ID>
        guard ordering, let a = adopt ?? delMenu, lift.drag == nil, lift.adoptedToken != a.token else { return }
        guard lift.adopt(a.key, finger: a.finger, grab: a.grab, reduceMotion: OrderWiggle.reduced(reduceMotion),
                         canDropInto: canDropInto, canSwap: canSwap) else {
            // Aún no está en la ventana o sin medir (la carpeta se está cerrando): otra vez dentro de un momento.
            if retries > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { tryAdopt(retries: retries - 1) } }
            return
        }
        lift.adoptedToken = a.token
        if delMenu?.token == a.token { ArrastreDesdeMenu.shared.pendiente = nil } else { onAdopted() }
        let grid = lift
        let following = FingerTracker.shared.follow(near: a.finger, onMove: { p in grid.move(start: .zero, now: p) },
                                                    onEnd: { cancelled in
                                                        if cancelled { grid.note("dedo-cancelado") }
                                                        finish()
                                                    })
        // El dedo ya se había levantado (o el sistema canceló el toque): se suelta donde ha quedado.
        if !following { lift.note("sin-dedo"); finish() }
    }

    private func finish() {
        guard let d = lift.end() else { return }
        if let into = d.into { onDropInto(d.id, into) }
        else if d.changed { onMoved(lift.order) }
    }
}

/// Sin álbumes todavía: qué es esto y cómo se llena.
private struct AlbumsEmptyView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "square.stack").font(.system(size: 40, weight: .regular)).foregroundStyle(.secondary)
            Text(L("Todavía no tienes álbumes")).font(.headline)
            Text(L("Busca un álbum o entra en un artista y pulsa «Añadir a Tus álbumes» o «Descargar todo»."))
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 40)
    }
}

struct ArtistsView: View {
    let artists: [ArtistGroup]
    @EnvironmentObject var library: Library
    @State private var query = ""
    /// «Todos» o «Siguiendo» (3.0, bloque 1). Sin canciones guardadas pero con seguidos, empieza en «Siguiendo».
    @State private var following: Bool? = Demo.current?.artistsFollowing == true ? true : nil
    /// Orden A-Z / Z-A con el botón de arriba a la derecha (Fase 3.1); mismo ajuste que Android.
    @AppStorage("artistsSort") private var sort = "az"

    private var showFollowing: Bool { following ?? (artists.isEmpty && !library.followedArtists.isEmpty) }

    var body: some View {
        let followed = library.followedArtists
        let ordered = artists.sorted { LocalSearch.fold($0.name) < LocalSearch.fold($1.name) }
        let shown = LocalSearch.filter(sort == "za" ? ordered.reversed() : ordered, query) { $0.name }
        let orderedFollowed = followed.sorted { LocalSearch.fold($0.name) < LocalSearch.fold($1.name) }
        let shownFollowed = LocalSearch.filter(sort == "za" ? orderedFollowed.reversed() : orderedFollowed, query) { $0.name }
        List {
            if !followed.isEmpty {
                HStack(spacing: 8) {
                    ChoiceChip(title: L("Todos"), on: !showFollowing) { withAnimation(.uiEaseOut(0.22)) { following = false } }
                    ChoiceChip(title: L("Siguiendo"), count: followed.count, on: showFollowing) {
                        withAnimation(.uiEaseOut(0.22)) { following = true }
                    }
                    Spacer(minLength: 0)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
            }
            if showFollowing {
                ForEach(shownFollowed) { a in
                    // Se abre su página directamente por su browseId, sin buscarlo por nombre.
                    NavigationLink {
                        ArtistView(artist: RemoteArtist(id: a.browseId, name: a.name, subtitle: "", thumbnail: a.thumbnail))
                    } label: {
                        artistRow(name: a.name, thumbnail: a.thumbnail, detail: followedSince(a))
                    }
                    .glassRow()
                }
            } else {
                ForEach(shown) { a in
                    // Al tocar se abre su perfil de YouTube Music (discografía completa); sin red o sin encontrarlo, sus canciones.
                    NavigationLink {
                        ArtistProfileLoader(name: a.name, songs: a.songs)
                    } label: {
                        artistRow(name: a.name, thumbnail: a.songs.first?.thumb(160), detail: songCount(a.songs.count))
                    }
                    .glassRow()
                }
            }
        }
        .overlay {
            if showFollowing {
                if shownFollowed.isEmpty && !followed.isEmpty { NoMatchesView(query: query) }
            } else if artists.isEmpty {
                Text(L("Guarda canciones para ver sus artistas")).foregroundStyle(.secondary)
            } else if shown.isEmpty { NoMatchesView(query: query) }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: L("Buscar artistas"))
        .scrollDismissesKeyboard(.interactively)
        .themed()
        .navigationTitle(L("Artistas"))
        .toolbar {
            if !artists.isEmpty || !followed.isEmpty {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { sort = sort == "za" ? "az" : "za" } label: {
                        Label(sort == "za" ? "Z-A" : "A-Z", systemImage: "textformat").labelStyle(.titleAndIcon)
                    }
                    .accessibilityLabel(sort == "za" ? L("Ordenar de la A a la Z") : L("Ordenar de la Z a la A"))
                }
            }
        }
        .miniPlayer()
    }

    private func artistRow(name: String, thumbnail: URL?, detail: String) -> some View {
        HStack(spacing: 12) {
            CoverImage(url: thumbnail)
                .frame(width: 46, height: 46)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.body.weight(.medium)).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    /// «Desde el 14 nov 2026» (o, si la copia no lo traía, «Siguiendo»).
    private func followedSince(_ a: FollowedArtist) -> String {
        guard a.since > 0 else { return L("Siguiendo") }
        let date = Date(timeIntervalSince1970: TimeInterval(a.since) / 1000)
        return L("Desde el {0}", date.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: I18n.current == "va" ? "ca" : I18n.current))))
    }
}

/// Perfil (YouTube Music) del artista con ese nombre; si no se encuentra o no hay red, sus canciones guardadas.
/// Desde «Tu música › Artistas» y desde la cabecera de un álbum (Fase 3.1), como `openArtistProfile` en Android.
struct ArtistProfileLoader: View {
    let name: String
    let songs: [Song]
    @State private var artist: RemoteArtist?
    @State private var done = false

    var body: some View {
        Group {
            if let artist { ArtistView(artist: artist) }
            else if done { SongListV11View(title: name, songs: songs) }
            else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).themed() }
        }
        .task {
            if !done { artist = await YTClient.findArtist(name); done = true }
        }
    }
}

// MARK: - Editor: nombre, foto, icono y color
/// El editor de una playlist (bloque N): lo cambiado no se guarda hasta «Guardar»; «Cerrar» con cambios pregunta
/// «¿Descartar los cambios?» (DECISIONS 127; como el editor de Android). Al quitar la foto sale «Volver a la original».
struct PlaylistEditor: View {
    let playlistID: UUID
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var icon: String?
    @State private var tint: Int?
    @State private var photo: PhotosPickerItem?
    @State private var nuevaFoto: Data?
    @State private var sinFoto = false
    @State private var conOriginal = false
    @State private var cargado = false
    @State private var moving = false

    private var playlist: Playlist? { library.playlists.first { $0.id == playlistID } }

    private func hayCambios(_ p: Playlist) -> Bool {
        name.trimmingCharacters(in: .whitespaces) != p.name || icon != p.icon || tint != p.tint
            || nuevaFoto != nil || conOriginal || (sinFoto && PlaylistArt.exists(p.id))
    }

    var body: some View {
        NavigationStack {
            if let p = playlist {
                let guardada = PlaylistArt.exists(p.id)
                let hayFoto = nuevaFoto != nil || conOriginal || (guardada && !sinFoto)
                Form {
                    Section {
                        HStack {
                            Spacer()
                            Group {
                                if let nuevaFoto, let img = UIImage(data: nuevaFoto) {
                                    Image(uiImage: img).resizable().scaledToFill()
                                } else if conOriginal, let img = UIImage(contentsOfFile: PlaylistArt.urlOriginal(p.id).path) {
                                    Image(uiImage: img).resizable().scaledToFill()
                                } else {
                                    PlaylistCover(playlist: { var c = p; c.icon = icon; c.tint = tint; return c }(),
                                                  size: 150, sinFoto: sinFoto)
                                }
                            }
                            .frame(width: 150, height: 150)
                            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.playlistCard, style: .continuous))
                            Spacer()
                        }
                        .listRowBackground(Color.clear)
                    }
                    Section(L("Nombre")) {
                        TextField(L("Nombre"), text: $name)
                    }
                    // Carpeta (3.0, bloque 1): dónde está y «Mover a…». Los álbumes no van en carpetas.
                    if p.album == nil {
                        Section(L("Carpeta")) {
                            Button { moving = true } label: {
                                HStack {
                                    Text(PlaylistFolders.path(p.folder, in: library.folders).map(\.name).joined(separator: " › ").nilIfEmpty ?? L("Ninguna"))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                                }
                            }
                            .accessibilityHint(L("Mover a otra carpeta"))
                        }
                    }
                    Section {
                        PhotosPicker(selection: $photo, matching: .images) {
                            Label(hayFoto ? L("Cambiar foto") : L("Elegir foto"), systemImage: "photo.on.rectangle")
                        }
                        if hayFoto {
                            Button(role: .destructive) { nuevaFoto = nil; conOriginal = false; sinFoto = true } label: {
                                Label(L("Quitar foto"), systemImage: "trash")
                            }
                        } else if PlaylistArt.hayOriginal(p.id) || guardada {
                            Button {
                                // Sin guardar aún nada, la original puede ser la que sigue puesta: basta con deshacer «Quitar».
                                if guardada && !PlaylistArt.hayOriginal(p.id) { sinFoto = false } else { conOriginal = true; sinFoto = false }
                            } label: { Label(L("Volver a la original"), systemImage: "arrow.uturn.backward") }
                            .foregroundStyle(.primary)
                        }
                    } header: { Text(L("Foto")) } footer: {
                        Text(L("Si hay foto se muestra en lugar del icono."))
                    }
                    Section(L("Icono")) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 10) {
                            Button { icon = nil } label: {
                                Image(systemName: "square.grid.2x2")
                                    .frame(width: 42, height: 42)
                                    .background(Circle().fill(.tint).opacity(icon == nil ? 0.25 : 0))
                            }
                            .accessibilityLabel(L("Sin icono"))
                            .accessibilityAddTraits(icon == nil ? .isSelected : [])
                            ForEach(PlaylistStyle.icons, id: \.self) { i in
                                Button { icon = i } label: {
                                    Image(systemName: i)
                                        .frame(width: 42, height: 42)
                                        .background(Circle().fill(.tint).opacity(icon == i ? 0.25 : 0))
                                }
                                .accessibilityAddTraits(icon == i ? .isSelected : [])
                            }
                        }
                        .buttonStyle(.plain)
                        .font(.title3)
                    }
                    Section(L("Color")) {
                        HStack(spacing: 10) {
                            ForEach(PlaylistStyle.palettes.indices, id: \.self) { i in
                                Button { tint = i } label: {
                                    Circle().fill(PlaylistStyle.gradient(i))
                                        .frame(width: 30, height: 30)
                                        .overlay(Circle().strokeBorder(.primary, lineWidth: (tint ?? 1) == i ? 2.5 : 0))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .sheet(isPresented: $moving) { MoveToFolderSheet(item: .playlist(p.id)) }
                .navigationTitle(L("Editar playlist"))
                .navigationBarTitleDisplayMode(.inline)
                .interactiveDismissDisabled(hayCambios(p))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L("Cerrar")) { if hayCambios(p) { AppAlert.descartar { dismiss() } } else { dismiss() } }
                            .foregroundStyle(.primary)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("Guardar")) { guardar(p) }.fontWeight(.semibold).disabled(!hayCambios(p))
                    }
                }
                .onAppear {
                    guard !cargado else { return }
                    cargado = true
                    name = p.name; icon = p.icon; tint = p.tint
                }
                .onChange(of: photo) { item in
                    Task {
                        if let data = try? await item?.loadTransferable(type: Data.self) {
                            nuevaFoto = data; sinFoto = false; conOriginal = false
                        }
                    }
                }
            }
        }
    }

    private func guardar(_ p: Playlist) {
        let n = name.trimmingCharacters(in: .whitespaces)
        library.update(p.id) {
            if !n.isEmpty { $0.name = n }
            $0.icon = icon
            $0.tint = tint
        }
        if let nuevaFoto { library.setCover(nuevaFoto, for: p.id) }
        else if conOriginal { library.restoreCover(p.id) }
        else if sinFoto && PlaylistArt.exists(p.id) { library.setCover(nil, for: p.id) }
        dismiss()
    }
}

// MARK: - Importar desde Apple Music
/// Copia de la biblioteca como archivo (library.json) para el selector de archivos del sistema.
struct LibraryBackup: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct ImportView: View {
    @Environment(\.accentFill) private var accentFill
    @Environment(\.onAccent) private var onAccent
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) private var dismiss
    @State private var link = ""
    @State private var localLists: [AMPlaylist]?
    @State private var status: Status = .idle
    @State private var errorText: String?
    @State private var notice: String?
    @State private var importingBackup = false
    @State private var exportingBackup = false
    @State private var backup = LibraryBackup(data: Data())
    /// Qué archivo se está eligiendo (un solo selector por vista: con varios, SwiftUI sólo presenta uno).
    @State private var fileMode: FileMode = .library
    @State private var job: ImportJob?
    @State private var pending = ImportJob.pending()
    @State private var simpLists: [SimpPlaylist] = []

    enum FileMode { case library, csv, simpMusic, audio }

    enum Status: Equatable {
        case idle
        case reading
        case matching(name: String, done: Int, total: Int)
        /// Resumen de una importación con emparejado: lo bueno, lo dudoso y lo que no se encontró.
        case review
        /// Playlists de una copia de SimpMusic para elegir cuáles traer.
        case simpPick
        case finished(title: String, detail: String)
    }

    private var busy: Bool {
        switch status {
        case .reading, .matching: return true
        default: return false
        }
    }

    /// La hoja se abre en la lista (`ImportView(inicio:)` lo cambia sólo en las capturas).
    @State private var path: [PasoImportar] = []
    var inicio: [PasoImportar] = []
    /// Sólo capturas (90f, 90g): el resumen del final o un error ya puestos.
    var resumenInicial: (String, String)? = nil
    var errorInicial: String? = nil
    @State private var listo = false

    /// Explícito: con propiedades privadas el de miembros no se ve desde otros archivos (las capturas lo usan).
    init(inicio: [PasoImportar] = [], resumenInicial: (String, String)? = nil, errorInicial: String? = nil) {
        self.inicio = inicio; self.resumenInicial = resumenInicial; self.errorInicial = errorInicial
    }

    var body: some View {
        NavigationStack(path: $path) {
            Form { raiz }
                .hojaConTema()
                .navigationTitle(L("Importar música"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .navigationBarLeading) { BotonAtras().disabled(busy) } }
                .navigationDestination(for: PasoImportar.self) { paso in
                    switch paso {
                    case .guia(let o):
                        Form { GuiaImportar(o: o) { path = []; abrir(o) } }
                            .hojaConTema()
                            .navigationTitle(L("Cómo se hace")).navigationBarTitleDisplayMode(.inline)
                    case .enlace(let o):
                        Form { enlace(o) }
                            .hojaConTema()
                            .navigationTitle(o.titulo).navigationBarTitleDisplayMode(.inline)
                    }
                }
        }
        .interactiveDismissDisabled(busy)
        // Un solo selector para todo (con varios, SwiftUI sólo presenta uno): la música propia elige varios a la vez.
        .fileImporter(isPresented: $importingBackup, allowedContentTypes: tiposArchivo, allowsMultipleSelection: fileMode == .audio) { result in
            let uno = result.map { $0.first }.flatMap { u -> Result<URL, Error> in u.map { .success($0) } ?? .failure(CocoaError(.userCancelled)) }
            switch fileMode {
            case .library: importBackup(uno)
            case .csv: importCSV(uno)
            case .simpMusic: importSimpFile(uno)
            case .audio:
                // Al volver del selector con archivos, la hoja se cierra: la cápsula de arriba dice cómo va.
                if case .success(let urls) = result, !urls.isEmpty { LocalMusic.shared.anadir(urls, library: library); dismiss() }
            }
        }
        .background {
            Color.clear.fileExporter(isPresented: $exportingBackup, document: backup, contentType: .json,
                                     defaultFilename: "pear-music-library.json") { result in
                errorText = nil; notice = nil
                switch result {
                case .success: notice = L("Biblioteca exportada.")
                case .failure(let e) where (e as NSError).code == NSUserCancelledError: break
                case .failure: errorText = L("No se pudo exportar la biblioteca.")
                }
            }
        }
        .onAppear {
            guard !listo else { return }
            listo = true; path = inicio
            if let r = resumenInicial { status = .finished(title: r.0, detail: r.1) }
            errorText = errorInicial
        }
    }

    private var tiposArchivo: [UTType] {
        switch fileMode {
        case .library: return [.json]
        case .csv: return [.commaSeparatedText, .plainText]
        case .simpMusic: return [.zip, .data]
        case .audio: return tiposAudio
        }
    }

    /// Lo que hace cada opción de la lista (o «Hacerlo ahora» de su guía).
    private func abrir(_ o: Origen) {
        errorText = nil; notice = nil
        switch o {
        case .dispositivo: fileMode = .audio; importingBackup = true
        case .appleMusic, .spotify, .youTube: link = ""; path = [.enlace(o)]
        case .simpMusic: fileMode = .simpMusic; importingBackup = true
        case .csv: fileMode = .csv; importingBackup = true
        case .copia: fileMode = .library; importingBackup = true
        }
    }

    @ViewBuilder private var raiz: some View {
        switch status {
        case .review:
            if let job {
                ImportReviewSections(job: job, onCancel: { job.discard(); self.job = nil; status = .idle }) { songs, left in
                    Task { await create(job.playlist, songs: songs, left: left) }
                }
            }
        case .simpPick:
            SimpMusicPickSections(lists: simpLists, onCancel: { status = .idle }) { chosen in
                Task { await importSimp(chosen) }
            }
        case .matching(let name, let done, let total):
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("Importando «{0}»", name)).font(.headline)
                    ProgressView(value: Double(done), total: Double(max(total, 1)))
                    Text(L("Buscando en YouTube Music… {0} de {1}", done, total))
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                .padding(.vertical, 4)
            } footer: { Text(L("Puedes cerrar la app: al volver, la importación sigue donde se quedó.")) }
            .filaDeHoja()
        case .finished(let title, let detail):
            // El resumen: la mascota «con cascos» y «Listo», el único shu (DECISIONS 113).
            ResultadoHoja(pose: "con-cascos", titulo: title, detalle: detail, boton: L("Listo"), id: "listoImportar") { dismiss() }
        case .reading:
            Section { HStack { ProgressView(); Text(L("Leyendo la playlist…")).padding(.leading, 8) } }.filaDeHoja()
        case .idle:
            if let p = pending {
                Section {
                    LabeledContent("«\(p.playlist.name)»", value: "\(p.results.count) de \(p.playlist.tracks.count)")
                    Button(L("Continuar")) { match(p) }
                    Button(L("Descartar"), role: .destructive) { p.discard(); pending = nil }
                } header: { Text(L("Sin terminar")) } footer: { Text(L("Se cortó a medias; sigue donde se quedó.")) }
                .filaDeHoja()
            }
            ListaImportar(elegir: abrir, guia: { path = [.guia($0)] }, activa: !busy)
        }
        if let notice { TarjetaAviso(texto: notice, icono: "checkmark.circle.fill", tinte: .green) }
        if let errorText {
            TarjetaAviso(texto: errorText, icono: "exclamationmark.triangle.fill", tinte: .orange).accessibilityIdentifier("errorImportar")
        }
    }

    /// El paso de un enlace: Apple Music, Spotify o YouTube Music.
    @ViewBuilder private func enlace(_ o: Origen) -> some View {
        Section {
            // String y no LocalizedStringKey: como Markdown, la URL salía en azul como un enlace.
            TextField(String(o == .appleMusic ? L("Enlace de Apple Music") : o == .spotify ? L("Enlace de Spotify") : L("Enlace de YouTube Music")), text: $link)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("campoEnlace")
            HStack {
                Button { link = UIPasteboard.general.string ?? link } label: { Label(L("Pegar"), systemImage: "doc.on.clipboard") }
                    .buttonStyle(PillButtonStyle(prominent: false)).fixedSize()
                Spacer()
                Button { importar(o) } label: { Label(L("Importar"), systemImage: "square.and.arrow.down") }
                    .buttonStyle(PillButtonStyle(prominent: true)).fixedSize()
                    .disabled(link.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                    .accessibilityIdentifier("botonImportar")
            }
            .buttonStyle(.plain)
        } footer: {
            Text(o == .appleMusic ? L("Abre la playlist → ⋯ → Compartir → Copiar enlace. Tiene que ser pública.")
                 : o == .spotify ? L("Abre la playlist → ⋯ → Compartir → Copiar enlace. Llegan hasta unas 100 canciones.")
                 : L("Abre la playlist o el álbum → Compartir → Copiar enlace. Pública u oculta."))
        }
        .filaDeHoja()
        .disabled(busy)
        if o == .spotify {
            Section {
                Button { fileMode = .csv; importingBackup = true } label: { Label(L("Elegir el archivo de Exportify"), systemImage: "doc.text").foregroundStyle(.tint) }
            } footer: { Text(L("Para listas más largas: el archivo .csv de exportify.app trae todas las canciones y las empareja mejor. El ⓘ te dice cómo.")) }
            .filaDeHoja()
            .disabled(busy)
        }
        if o == .appleMusic {
            // Sólo en iOS: las playlists de la app Música de este iPhone (diferencia de siempre, docs/ARCHITECTURE.md).
            Section {
                if let lists = localLists {
                    if lists.isEmpty { Text(L("No hay playlists en la biblioteca de este iPhone.")).foregroundStyle(.secondary) }
                    ForEach(lists) { pl in
                        Button { path = []; Task { await importPlaylist(pl) } } label: {
                            HStack(spacing: 12) {
                                GradientIcon(systemName: "music.note.list", palette: 0, size: 38)
                                VStack(alignment: .leading) {
                                    Text(pl.name).foregroundStyle(.primary)
                                    Text(songCount(pl.tracks.count)).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } else {
                    Button { Task { await loadLocal() } } label: { Label(L("Ver mis playlists"), systemImage: "music.note.house") }
                }
            } header: { Text(L("Desde la app Música de este iPhone")) } footer: {
                Text(L("Lee las playlists de tu biblioteca (necesita «Sincronizar biblioteca» activado en Ajustes → Música)."))
            }
            .filaDeHoja()
            .disabled(busy)
        }
        if let errorText {
            TarjetaAviso(texto: errorText, icono: "exclamationmark.triangle.fill", tinte: .orange).accessibilityIdentifier("errorImportar")
        }
    }

    /// «Importar» del paso del enlace. YouTube Music llega exacta, sin emparejar; un álbum va a «Tus álbumes».
    private func importar(_ o: Origen) {
        let l = link.trimmingCharacters(in: .whitespacesAndNewlines)
        errorText = nil
        if o == .youTube || YouTubeImport.esDeYouTube(l) {
            let e: YouTubeImport.Enlace
            do {
                guard let x = try YouTubeImport.leer(l) else {
                    errorText = L("Ese enlace no es de YouTube Music. Copia el de una playlist o un álbum (Compartir › Copiar enlace).")
                    return
                }
                e = x
            } catch { errorText = error.localizedDescription; return }
            path = []
            status = .reading
            Task {
                do {
                    let r = try await YouTubeImport.traer(e)
                    var cover: Data?
                    if let u = r.portada { cover = try? await URLSession.shared.data(from: u).0 }
                    library.importPlaylist(name: r.nombre, songs: r.canciones, cover: cover, album: r.album)
                    status = .finished(title: L("«{0}» importada", r.nombre),
                                       detail: L("{0} canciones, iguales que en YouTube Music. Ya está en tu Biblioteca; no se ha descargado nada.", r.canciones.count))
                } catch {
                    status = .idle
                    path = [.enlace(o)]
                    errorText = (error as? YouTubeImport.NoSePuede)?.mensaje ?? L("No se pudo leer el enlace. Comprueba tu conexión y vuelve a intentarlo.")
                }
            }
            return
        }
        path = []
        // Si no se puede leer, se vuelve al paso del enlace con el error (como Android).
        Task { await importLink(); if status == .idle && errorText != nil { path = [.enlace(o)] } }
    }

    private func importBackup(_ result: Result<URL, Error>) {
        errorText = nil; notice = nil
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let added = try? library.importData(data) else {
            errorText = L("No se pudo leer ese archivo de biblioteca.")
            return
        }
        notice = L("Importado: {0} favoritas y {1} playlists nuevas.", added.favorites, added.playlists)
    }

    private func importLink() async {
        errorText = nil
        status = .reading
        do {
            let pl = SpotifyImporter.isSpotify(link) ? try await SpotifyImporter.fetchPublic(link) : try await AppleMusicImporter.fetchPublic(link)
            match(ImportJob(playlist: pl))
        } catch {
            status = .idle
            errorText = error.localizedDescription
        }
    }

    /// Empareja (o sigue emparejando) y enseña el resumen para revisar.
    private func match(_ j: ImportJob) {
        job = j
        pending = nil
        errorText = nil
        let pl = j.playlist
        status = .matching(name: pl.name, done: j.results.count, total: pl.tracks.count)
        Task {
            await ImportMatcher.matchAll(j) { done in status = .matching(name: pl.name, done: done, total: pl.tracks.count) }
            status = .review
        }
    }

    private func create(_ pl: AMPlaylist, songs: [Song], left: [AMTrack] = []) async {
        var cover: Data?
        if let url = pl.artwork { cover = try? await URLSession.shared.data(from: url).0 }
        let id = library.importPlaylist(name: pl.name, songs: songs, cover: cover)
        // Las que no se añaden quedan en la playlist para volver a buscarlas («Sin añadir»).
        PendingImports.shared.set(id.uuidString, left)
        job?.discard()
        job = nil
        status = .finished(title: L("«{0}» importada", pl.name),
                           detail: L("{0} de {1} canciones. Ya está en tu Biblioteca; no se ha descargado nada (usa «Descargar todo» si la quieres sin conexión).", songs.count, pl.tracks.count)
                               + (left.isEmpty ? "" : L(" Las {0} que faltan quedan en la playlist, en «Sin añadir», para buscarlas otra vez.", left.count)))
    }

    private func importCSV(_ result: Result<URL, Error>) {
        errorText = nil; notice = nil
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let text = String(decoding: try Data(contentsOf: url), as: UTF8.self)
            match(ImportJob(playlist: try ExportifyCSV.parse(fileName: url.lastPathComponent, text: text)))
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func importSimpFile(_ result: Result<URL, Error>) {
        errorText = nil; notice = nil
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let lists = try SimpMusicBackup.read(url)
            guard !lists.isEmpty else { errorText = L("La copia no tiene playlists."); return }
            simpLists = lists
            status = .simpPick
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func importSimp(_ chosen: [SimpPlaylist]) async {
        for l in chosen {
            var cover: Data?
            if let url = l.cover { cover = try? await URLSession.shared.data(from: url).0 }
            library.importPlaylist(name: l.name, songs: l.songs, cover: cover)
        }
        status = .finished(title: chosen.count == 1 ? L("Playlist importada") : L("{0} playlists importadas", chosen.count),
                           detail: L("{0} canciones, iguales que en SimpMusic. No se ha descargado nada.", chosen.reduce(0) { $0 + $1.songs.count }))
    }

    private func loadLocal() async {
        errorText = nil
        guard await AppleMusicImporter.requestLibraryAccess() else {
            errorText = AppleMusicImporter.Failure.denied.localizedDescription
            return
        }
        localLists = AppleMusicImporter.libraryPlaylists()
    }

    private func importPlaylist(_ pl: AMPlaylist) async {
        match(ImportJob(playlist: pl))
    }

}

// MARK: - Revisar una importación
/// Cuántas encajan, cuántas hay que revisar y cuántas no se encontraron. Lo dudoso no se elige solo: se toca y
/// se escoge entre los candidatos (o «Ninguna»). Igual que `ImportReview` en Android.
struct ImportReviewSections: View {
    @ObservedObject var job: ImportJob
    let onCancel: () -> Void
    let onCreate: ([Song], [AMTrack]) -> Void
    @State private var picks: [Int: Song?] = [:]
    @State private var open: Int?

    private var matches: [TrackMatch] {
        job.playlist.tracks.indices.map { job.results[$0] ?? TrackMatch(track: job.playlist.tracks[$0], choice: nil, confidence: .none, candidates: []) }
    }

    private func chosen(_ i: Int) -> Song? { picks.keys.contains(i) ? picks[i]! : matches[i].choice }

    var body: some View {
        let all = matches
        let good = all.filter { $0.confidence == .good }.count
        let review = all.indices.filter { all[$0].confidence == .review }
        let none = all.indices.filter { all[$0].confidence == .none }
        var seen = Set<String>()
        let songs = all.indices.compactMap(chosen).filter { seen.insert($0.id).inserted }

        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("{0} bien · {1} para revisar · {2} no encontradas", good, review.count, none.count)).font(.headline)
                Text(review.isEmpty && none.isEmpty ? L("Todas encajan con su versión en YouTube Music.")
                     : L("Toca las dudosas para elegir la versión correcta. Las que dejes sin elegir no se añaden."))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        } header: { Text("«\(job.playlist.name)»") }

        rows(L("Para revisar"), review, all)
        rows(L("No encontradas"), none, all)

        Section {
            Button { onCreate(songs, all.indices.filter { chosen($0) == nil }.map { all[$0].track }) } label: { Text(L("Crear playlist con {0}", songCount(songs.count))).frame(maxWidth: .infinity) }
                .buttonStyle(PillButtonStyle(prominent: true))
                .disabled(songs.isEmpty)
            Button(role: .cancel, action: onCancel) { Text(L("Cancelar")).frame(maxWidth: .infinity) }
                .buttonStyle(PillButtonStyle(prominent: false))
        }
        .listRowBackground(Color.clear)
    }

    @ViewBuilder private func rows(_ title: String, _ indices: [Int], _ all: [TrackMatch]) -> some View {
        if !indices.isEmpty {
            Section(title) {
                ForEach(indices, id: \.self) { i in
                    let m = all[i]
                    let pick = chosen(i)
                    Button {
                        if !m.candidates.isEmpty { withAnimation(.uiEaseOut(0.2)) { open = open == i ? nil : i } }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.track.title).foregroundStyle(.primary)
                            Text(Self.line(m.track)).font(.footnote).foregroundStyle(.secondary)
                            Text(pick.map { "→ \($0.title) · \($0.artist)" } ?? (m.candidates.isEmpty ? L("Sin resultados") : L("Sin elegir")))
                                .font(.footnote).foregroundStyle(pick == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                        }
                    }
                    if open == i {
                        ForEach(Array(m.candidates.enumerated()), id: \.offset) { j, c in
                            Button { picks[i] = c.song; open = nil } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(c.song.title).foregroundStyle(.primary)
                                        Text(c.song.artist + (j == 0 ? L(" · más probable") : "")).font(.footnote).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if pick?.id == c.song.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                                }
                            }
                            .padding(.leading, 12)
                        }
                        Button { picks[i] = .some(nil); open = nil } label: {
                            HStack {
                                Text(L("Ninguna (no añadir)")).foregroundStyle(.secondary)
                                Spacer()
                                if pick == nil { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                        .padding(.leading, 12)
                    }
                }
            }
        }
    }

    static func line(_ t: AMTrack) -> String {
        let d = Int(t.duration)
        return [t.artist.isEmpty ? nil : t.artist, d > 0 ? String(format: "%d:%02d", d / 60, d % 60) : nil].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Elegir qué playlists de SimpMusic traer (todas marcadas al principio).
struct SimpMusicPickSections: View {
    let lists: [SimpPlaylist]
    let onCancel: () -> Void
    let onImport: ([SimpPlaylist]) -> Void
    @State private var selected: Set<UUID> = []
    @State private var ready = false

    var body: some View {
        Section {
            ForEach(lists) { l in
                Button {
                    if selected.contains(l.id) { selected.remove(l.id) } else { selected.insert(l.id) }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l.name).foregroundStyle(.primary)
                            Text(songCount(l.songs.count)).font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if selected.contains(l.id) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                    }
                }
                .disabled(l.songs.isEmpty)
            }
        } header: { Text(L("Copia de SimpMusic")) } footer: {
            Text(L("Las canciones ya son de YouTube Music: llegan exactas, sin buscar. No se descarga nada."))
        }
        .onAppear {
            guard !ready else { return }
            ready = true
            selected = Set(lists.filter { !$0.songs.isEmpty }.map(\.id))
        }

        Section {
            Button { onImport(lists.filter { selected.contains($0.id) }) } label: {
                Text(selected.count == 1 ? L("Importar 1 playlist") : L("Importar {0} playlists", selected.count)).frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle(prominent: true))
            .disabled(selected.isEmpty)
            Button(role: .cancel, action: onCancel) { Text(L("Cancelar")).frame(maxWidth: .infinity) }
                .buttonStyle(PillButtonStyle(prominent: false))
        }
        .listRowBackground(Color.clear)
    }
}

/// Lo cogido desde el menú propio mientras la pantalla entra en la edición (bloque N, DECISIONS 131): la cuadrícula
/// nueva lo recoge (`tryAdopt`) y el dedo sigue con ello. Caduca en 2 s por si nadie lo recoge.
@MainActor
final class ArrastreDesdeMenu {
    static let shared = ArrastreDesdeMenu()
    var pendiente: Any?
    private var cuenta = 0
    /// Fichas negativas: no chocan con las de sacar de una carpeta (`OrderHandoff`, que cuentan desde 1).
    func ficha() -> Int { cuenta += 1; return -cuenta }
    func dejar(_ a: Any) {
        pendiente = a
        let n = cuenta
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in if self?.cuenta == n { self?.pendiente = nil } }
    }
}
