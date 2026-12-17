import SwiftUI

// MARK: - Biblioteca «Nueva 1.1»
// Lo primero que se ve son los Fijados: un carrusel de portadas grandes que se ordena arrastrando
// (x.1.1; antes eran las playlists, que ahora están sólo en la carpeta de «Tu música»). Debajo, el
// resto de la música en filas sobrias. Dentro de una playlist cada canción lleva sus propios botones de favorito y
// descarga, y un anillo de puntos muestra cuánta de la lista está disponible sin conexión.

// MARK: Helpers de plataforma
/// `contentMargins` y el ajuste al soltar el carrusel son de iOS 17; en iOS 16 se usa padding clásico.
private var carouselUsesMargins: Bool {
    if #available(iOS 17.0, *) { return true }
    return false
}

private extension View {
    @ViewBuilder func carouselScroll(inset: CGFloat) -> some View {
        if #available(iOS 17.0, *) {
            self.contentMargins(.horizontal, inset, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
        } else {
            self
        }
    }

    @ViewBuilder func carouselLayout() -> some View {
        if #available(iOS 17.0, *) { self.scrollTargetLayout() } else { self }
    }

    /// Las tarjetas lejos del centro se atenúan y encogen un poco al desplazar (iOS 17+).
    @ViewBuilder func carouselFade() -> some View {
        if #available(iOS 17.0, *) {
            self.scrollTransition(axis: .horizontal) { content, phase in
                content
                    .opacity(phase.isIdentity ? 1 : 0.55)
                    .scaleEffect(phase.isIdentity ? 1 : 0.93)
            }
        } else {
            self
        }
    }
}

// MARK: - Listas inteligentes
enum SmartList: String, Identifiable {
    case downloads, favorites
    var id: String { rawValue }

    var title: String {
        switch self {
        case .downloads: return L("Descargadas")
        case .favorites: return L("Favoritos")
        }
    }
    var symbol: String {
        switch self {
        case .downloads: return "arrow.down"
        case .favorites: return "heart.fill"
        }
    }
    /// Índice en `PlaylistStyle.palettes`.
    var palette: Int {
        switch self {
        case .downloads: return 2
        case .favorites: return 0
        }
    }
}

/// Portada de una lista inteligente: degradado de color con el glifo grande.
struct SmartCover: View {
    let kind: SmartList
    var size: CGFloat?

    var body: some View {
        Rectangle()
            .fill(PlaylistStyle.gradient(kind.palette))
            .overlay(
                Image(systemName: kind.symbol)
                    .font(.system(size: (size ?? 180) * 0.34, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
            )
            .aspectRatio(1, contentMode: .fit)
    }
}

// MARK: - Anillo de puntos
/// Un punto por cada 1/`dots` de la lista: los iluminados son la parte descargada.
struct DotRing: View {
    var lit: Double
    var dots = 72
    var diameter: CGFloat
    var tint: Color

    var body: some View {
        ZStack {
            ForEach(0..<dots, id: \.self) { i in
                let on = Double(i) / Double(dots) < lit
                Circle()
                    .fill(on ? tint : Color.primary.opacity(0.2))
                    .frame(width: on ? 5 : 3.5, height: on ? 5 : 3.5)
                    .offset(y: -diameter / 2)
                    .rotationEffect(.degrees(Double(i) / Double(dots) * 360))
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

// MARK: - Pantalla principal
struct LibraryV11View: View {
    @Environment(\.espacioZoom) private var zoomNS
    @EnvironmentObject var library: Library
    @EnvironmentObject var downloads: DownloadStore
    @EnvironmentObject var player: Player
    @EnvironmentObject var jam: JamService
    /// La playlist recién creada: se abre para que se vea que existe y añadirle canciones (paso B; DECISIONS 40).
    @State private var created: UUID?
    @State private var showImport = false
    @State private var showSettings = false
    @State private var editing: Playlist?

    private let inset: CGFloat = 20

    private static func artists(_ songs: [Song]) -> [ArtistGroup] {
        Dictionary(grouping: songs) { primaryArtist($0.artist) }
            .map { ArtistGroup(name: $0.key, songs: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    @AppStorage("musicOrder") private var musicRaw = ""
    /// Las secciones de «Tu música» escondidas en «Editar categorías» (de cada móvil, como `musicHidden` de Android).
    @AppStorage("musicHidden") private var hiddenRaw = ""
    @ObservedObject private var musica = LocalMusic.shared
    @State private var editingMusic = Demo.current?.musicEditing == true
    /// Fijados se está ordenando: «Ordenar» de «Tu música» no se dibuja (un solo shu; DECISIONS 42).
    @State private var pinnedOrdering = false
    /// Apartado que se arrastra por su asa, lo que lleva recorrido desde su sitio y el alto de una fila.
    @State private var dragKey: String?
    @State private var dragOffset: CGFloat = 0
    @State private var dragBase: CGFloat = 0
    @State private var musicRowHeight: CGFloat = 63
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Una sola pasada por redibujado: la lista completa se reutiliza en cabecera y filas.
        let songs = library.allSongs(including: downloads.songs)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    header(songs)
                    // Fijados (x.1.1): en el sitio del antiguo carrusel de Playlists, con portadas igual de grandes.
                    // Las playlists están ya sólo en la carpeta de «Tu música».
                    PinnedCarousel(ordering: $pinnedOrdering, musicOrdering: editingMusic)
                    musicSection(songs)
                }
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
            .themed()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: Binding(get: { created != nil }, set: { if !$0 { created = nil } })) {
                if let created { PlaylistV11View(playlistID: created) }
            }
            .sheet(isPresented: $showImport) { ImportView().creceDesde(OrigenZoom.importar, zoomNS) }
            .ajustesAPantallaCompleta($showSettings)
            .sheet(item: $editing) { PlaylistEditor(playlistID: $0.id) }
            .demoRoute(.favorites) { SmartListV11View(kind: .favorites) }
            .demoRoute(.downloads) { SmartListV11View(kind: .downloads) }
            .demoRoute(.playlists) { PlaylistsListView() }
            .demoRoute(.folder) { PlaylistsListView(folderID: Demo.folderID) }
            .demoRoute(.artists) { ArtistsView(artists: Self.artists(songs)) }
            .demoRoute(.musicaPropia) { LocalMusicView() }
            .demoRoute(.mezcla) { PlaylistV11View(playlistID: UUID(uuidString: "0000000E-0000-4000-8000-000000000085")!) }
            // «Ver» del aviso del final de añadir música propia.
            .navigationDestination(isPresented: $musica.abrirPantalla) { LocalMusicView() }
            .destinosIrA(TabOrder.library)
            .miniPlayer()
        }
    }

    // MARK: Cabecera
    private func header(_ songs: [Song]) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Biblioteca")).displayTitle(40)
                Text(summary(songs)).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            if editingMusic || pinnedOrdering {
                // Editando, en el sitio del + y del ⋯ va «Hecho» (bloque N; el único color del modo).
                Button(L("Hecho")) { withAnimation(reduceMotion ? nil : .uiEaseOut(0.25)) { editingMusic = false; pinnedOrdering = false } }
                    .font(.body.weight(.semibold))
                    .frame(minWidth: 96, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("bibliotecaHecho")
            } else {
                BotonMenuPropio(entradas: {
                    [
                        .accion(AccionMenu(L("Nueva playlist"), icono: "plus.rectangle.on.rectangle") {
                            NamePrompt.ask(L("Nueva playlist")) { created = library.createPlaylist($0) }
                        }),
                        .accion(AccionMenu(L("Nueva carpeta"), icono: "folder.badge.plus") { NamePrompt.ask(L("Nueva carpeta")) { library.createFolder($0) } }),
                        // Un solo botón para traer música (3-E bis): abre la hoja «Importar música».
                        .accion(AccionMenu(L("Importar música"), icono: "square.and.arrow.down") { showImport = true }),
                        .raya,
                        // El Jam crece desde este mismo + (como «Importar música»), no desde el botón de Inicio, que aquí no se ve.
                        .accion(AccionMenu(L("Jam con amigos"), icono: "person.3") { jam.abrir(desde: OrigenZoom.importar) }),
                    ]
                }) {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(ThemeSurface(radius: 22))
                        .clipShape(Circle())
                        .foregroundStyle(.tint)
                }
                .origenZoom(OrigenZoom.importar)
                .accessibilityLabel(L("Añadir playlist"))
                // ⋯ de Biblioteca (bloque N): editar Fijados y «Tu música», y las mismas pantallas que el ⋯ de Inicio.
                BotonMenuPropio(entradas: {
                    let hayFijados = library.playlists.contains { $0.pinned == true } || library.folders.contains(where: \.pinned)
                    return [
                        .accion(AccionMenu(L("Editar fijados"), icono: "pin", activa: hayFijados) {
                            withAnimation(reduceMotion ? nil : .uiEaseOut(0.25)) { editingMusic = false; pinnedOrdering = true }
                        }),
                        .accion(AccionMenu(L("Editar categorías"), icono: "checklist") {
                            withAnimation(reduceMotion ? nil : .uiEaseOut(0.25)) { pinnedOrdering = false; editingMusic = true }
                        }),
                        .raya,
                        .accion(AccionMenu(L("Ajustes"), icono: "gearshape") { showSettings = true }),
                        .accion(AccionMenu(L("Cuenta"), icono: "person.crop.circle") { IrA.shared.abrir(.cuenta) }),
                    ]
                }) {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(ThemeSurface(radius: 22))
                        .clipShape(Circle())
                        .foregroundStyle(.primary)
                }
                .origenZoom(OrigenZoom.ajustes)
                .accessibilityLabel(L("Más opciones"))
                .accessibilityIdentifier("bibliotecaMas")
            }
        }
        .padding(.horizontal, inset)
    }

    private func summary(_ songs: [Song]) -> String {
        let n = songs.count
        let off = downloads.songs.count
        if n == 0 { return L("Aún no has guardado nada") }
        let base = songCount(n)
        return off > 0 ? L("{0} · {1} sin conexión", base, off) : base
    }

    // MARK: El resto de la música
    /// «Tu música» en el orden de `musicOrder`. «Ordenar» (junto al título o en el menú de mantener pulsado) entra en el modo de ordenar:
    /// cada fila lleva flechas para subir y bajar y un asa que se arrastra; «Hecho» sale. Igual en Android.
    /// Antes iba con el arrastre del sistema (`draggable`), que se quedaba con la pulsación larga: en un iPhone no se
    /// llegaba a entrar en el modo de ordenar ni se podía mover nada (revisión del bloque 1).
    private func musicSection(_ songs: [Song]) -> some View {
        let order = visibleMusicOrder
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .lastTextBaseline) {
                Text(L("Tu música")).displayTitle(24)
                Spacer()
                // Sin «Ordenar» (bloque N): Biblioteca › ⋯ › «Editar categorías» o mantener pulsada una fila. «Hecho» va
                // en la cabecera de Biblioteca. El hueco se queda, para que el título no salte.
                Color.clear.frame(width: 1, height: 44)
            }
            .padding(.horizontal, inset)
            if editingMusic {
                Text(L("Elige qué quieres ver y arrastra ≡ para cambiar el orden.")).font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal, inset).padding(.bottom, 8)
            }
            VStack(spacing: 0) {
                ForEach(Array(order.enumerated()), id: \.element) { i, key in
                    let lifted = dragKey == key
                    musicRow(key, songs, last: i == order.count - 1, first: i == 0)
                        .background(GeometryReader { g in
                            Color.clear.onAppear { musicRowHeight = g.size.height }
                                .onChange(of: g.size.height) { musicRowHeight = $0 }
                        })
                        .rotationEffect(.degrees(editingMusic && !reduceMotion && !lifted ? (i % 2 == 0 ? 0.45 : -0.45) : 0))
                        .animation(editingMusic && !reduceMotion ? .easeInOut(duration: 0.32).repeatForever(autoreverses: true) : .default, value: editingMusic)
                        .background {
                            if lifted {
                                ThemeSurface(radius: Tokens.Radius.card)
                                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
                                    .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
                                    .padding(.horizontal, -10)
                            }
                        }
                        .scaleEffect(lifted && !reduceMotion ? 1.03 : 1)
                        .offset(y: lifted ? dragOffset : 0)
                        .zIndex(lifted ? 1 : 0)
                }
            }
            .padding(.horizontal, inset)
        }
    }

    /// Los apartados que se ven: todos los que esta versión pinta. Estadísticas está en «Tu perfil» desde el 3-E bis (su
    /// clave `stats` se queda en `musicOrder`) y lo que no se conoce (de una versión más nueva) se conserva sin pintarse.
    private var visibleMusicOrder: [String] {
        let todas = MusicOrder.decode(musicRaw).filter { $0 != "stats" && MusicOrder.defaults.contains($0) }
        // Las escondidas (`musicHidden`, de cada móvil) sólo salen en «Editar categorías», apagadas.
        return editingMusic ? todas : todas.filter { !hiddenMusic.contains($0) }
    }
    private var hiddenMusic: Set<String> { Set(hiddenRaw.split(separator: ",").map(String.init)) }

    private func titulo(_ key: String) -> String {
        switch key {
        case "downloads": return SmartList.downloads.title
        case "favorites": return SmartList.favorites.title
        case "playlists": return L("Playlists")
        case "albums": return L("Tus álbumes")
        case "songs": return L("Canciones")
        case "artists": return L("Artistas")
        case "recents": return L("Recientes")
        default: return L("Música propia")
        }
    }

    /// Enseña o esconde una sección; siempre queda una a la vista.
    private func toggleHidden(_ key: String) {
        var h = hiddenMusic
        if h.contains(key) { h.remove(key) }
        else {
            let quedan = visibleMusicOrder.filter { !h.contains($0) }.count
            if quedan <= 1 { CuentaEnPantalla.shared.aviso = L("Deja al menos una sección a la vista."); return }
            h.insert(key)
        }
        hiddenRaw = MusicOrder.defaults.filter(h.contains).joined(separator: ",")
    }

    /// La casilla de una sección: del color del texto, no en shu (el único color del modo es «Hecho»).
    private func casilla(_ key: String, title: String) -> AnyView {
        let si = !hiddenMusic.contains(key)
        return AnyView(Button { withAnimation(reduceMotion ? nil : .uiEaseOut(0.15)) { toggleHidden(key) } } label: {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(si ? Color.primary : Color.clear)
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(si ? Color.primary : Color.secondary, lineWidth: 1.5))
                .overlay { if si { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color(.systemBackground)) } }
                .frame(width: 24, height: 24)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(si ? L("Se ve") : L("No se ve"))
        .accessibilityAddTraits(.isButton))
    }

    /// Sube (-1) o baja (+1) un apartado un puesto entre los que se ven.
    private func moveMusic(_ key: String, by delta: Int) {
        musicRaw = MusicOrder.moved(key, by: delta, visible: visibleMusicOrder, all: MusicOrder.decode(musicRaw)).joined(separator: ",")
    }

    /// Flechas y asa de un apartado en el modo de ordenar.
    private func musicControls(_ key: String, title: String, first: Bool, last: Bool) -> AnyView {
        AnyView(HStack(spacing: 0) {
            // Sin flechas (bloque N, como Android): con VoiceOver, «Subir» y «Bajar» son acciones de la casilla.
            Color.clear.frame(width: 0, height: 44)
                .accessibilityElement()
                .accessibilityLabel(title)
                .accessibilityActions {
                    if !first { Button(L("Subir {0}", title)) { moveMusic(key, by: -1) } }
                    if !last { Button(L("Bajar {0}", title)) { moveMusic(key, by: 1) } }
                }
            Image(systemName: "line.3.horizontal").font(.body.weight(.semibold)).foregroundStyle(.secondary)
                .frame(width: 44, height: 44).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { v in
                        if dragKey != key {
                            dragKey = key; dragBase = 0
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        }
                        // Al pasar media fila, cambia el sitio con la vecina y el desplazamiento se cuenta desde el nuevo.
                        let step = max(musicRowHeight, 44)
                        let delta = Int(((v.translation.height - dragBase) / step).rounded())
                        if delta != 0 {
                            let before = visibleMusicOrder
                            withAnimation(reduceMotion ? nil : .uiEaseOut(0.22)) { moveMusic(key, by: delta > 0 ? 1 : -1) }
                            if visibleMusicOrder != before {
                                dragBase += (delta > 0 ? 1 : -1) * step
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                        }
                        dragOffset = v.translation.height - dragBase
                    }
                    .onEnded { _ in
                        withAnimation(reduceMotion ? nil : .uiEaseOut(0.22)) { dragKey = nil; dragOffset = 0 }
                    })
                // El asa es sólo para el dedo: con VoiceOver, «Subir» y «Bajar».
                .accessibilityHidden(true)
        }
        .buttonStyle(TactileButtonStyle())
        .foregroundStyle(.primary))
    }

    @ViewBuilder private func musicRow(_ key: String, _ songs: [Song], last: Bool, first: Bool) -> some View {
        let controls: (String) -> AnyView? = { title in editingMusic ? musicControls(key, title: title, first: first, last: last) : nil }
        // Mantener pulsado un apartado también lleva al modo de ordenar (lo pidió Toxbox), por su menú.
        let hold = {
            // Nunca dos modos de ordenar a la vez: si Fijados se estaba ordenando, sale.
            withAnimation(reduceMotion ? nil : .uiEaseOut(0.25)) { pinnedOrdering = false; editingMusic = true }
        }
        switch key {
        case "downloads":
            LibraryLinkRow(title: SmartList.downloads.title, count: downloads.songs.count, symbol: "arrow.down.circle", last: last, controls: controls, onHold: hold, casilla: { casilla(key, title: titulo(key)) }, apagada: hiddenMusic.contains(key)) {
                SmartListV11View(kind: .downloads)
            }
        case "favorites":
            LibraryLinkRow(title: SmartList.favorites.title, count: library.favorites.count, symbol: "heart", last: last, controls: controls, onHold: hold, casilla: { casilla(key, title: titulo(key)) }, apagada: hiddenMusic.contains(key)) {
                SmartListV11View(kind: .favorites)
            }
        case "playlists":
            // Sólo el total de playlists, sin contar las carpetas (lo pidió Toxbox tras probarlo en el iPhone).
            LibraryLinkRow(title: L("Playlists"), count: library.userPlaylists.count,
                           symbol: "music.note.list", last: last, controls: controls, onHold: hold, casilla: { casilla(key, title: titulo(key)) }, apagada: hiddenMusic.contains(key)) { PlaylistsListView() }
        case "albums":
            LibraryLinkRow(title: L("Tus álbumes"), count: library.albums.count, symbol: "square.stack", last: last, controls: controls, onHold: hold, casilla: { casilla(key, title: titulo(key)) }, apagada: hiddenMusic.contains(key)) { AlbumsListView() }
        case "songs":
            // Con la música propia que no está en ninguna lista (3-E).
            let todas: [Song] = { var vistas = Set<String>(); return (songs + library.localSongs).filter { vistas.insert($0.id).inserted } }()
            LibraryLinkRow(title: L("Canciones"), count: songs.count, symbol: "music.note", last: last, controls: controls, onHold: hold, casilla: { casilla(key, title: titulo(key)) }, apagada: hiddenMusic.contains(key)) {
                SongListV11View(title: L("Canciones"), songs: todas.sorted {
                    $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
                })
            }
        case "artists":
            LibraryLinkRow(title: L("Artistas"), count: Set(songs.map { primaryArtist($0.artist) }).count, symbol: "music.mic", last: last, controls: controls, onHold: hold, casilla: { casilla(key, title: titulo(key)) }, apagada: hiddenMusic.contains(key)) {
                ArtistsView(artists: Self.artists(songs))
            }
        case "recents":
            LibraryLinkRow(title: L("Recientes"), count: library.recents.count, symbol: "clock", last: last, controls: controls, onHold: hold, casilla: { casilla(key, title: titulo(key)) }, apagada: hiddenMusic.contains(key)) {
                SongListV11View(title: L("Recientes"), songs: library.recents)
            }
        default:
            // «local» (3-E): «Música propia», con las que hay en este dispositivo.
            LibraryLinkRow(title: L("Música propia"), count: library.localSongs.filter { musica.aqui.contains($0.id) }.count, symbol: "iphone",
                           last: last, controls: controls, onHold: hold, casilla: { casilla(key, title: titulo(key)) }, apagada: hiddenMusic.contains(key)) { LocalMusicView() }
        }
    }
}

/// Fila grande de navegación: título, recuento y chevron, separadas por líneas finas.
private struct LibraryLinkRow<Destination: View>: View {
    let title: String
    let count: Int
    /// En vez del número, si se da («14 · 3 carpetas»).
    var detail: String? = nil
    let symbol: String
    var last = false
    /// Modo de ordenar «Tu música»: sin navegar, con las flechas y el asa (según el título) en vez del recuento.
    var controls: (String) -> AnyView? = { _ in nil }
    /// Mantener pulsada la fila: entra en «Editar categorías» (DECISIONS 128).
    var onHold: (() -> Void)? = nil
    /// En «Editar categorías»: la casilla de la izquierda (se ve o no) y si está a la vista.
    var casilla: (() -> AnyView)? = nil
    var apagada = false
    @AppStorage("theme") private var themeID = AppTheme.glass.rawValue
    @ViewBuilder let destination: () -> Destination
    @State private var abierta = Apertura<Bool>()

    var body: some View {
        if let editControls = controls(title) {
            content(trailing: editControls)
        } else {
            // Un toque abre; mantener pulsado sólo da el menú, aunque tarde (DECISIONS 122). La fila va en un VStack,
            // no en una lista perezosa: aquí sí vale `.navigationDestination`.
            BotonEnlace(id: true, apertura: $abierta, fila: true) { content(trailing: nil) }
                .destinoAbierto($abierta) { _ in destination() }
                // Mantener pulsado entra directo en la edición, sin menú (DECISIONS 128, como Android). Es un botón (no un
                // NavigationLink) y el gesto va a la vez que el suyo, como el del menú propio: soltar no abre (`Pulsacion`).
                .simultaneousGesture(LongPressGesture(minimumDuration: Pulsacion.larga).onEnded { _ in
                    guard let onHold else { return }
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    onHold()
                })
                .accessibilityAction(named: L("Ordenar")) { onHold?() }
        }
    }

    private func content(trailing: AnyView?) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                if let casilla, trailing != nil { casilla() }
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .background(ThemeSurface(radius: 18))
                    .clipShape(Circle())
                    .opacity(apagada && trailing != nil ? 0.5 : 1)
                    .accessibilityHidden(true)
                Text(title).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundStyle(apagada && trailing != nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                Spacer(minLength: 0)
                if let trailing {
                    trailing
                } else {
                    Text(detail ?? "\(count)").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            // Con los botones de 44 pt la fila mide lo mismo que con el recuento (13 + 36 + 13).
            .padding(.vertical, trailing == nil ? 13 : 9)
            // En Neón, cada fila en su tarjeta y sin raya (bloque N, como Android).
            .padding(.horizontal, themeID == AppTheme.neon.rawValue ? 12 : 0)
            .background { if themeID == AppTheme.neon.rawValue { ThemeSurface(radius: Tokens.Radius.row) } }
            .padding(.vertical, themeID == AppTheme.neon.rawValue ? 3 : 0)
            .contentShape(Rectangle())
            if !last && themeID != AppTheme.neon.rawValue { Divider() }
        }
        .foregroundStyle(.primary)
    }
}

/// Tarjeta de una playlist del usuario.
struct PlaylistCardV11: View {
    static let side: CGFloat = 176
    static let corner: CGFloat = Tokens.Radius.playlistCard
    let playlist: Playlist
    /// Si no se da, el número de canciones.
    var subtitle: String? = nil
    @EnvironmentObject var downloads: DownloadStore

    var body: some View {
        let offline = playlist.songs.filter { downloads.isDownloaded($0) }.count
        VStack(alignment: .leading, spacing: 10) {
            PlaylistCover(playlist: playlist, size: Self.side, radius: Self.corner)
                .shadow(color: .black.opacity(0.14), radius: 16, y: 9)
            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name).font(.callout.bold()).lineLimit(1)
                HStack(spacing: 4) {
                    Text(subtitle ?? songCount(playlist.songs.count))
                    if offline > 0 && offline == playlist.songs.count {
                        Image(systemName: "arrow.down.circle.fill").imageScale(.small)
                            .accessibilityLabel(L("Descargada"))
                    }
                }
                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(width: Self.side, alignment: .leading)
        .foregroundStyle(.primary)
    }
}

// MARK: - Botones por canción
/// Estado de descarga de una canción como botón circular: flecha → anillo de progreso → check.
struct DownloadGlyphButton: View {
    let song: Song
    @EnvironmentObject var downloads: DownloadStore
    @AppStorage("theme") private var themeID = AppTheme.glass.rawValue

    var body: some View {
        let accent = (AppTheme(rawValue: themeID) ?? .glass).accent
        let done = downloads.isDownloaded(song)
        let busy = downloads.inProgress.contains(song.id)
        let failed = downloads.failed.contains(song.id)
        let pct = downloads.progress[song.id] ?? 0

        Button {
            if !done && !busy { Task { await downloads.download(song) } }
        } label: {
            ZStack {
                if done {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
                } else if busy {
                    Circle().stroke(Color.primary.opacity(0.15), lineWidth: 2.5)
                    Circle().trim(from: 0, to: max(0.04, pct))
                        .stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "arrow.down").font(.system(size: 9, weight: .bold)).foregroundStyle(accent)
                } else if failed {
                    Image(systemName: "arrow.clockwise.circle").foregroundStyle(.red)
                } else {
                    Image(systemName: "arrow.down.circle").foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 24, weight: .regular))
            .frame(width: 24, height: 24)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .animation(.uiEaseOut(0.2), value: done)
        }
        .buttonStyle(TactileButtonStyle())
        .disabled(done || busy)
        .accessibilityLabel(done ? L("Descargada") : busy ? L("Descargando") : failed ? L("Reintentar descarga") : L("Descargar"))
    }
}

struct FavoriteGlyphButton: View {
    let song: Song
    @EnvironmentObject var library: Library
    @AppStorage("theme") private var themeID = AppTheme.glass.rawValue

    var body: some View {
        let accent = (AppTheme(rawValue: themeID) ?? .glass).accent
        let fav = library.isFavorite(song)
        Button { library.toggleFavorite(song) } label: {
            Image(systemName: fav ? "heart.fill" : "heart")
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(fav ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
                .scaleEffect(fav ? 1.08 : 1)
                .animation(.uiEaseOut(0.2), value: fav)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(TactileButtonStyle())
        .accessibilityLabel(fav ? L("Quitar de favoritos") : L("Añadir a favoritos"))
    }
}

/// Fila de canción de la biblioteca 1.1: tocar reproduce; a la derecha, favorito y descarga.
struct SongRowV11: View {
    let song: Song
    let context: [Song]
    /// Resultados de búsqueda: «⋯» (menú al primer toque) en vez del botón de descarga, que está en el menú.
    var more = false
    /// En una playlist tuya: mover el dedo sin soltar tras abrir el menú la coge para ordenarla (bloque N, DECISIONS 131).
    var arrastre: ((CGPoint) -> Void)? = nil
    /// En la edición (ordenar): tocar no reproduce y el asa ≡ ocupa el sitio del corazón y la descarga; se coge por ella.
    var editando = false
    @EnvironmentObject var player: Player
    @EnvironmentObject var library: Library
    @ObservedObject private var musica = LocalMusic.shared
    @ObservedObject private var covers = SongCovers.shared
    @State private var elegir = false
    /// Mantener pulsada la fila sólo abre su menú: si el menú no llega a salir, soltar no la reproduce (DECISIONS 121).
    @State private var pulsacion = CajaPulsacion()

    var body: some View {
        let isCurrent = player.current?.id == song.id
        // Música propia (3-E): su línea dice el formato; si no está aquí, sale apagada y tocarla explica qué hacer.
        let fuera = song.isLocal && !musica.aqui.contains(song.id)
        let linea = song.isLocal ? LocalMusic.linea(song, aqui: !fuera) : song.artist
        HStack(spacing: 4) {
            Button {
                if pulsacion.eraLarga() || editando { return }
                if fuera { LocalMusic.noEstaAqui(song) { elegir = true } } else { player.play(song, in: context) }
            } label: {
                HStack(spacing: 12) {
                    CoverImage(url: song.thumb(256))
                        .frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.artworkSmall, style: .continuous))
                        .overlay {
                            if isCurrent {
                                RoundedRectangle(cornerRadius: Tokens.Radius.artworkSmall, style: .continuous).fill(.black.opacity(0.38))
                                Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "pause.fill")
                                    .foregroundStyle(.white)
                            }
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title).font(.callout.weight(isCurrent ? .bold : .semibold)).lineLimit(1)
                        HStack(spacing: 4) {
                            // La marca de una propia: el móvil, sin shu (secundario), delante del artista y el formato.
                            if song.isLocal { Image(systemName: "iphone").font(.caption2).accessibilityHidden(true) }
                            Text(linea).lineLimit(1)
                        }
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
                .opacity(fuera ? 0.5 : 1)
            }
            .buttonStyle(TactileButtonStyle(alPulsar: { pulsacion.cambia($0) }))
            .accessibilityLabel("\(song.title), \(linea)")

            if editando {
                Image(systemName: "line.3.horizontal").font(.body.weight(.semibold)).foregroundStyle(.secondary)
                    .frame(width: 88, height: 44, alignment: .trailing).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global).onChanged { v in
                        if v.translation == .zero { arrastre?(v.location) }
                    })
                    .accessibilityHidden(true)
            } else {
            FavoriteGlyphButton(song: song)
            if more {
                BotonMasCancion(song: song) {
                    Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
            } else if song.isLocal {
                // Una propia no se descarga: el hueco se queda para que las filas no se muevan.
                Color.clear.frame(width: 44, height: 44)
            } else {
                DownloadGlyphButton(song: song)
            }
            }
        }
        .menuDeCancion(song, activo: !editando, arrastre: arrastre)
        .elegirMusica($elegir)
    }
}

// MARK: - Cabecera de colección
/// Portada circular con el anillo de puntos, título grande y datos.
private struct CollectionHeader<Cover: View>: View {
    let title: String
    let songs: [Song]
    var ringLit: Double
    @ViewBuilder let cover: (CGFloat) -> Cover
    @EnvironmentObject var downloads: DownloadStore
    @AppStorage("theme") private var themeID = AppTheme.glass.rawValue

    var body: some View {
        let accent = (AppTheme(rawValue: themeID) ?? .glass).accent
        let ring: CGFloat = 268
        let artwork = ring - 40
        let offline = songs.filter { downloads.isDownloaded($0) }.count

        VStack(spacing: 18) {
            ZStack {
                DotRing(lit: ringLit, diameter: ring - 6, tint: accent)
                cover(artwork)
                    .frame(width: artwork, height: artwork)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.2), radius: 22, y: 12)
            }
            .frame(width: ring, height: ring)
            .padding(.top, 6)

            VStack(spacing: 6) {
                Text(title).displayTitle(30).multilineTextAlignment(.center).lineLimit(2)
                Text(subtitle(offline: offline))
                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func subtitle(offline: Int) -> String {
        let n = songs.count
        let base = songCount(n)
        return offline > 0 ? L("{0} · {1} sin conexión", base, offline) : base
    }
}

// MARK: - Filtros
private enum SongFilter: String, CaseIterable, Identifiable {
    case all, downloaded, favorites
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return L("Todas")
        case .downloaded: return L("Descargadas")
        case .favorites: return L("Favoritas")
        }
    }
}

private struct FilterChips: View {
    @Binding var selection: SongFilter
    let counts: [SongFilter: Int]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(SongFilter.allCases) { f in
                ChoiceChip(title: f.title, count: f == .all ? nil : counts[f] ?? 0, on: selection == f) {
                    withAnimation(.uiEaseOut(0.22)) { selection = f }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// Una cápsula de filtro: rellena (color del texto) la elegida y con la superficie del tema las demás. La usan los
/// filtros de las listas y «Todos | Siguiendo» de Artistas. Igual que `ChoiceChip` en Android.
struct ChoiceChip: View {
    let title: String
    var count: Int? = nil
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                if let count { Text("\(count)").monospacedDigit().opacity(0.7) }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(height: 36)
            .foregroundStyle(on ? Color(.systemBackground) : Color.primary)
            .background(
                Capsule().fill(on ? Color.primary : Color.clear)
                    .background(ThemeSurface(radius: 18).opacity(on ? 0 : 1))
                    .clipShape(Capsule())
            )
        }
        .buttonStyle(TactileButtonStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Detalle común (playlists y listas inteligentes)
private struct CollectionDetailV11<Cover: View>: View {
    let title: String
    let songs: [Song]
    var filters = true
    /// «Descargar todo» (id de la playlist o "favorites"): sólo en playlists y Favoritos, nil en el resto.
    var bulkOwner: String? = nil
    var emptyText = L("Todavía no hay nada aquí")
    var onRemove: ((Song) -> Void)? = nil
    var onEdit: (() -> Void)? = nil
    /// «Compartir con QR» (0.6 de x.1.1; nil = sin el botón).
    var onShare: (() -> Void)? = nil
    /// Fijar arriba en Biblioteca e Inicio (nil = sin el botón).
    var pinned: Bool? = nil
    var onPin: (() -> Void)? = nil
    /// Playlist importada con canciones sin añadir: fila «Sin añadir» encima de las canciones.
    var pendingFor: UUID? = nil
    /// «Añadir al Jam» arriba (una playlist con un Jam en marcha, 3-E; nil = sin el botón).
    var onJam: (() -> Void)? = nil
    /// Una fila encima de las canciones («Importar música» de «Música propia», 3-E bis).
    var arriba: AnyView? = nil
    /// Más filas debajo de las canciones («En tus otros dispositivos» de «Música propia», 3-E).
    var abajo: AnyView? = nil
    /// Una playlist tuya: sus canciones se ordenan arrastrando (bloque N, DECISIONS 131). `ninguna`: no se ordena.
    @ObservedObject var ordenVivo: OrdenCanciones = .ninguna
    /// «Añadir canciones» (bloque N, DECISIONS 129): vacía, sólo eso; con canciones, encima de ellas.
    var onAnadir: (() -> Void)? = nil
    @ViewBuilder let cover: (CGFloat) -> Cover

    @EnvironmentObject var downloads: DownloadStore
    @EnvironmentObject var library: Library
    @EnvironmentObject var player: Player
    @ObservedObject private var musica = LocalMusic.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var filter: SongFilter = .all
    /// El aviso de cómo se ordena sale una sola vez (DECISIONS 132).
    @AppStorage("avisoOrdenarVisto") private var avisoVisto = false
    private var orden: OrdenCanciones? { ordenVivo === OrdenCanciones.ninguna ? nil : ordenVivo }
    @AppStorage("theme") private var themeID = AppTheme.glass.rawValue
    private var neon: Bool { themeID == AppTheme.neon.rawValue }
    private var editando: Bool { orden?.editando == true }

    private var visible: [Song] {
        // En la edición, en el orden que lleva el dedo.
        if let orden, orden.editando {
            let porID = Dictionary(songs.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            return orden.items.compactMap { porID[$0] }
        }
        switch filter {
        case .all: return songs
        case .downloaded: return songs.filter { downloads.isDownloaded($0) }
        case .favorites: return songs.filter { library.isFavorite($0) }
        }
    }

    private var offlineCount: Int { songs.filter { downloads.isDownloaded($0) }.count }

    var body: some View {
        let lit = songs.isEmpty ? 0 : Double(offlineCount) / Double(songs.count)
        List {
            Section {
                VStack(spacing: 20) {
                    CollectionHeader(title: title, songs: songs, ringLit: lit, cover: cover)
                    PlayShuffleBar(songs: visible.isEmpty ? songs : visible)
                    // Las propias (3-E) ya están en el dispositivo: no cuentan para «Descargar todo».
                    if let bulkOwner, songs.isEmpty || songs.contains(where: { !$0.isLocal }) {
                        DownloadAllButton(owner: bulkOwner, songs: songs.filter { !$0.isLocal })
                    }
                    if filters && !songs.isEmpty {
                        FilterChips(selection: $filter, counts: [
                            .downloaded: offlineCount,
                            .favorites: songs.filter { library.isFavorite($0) }.count
                        ])
                    }
                }
                .padding(.horizontal, 4)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 12, trailing: 16))
            }

            if let pendingFor {
                Section { PendingImportRow(playlistID: pendingFor) }
                    .listRowBackground(Color.clear)
            }
            if let arriba {
                Section { arriba }.listRowBackground(Color.clear)
            }
            if let onAnadir, !editando {
                Section {
                    Button(action: onAnadir) {
                        Label(L("Añadir canciones"), systemImage: "plus")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: songs.isEmpty ? .center : .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(TactileButtonStyle())
                    .origenZoom("anadir-canciones")
                    .accessibilityIdentifier("anadirCanciones")
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            Section {
                ForEach(Array(visible.enumerated()), id: \.element.id) { i, song in
                    SongRowV11(song: song, context: visible,
                               arrastre: orden.flatMap { o in filter == .all ? { o.coger(song.id, en: $0) } : nil },
                               editando: editando)
                        .filaOrdenable(song.id, orden: filter == .all ? orden : nil, primera: i == 0, ultima: i == visible.count - 1,
                                       reducir: OrderWiggle.reduced(reduceMotion))
                        // Las recién añadidas a «Música propia» entran con un movimiento suave (cambio 7 del 3-E bis).
                        .transition(reduceMotion || !musica.recienLlegadas.contains(song.id) ? .identity : .asymmetric(
                            insertion: .offset(y: -16).combined(with: .opacity).combined(with: .scale(scale: 0.96)), removal: .opacity))
                        .onAppear { if musica.recienLlegadas.contains(song.id) { musica.recienLlegadas.remove(song.id) } }
                        // En Neón cada canción va en su tarjeta, sin raya (bloque N, como Android).
                        .listRowBackground(neon ? AnyView(ThemeSurface(radius: Tokens.Radius.row).padding(.vertical, 3).padding(.horizontal, 10)) : AnyView(Color.clear))
                        .listRowSeparator(neon || editando ? .hidden : .automatic)
                        .listRowSeparatorTint(Color.primary.opacity(0.08))
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if let onRemove, !editando {
                                Button(role: .destructive) { onRemove(song) } label: {
                                    Label(L("Quitar"), systemImage: "minus.circle")
                                }
                            }
                        }
                }
            } footer: {
                if visible.isEmpty && !(songs.isEmpty && emptyText.isEmpty) { emptyMessage.padding(.top, 8) }
            }
            if let abajo { abajo }
        }
        .listStyle(.plain)
        .background(orden.map { OrderAnchorView(anchor: $0.ancla) })
        .onPreferenceChange(MarcoFilaClave.self) { m in orden?.marcos = m }
        .overlay(alignment: .topLeading) { copiaCogida }
        .overlay(alignment: .bottom) {
            if orden != nil && !avisoVisto && songs.count >= 2 && !editando {
                AvisoOrdenar { withAnimation(.uiEaseOut(Tokens.Motion.fast)) { avisoVisto = true } }
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 16)))
            }
        }
        .overlay(alignment: .topLeading) {
            if let orden, Demo.current != nil { OrderDebugLabel(text: orden.registro, id: "orden-canciones") }
        }
        .onChange(of: editando) { if $0 { avisoVisto = true } }
        .navigationBarBackButtonHidden(editando)
        // Sólo cuando llegan canciones propias (como `Modifier.llegada` en Android): el resto de cambios de la lista no se animan.
        .animation(reduceMotion || musica.recienLlegadas.isEmpty ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.42), value: visible.map(\.id))
        .themed()
        .navigationBarTitleDisplayMode(.inline)
        // Las filas se deslizan para quitar: deslizar a la izquierda no cambia de pestaña aquí.
        .onAppear { if onRemove != nil { TabSwipe.rowSwipeScreens += 1 } }
        .onDisappear { if onRemove != nil { TabSwipe.rowSwipeScreens -= 1 } }
        .toolbar {
            if editando, let orden {
                // Atrás sale de la edición; «Hecho», fijo arriba (DECISIONS 131).
                ToolbarItem(placement: .navigationBarLeading) { BotonAtras(accion: orden.salir) }
                ToolbarItem(placement: .primaryAction) {
                    Button(L("Hecho")) { orden.salir() }.fontWeight(.semibold).accessibilityIdentifier("hechoCanciones")
                }
            } else {
                toolbarNormal
            }
        }
        .miniPlayer()
    }

    @ToolbarContentBuilder private var toolbarNormal: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if let onJam {
                Button(action: onJam) { Image(systemName: "person.3") }
                    .accessibilityLabel(L("Añadir al Jam"))
            }
            if let onPin, let pinned {
                Button(action: onPin) { Image(systemName: pinned ? "pin.fill" : "pin") }
                    .accessibilityLabel(pinned ? L("Soltar de arriba") : L("Fijar arriba"))
            }
            if let onShare {
                Button(action: onShare) { Image(systemName: "qrcode") }
                    .accessibilityLabel(L("Compartir con QR"))
            }
            if let onEdit {
                Button(action: onEdit) { Image(systemName: "pencil.circle") }
                    .accessibilityLabel(L("Editar playlist"))
            }
        }
    }

    /// La canción cogida, bajo el dedo y sin animación, en `CapaArrastre`: por encima de todo, también de la barra de
    /// pestañas y del mini reproductor (como en Android). Todo en coordenadas de la ventana.
    private var copiaCogida: some View {
        EnCapaArrastre(vista: filaCogida).frame(width: 0, height: 0).allowsHitTesting(false).accessibilityHidden(true)
    }

    private var filaCogida: AnyView? {
        guard let orden, let id = orden.cogida, let s = songs.first(where: { $0.id == id }), let marco = orden.marcos[id] else { return nil }
        return AnyView(
            SongRowV11(song: s, context: songs, editando: true)
                .frame(width: marco.width, height: marco.height)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
                .scaleEffect(reduceMotion ? 1 : 1.02)
                .rotationEffect(.degrees(reduceMotion ? 0 : -1))
                .shadow(color: .black.opacity(0.28), radius: 14, y: 8)
                .offset(x: marco.minX, y: orden.dedo.y - orden.agarre.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .ignoresSafeArea()
                .environmentObject(player)
                .environmentObject(library)
                .environmentObject(downloads)
        )
    }

    @ViewBuilder private var emptyMessage: some View {
        let text: String = {
            if songs.isEmpty { return emptyText }
            switch filter {
            case .downloaded: return L("Ninguna canción de esta lista está descargada.")
            case .favorites: return L("Aún no has marcado favoritas aquí.")
            case .all: return emptyText
            }
        }()
        Text(text).font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity)
    }
}

/// «Descargar todo» de una lista (playlist, Favoritos o álbum): pendiente → progreso (Pausar / Cancelar) →
/// en pausa (Reanudar / Cancelar) → completa (tocar ofrece quitar lo descargado, con confirmación).
/// Cancelar no borra nada: lo ya descargado se queda.
struct DownloadAllButton: View {
    /// Lista dueña de la descarga (id de la playlist, "favorites" o el browseId del álbum).
    let owner: String
    let songs: [Song]
    var title: String? = nil
    /// Al empezar a descargar (el álbum se guarda en «Tus álbumes»).
    var onStart: (() -> Void)? = nil
    @EnvironmentObject var downloads: DownloadStore
    @State private var confirmRemove = false

    var body: some View {
        let total = songs.count
        let done = songs.filter { downloads.isDownloaded($0) }.count
        // Sólo «Descargando» en la lista que lo pidió, aunque otras compartan canciones.
        let running = downloads.bulk[owner] != nil
        let complete = total > 0 && done == total
        let paused = !complete && downloads.paused.contains(owner)

        HStack(spacing: 6) {
            mainButton(total: total, done: done, running: running, paused: paused, complete: complete)
            if running || paused {
                Button(L("Cancelar")) { downloads.cancelBulk(owner) }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .padding(.horizontal, 8)
                    .accessibilityHint(L("Deja de descargar; lo ya descargado se queda"))
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
            }
        }
        .animation(.uiEaseOut(0.2), value: running)
        .animation(.uiEaseOut(0.2), value: paused)
        .confirmationDialog(title.map { L("¿Quitar las descargas de «{0}»?", $0) } ?? L("¿Quitar las descargas?"), isPresented: $confirmRemove, titleVisibility: .visible) {
            Button(L("Quitar {0}", songCount(done)), role: .destructive) {
                songs.forEach { downloads.remove($0) }
            }
            Button(L("Cancelar"), role: .cancel) {}
        } message: {
            Text(L("Dejarán de estar disponibles sin conexión, también en otras listas que las tengan."))
        }
    }

    private func mainButton(total: Int, done: Int, running: Bool, paused: Bool, complete: Bool) -> some View {
        Button {
            if running { downloads.pauseBulk(owner) }
            else if complete { confirmRemove = true }
            else { downloads.startBulk(songs, owner: owner); onStart?() }
        } label: {
            HStack(spacing: 8) {
                if running {
                    ProgressView().controlSize(.small)
                    Text(L("{0} de {1} · Pausar", done, total)).monospacedDigit()
                } else if paused {
                    Image(systemName: "play.circle")
                    Text(L("Reanudar · {0} de {1}", done, total)).monospacedDigit()
                } else if complete {
                    Image(systemName: "checkmark.circle.fill")
                    Text(L("Disponible sin conexión"))
                } else {
                    Image(systemName: "arrow.down.circle")
                    Text(done > 0 ? L("Descargar las {0} que faltan", total - done) : L("Descargar todo"))
                }
            }
        }
        .buttonStyle(PillButtonStyle(prominent: false))
        .disabled(total == 0)
        .accessibilityHint(running ? L("Pausa la descarga de la lista") : paused ? L("Sigue con las que faltan") : complete ? L("Ofrece quitar las descargas") : "")
    }
}

// MARK: - Pantallas de destino
/// Playlist del usuario con filtros, botones por canción y descarga completa.
struct PlaylistV11View: View {
    let playlistID: UUID
    @EnvironmentObject var library: Library
    @EnvironmentObject var jam: JamService
    @State private var editing = false
    @State private var sharing = false
    @State private var anadiendo = false
    @StateObject private var orden = OrdenCanciones()
    @Environment(\.espacioZoom) private var ns

    var body: some View {
        if let p = library.playlists.first(where: { $0.id == playlistID }) {
            let propia = p.album == nil
            CollectionDetailV11(
                title: p.name,
                songs: p.songs,
                bulkOwner: p.id.uuidString,
                // Vacía, sólo «Añadir canciones» (DECISIONS 129): sin texto debajo.
                emptyText: propia ? "" : L("Todavía no hay nada aquí"),
                onRemove: { library.remove(songID: $0.id, from: p.id) },
                onEdit: { editing = true },
                onShare: { sharing = true },
                pinned: p.pinned ?? false,
                onPin: {
                    if let i = library.playlists.firstIndex(where: { $0.id == p.id }) {
                        library.playlists[i].pinned = (p.pinned ?? false) ? nil : true
                    }
                },
                pendingFor: p.id,
                // Con un Jam en marcha: toda la playlist al Jam, sin las propias (3-E: los demás no las tienen).
                onJam: jam.isActive ? {
                    let fuera = jam.addAll(p.songs)
                    AppAlert.show(fuera == 0 ? L("Añadida al Jam") : fuera == 1 ? L("Añadida al Jam. Una canción propia no se ha añadido.")
                                  : L("Añadida al Jam. {0} canciones propias no se han añadido.", fuera), message: nil)
                } : nil,
                ordenVivo: propia ? orden : .ninguna,
                onAnadir: propia ? { anadiendo = true } : nil,
                cover: { side in PlaylistCover(playlist: p, size: side, radius: 0) }
            )
            .onAppear {
                orden.poner(p.songs.map(\.id))
                orden.guardar = { ids in library.setSongOrder(p.id, ids) }
            }
            .onChange(of: p.songs.map(\.id)) { orden.poner($0) }
            .sheet(isPresented: $anadiendo) { AnadirCancionesView(playlistID: p.id).creceDesde("anadir-canciones", ns) }
            .sheet(isPresented: $editing) { PlaylistEditor(playlistID: p.id) }
            .sheet(isPresented: $sharing) { SharePlaylistSheet(playlist: p) }
        }
    }
}

/// Descargadas o Favoritos como si fueran playlists.
struct SmartListV11View: View {
    let kind: SmartList
    @EnvironmentObject var library: Library
    @EnvironmentObject var downloads: DownloadStore

    var body: some View {
        switch kind {
        case .downloads:
            CollectionDetailV11(
                title: kind.title,
                songs: downloads.songs,
                filters: false,
                emptyText: L("Descarga canciones con la flecha de cada fila o con «Descargar todo» en una playlist."),
                onRemove: { downloads.remove($0) },
                cover: { side in SmartCover(kind: kind, size: side) }
            )
        case .favorites:
            CollectionDetailV11(
                title: kind.title,
                songs: library.favorites,
                filters: false,
                bulkOwner: "favorites",
                emptyText: L("Toca el corazón de una canción para guardarla aquí."),
                onRemove: { library.toggleFavorite($0) },
                cover: { side in SmartCover(kind: kind, size: side) }
            )
        }
    }
}

/// Tu música › «Música propia» (3-E): lo de este dispositivo y, plegado debajo, lo que tienes en tus otros dispositivos.
/// Encima, «Importar música» (un solo botón para traer música, 3-E bis). Igual que `LocalMusicScreen` de Android.
struct LocalMusicView: View {
    @EnvironmentObject var library: Library
    @ObservedObject private var musica = LocalMusic.shared
    @State private var abierto = Demo.current?.propias != nil
    @State private var importar = false

    var body: some View {
        let enEste = library.localSongs.filter { musica.aqui.contains($0.id) }
        let fuera = library.localSongs.filter { !musica.aqui.contains($0.id) }
        CollectionDetailV11(
            title: L("Música propia"), songs: enEste, filters: false,
            emptyText: fuera.isEmpty ? L("Añade canciones que ya tengas en el dispositivo: mp3, m4a, flac o wav.")
                : L("Aún no hay ninguna en este dispositivo."),
            arriba: AnyView(Button { importar = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus").font(.title3.weight(.semibold)).foregroundStyle(.tint).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Importar música")).font(.body.weight(.semibold)).foregroundStyle(Color(uiColor: .label))
                        Text(L("Tus archivos se copian dentro de Jiyu Pulse y nunca salen de tus dispositivos.")).font(.caption)
                            .foregroundStyle(Color(uiColor: .secondaryLabel)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 6).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(TactileButtonStyle())
            .accessibilityIdentifier("importarMusicaPropia")),
            abajo: fuera.isEmpty ? nil : AnyView(Section {
                Button { withAnimation(.uiEaseOut(0.25)) { abierto.toggle() } } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("En tus otros dispositivos")).font(.headline).foregroundStyle(Color(uiColor: .label))
                            Text(songCount(fuera.count)).font(.footnote).foregroundStyle(Color(uiColor: .secondaryLabel))
                        }
                        Spacer()
                        Image(systemName: abierto ? "chevron.down" : "chevron.right").foregroundStyle(Color(uiColor: .tertiaryLabel))
                    }
                    .frame(minHeight: 52).contentShape(Rectangle())
                }
                .accessibilityLabel(abierto ? L("Plegar «En tus otros dispositivos»") : L("Ver «En tus otros dispositivos»"))
                .accessibilityIdentifier("otrosDispositivos")
                .listRowBackground(Color.clear)
                if abierto {
                    ForEach(fuera) { s in
                        SongRowV11(song: s, context: fuera)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 8))
                    }
                }
            }),
            cover: { side in LocalMusicCover(size: side) }
        )
        .sheet(isPresented: $importar) { ImportView() }
    }
}

/// Lista plana (Canciones, Recientes) con los mismos botones por canción.
struct SongListV11View: View {
    let title: String
    let songs: [Song]

    var body: some View {
        CollectionDetailV11(
            title: title,
            songs: songs,
            emptyText: L("Todavía no hay nada aquí"),
            cover: { side in
                CoverImage(url: songs.first?.thumb(Int(side * 3)))
            }
        )
    }
}

// MARK: - Ordenar playlists a mano
/// Orden propio de un nivel de Playlists (`folderID` nil = arriba del todo): se arrastran las filas (también
/// Descargadas y Favoritos si están en Playlists, y las carpetas). Al mover algo, el orden pasa a ser «A mano».
/// Igual que ReorderPlaylistsScreen en Android.
struct ReorderPlaylistsView: View {
    var folderID: String? = nil
    @EnvironmentObject var library: Library
    @EnvironmentObject var downloads: DownloadStore
    @AppStorage("playlistSort") private var sort = "recent"
    @AppStorage("playlistOrder") private var orderRaw = ""
    @Environment(\.dismiss) private var dismiss
    @State private var keys: [String] = []

    var body: some View {
        NavigationStack {
            List {
                Section(L("Ordenar por")) {
                    ForEach([("recent", L("Añadidas recientemente")), ("name", L("Nombre (A-Z)")), ("nameDesc", L("Nombre (Z-A)")), ("count", L("Nº de canciones")), ("custom", L("A mano"))], id: \.0) { item in
                        Button {
                            sort = item.0
                            keys = levelKeys()
                        } label: {
                            HStack {
                                Text(item.1).foregroundStyle(.primary)
                                Spacer()
                                if sort == item.0 { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                    }
                }
                .glassRow()
                Section {
                    ForEach(keys, id: \.self) { key in row(key) }
                        .onMove { from, to in
                            keys.move(fromOffsets: from, toOffset: to)
                            orderRaw = LibraryOrder.reorder(level: keys, playlists: library.userPlaylists, folders: library.folders,
                                                            sort: sort, order: LibraryOrder.decode(orderRaw)).joined(separator: "\n")
                            sort = "custom"
                            keys = levelKeys()
                        }
                } footer: {
                    Text(L("Arrastra para cambiar el orden. Al mover algo, Playlists se ordena «A mano»."))
                }
                .glassRow()
            }
            .environment(\.editMode, .constant(.active))
            .themed()
            .navigationTitle(L("Editar playlists"))
            .navigationBarTitleDisplayMode(.inline)
            .conAtras()
            .onAppear {
                keys = levelKeys()
            }
        }
    }

    /// Descargadas y Favoritos ya no van en Playlists (cambio 5 del 3-E bis): siempre son filas de «Tu música».
    private var smartHere: Bool { false }

    private func levelKeys() -> [String] {
        LibraryOrder.level(folderID, playlists: library.userPlaylists, folders: library.folders, sort: sort,
                           order: LibraryOrder.decode(orderRaw), smartInPlaylists: smartHere)
    }

    @ViewBuilder private func row(_ key: String) -> some View {
        HStack(spacing: 12) {
            switch key {
            case LibraryOrder.downloads, LibraryOrder.favorites:
                let kind: SmartList = key == LibraryOrder.downloads ? .downloads : .favorites
                SmartCover(kind: kind, size: 44)
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.title).font(.body.weight(.medium))
                    Text(songCount(kind == .downloads ? downloads.songs.count : library.favorites.count))
                        .font(.caption).foregroundStyle(.secondary)
                }
            default:
                if let f = LibraryOrder.folderID(key).flatMap({ id in library.folders.first { $0.id == id } }) {
                    FolderCover(folder: f).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.name).font(.body.weight(.medium)).lineLimit(1)
                        Text(FolderText.contents(playlists: library.userPlaylists.filter { $0.folder == f.id }.count,
                                                 folders: library.folders.filter { $0.parent == f.id }.count))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } else if let p = library.playlists.first(where: { $0.id.uuidString == key }) {
                    PlaylistCover(playlist: p, size: 44, radius: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).font(.body.weight(.medium)).lineLimit(1)
                        Text(songCount(p.songs.count)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

/// Lo que hay en «Fijados» (bloque N): una playlist o álbum, o una carpeta. `id` es la clave de `pinnedOrder`.
struct Fijado: Identifiable, Hashable {
    let id: String
    let playlist: Playlist?
    let folder: PlaylistFolder?

    @MainActor static func todos(_ library: Library, order: String) -> [Fijado] {
        let byID = Dictionary(library.playlists.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { a, _ in a })
        let carpetas = Dictionary(library.folders.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return LibraryOrder.pinnedKeys(library.playlists, folders: library.folders, order: LibraryOrder.decode(order)).compactMap { k in
            if let f = LibraryOrder.folderID(k) { return carpetas[f].map { Fijado(id: k, playlist: nil, folder: $0) } }
            return byID[k].map { Fijado(id: k, playlist: $0, folder: nil) }
        }
    }

    var nombre: String { playlist?.name ?? folder?.name ?? "" }

    // Iguales si son el mismo fijado (`id`): Playlist y PlaylistFolder no son Hashable.
    static func == (a: Fijado, b: Fijado) -> Bool { a.id == b.id && a.nombre == b.nombre }
    func hash(into h: inout Hasher) { h.combine(id) }

    /// El menú de un fijado (Reproducir, Aleatorio, Soltar de arriba), como en Android.
    @MainActor func menu(_ library: Library, player: Player) -> [EntradaMenu] {
        let canciones = { playlist?.songs ?? folder.map { library.songsInFolder($0.id) } ?? [] }
        return [
            .accion(AccionMenu(L("Reproducir"), icono: "play.fill") { let s = canciones(); if let f = s.first { player.play(f, in: s) } }),
            .accion(AccionMenu(L("Aleatorio"), icono: "shuffle") { let s = canciones().shuffled(); if let f = s.first { player.play(f, in: s) } }),
            .accion(AccionMenu(L("Soltar de arriba"), icono: "pin.slash") {
                if let p = playlist { library.update(p.id) { $0.pinned = nil } }
                if let f = folder { library.setFolderPinned(f.id, false) }
            }),
        ]
    }

    /// La pantalla que abre.
    @MainActor @ViewBuilder func destino() -> some View {
        if let p = playlist { PlaylistV11View(playlistID: p.id) }
        else if let f = folder { PlaylistsListView(folderID: f.id) }
    }
}

/// La portada de un fijado: la de la playlist o la de la carpeta, del mismo tamaño.
struct TarjetaFijado: View {
    let fijado: Fijado
    var side: CGFloat = PlaylistCardV11.side
    @EnvironmentObject var library: Library

    var body: some View {
        if let p = fijado.playlist {
            if side == PlaylistCardV11.side {
                PlaylistCardV11(playlist: p, subtitle: p.album.map { [$0.artist, $0.year].compactMap { $0 }.joined(separator: " · ") })
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    PlaylistCover(playlist: p, size: side)
                    Text(p.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(p.album.map { [$0.artist, $0.year].compactMap { $0 }.joined(separator: " · ") } ?? songCount(p.songs.count))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(width: side, alignment: .leading)
                .foregroundStyle(.primary)
            }
        } else if let f = fijado.folder {
            VStack(alignment: .leading, spacing: side == PlaylistCardV11.side ? 10 : 6) {
                FolderCover(folder: f)
                    .frame(width: side, height: side)
                    .shadow(color: .black.opacity(0.14), radius: 16, y: 9)
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.name).font(side == PlaylistCardV11.side ? .callout.bold() : .subheadline.weight(.semibold)).lineLimit(1)
                    Text(FolderText.contents(playlists: library.userPlaylists.filter { $0.folder == f.id }.count,
                                             folders: library.folders.filter { $0.parent == f.id }.count))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(width: side, alignment: .leading)
            .foregroundStyle(.primary)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(L("Carpeta {0}", f.name))
        }
    }
}

/// «Fijados» en Inicio: un carrusel; tocar abre y mantener pulsado abre el menú propio.
struct PinnedRow: View {
    /// La que se abre con un toque; la pantalla la pone Inicio fuera de su LazyVStack (DECISIONS 122).
    @Binding var apertura: Apertura<String>
    @EnvironmentObject var library: Library
    @EnvironmentObject var player: Player
    @AppStorage("pinnedOrder") private var orderRaw = ""

    var body: some View {
        let pinned = Fijado.todos(library, order: orderRaw)
        if !pinned.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(L("Fijados")).font(.title2.bold()).padding(.horizontal)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(pinned) { f in
                            BotonEnlace(id: f.id, apertura: $apertura) { TarjetaFijado(fijado: f, side: 132) }
                                .menuPropio { f.menu(library, player: player) }
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }
}

/// «Fijados» (x.1.1; bloque N): portadas grandes en un carrusel, también carpetas. Fuera de la edición, tocar abre y
/// mantener pulsado abre el menú propio (Reproducir, Aleatorio, Soltar de arriba); si sin soltar se mueve el dedo, el
/// menú se va, se entra en la edición y la portada sigue cogida (DECISIONS 131). En la edición se arrastra como en la
/// cuadrícula (paso C; DECISIONS 42): el dedo quieto 0,2 s coge la portada, deslizar antes mueve el carrusel (a los
/// lados) o la Biblioteca (en vertical), y cerca del borde el carrusel avanza solo. Sin lápiz: se entra arrastrando o con
/// Biblioteca › ⋯ › «Editar fijados»; se sale con «Hecho». El orden se guarda en `pinnedOrder` y lo sigue también la
/// fila de Inicio. Igual que `PinnedCarousel` en Android.
struct PinnedCarousel: View {
    @Binding var ordering: Bool
    /// «Tu música» se está ordenando: aquí no se entra en la edición.
    var musicOrdering = false
    @EnvironmentObject var library: Library
    @EnvironmentObject var player: Player
    @AppStorage("pinnedOrder") private var orderRaw = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var lift = OrderLift<String>()
    /// La portada abierta con un toque (DECISIONS 122).
    @State private var abierta = Apertura<String>()
    @GestureState private var pressing = false
    /// La portada cogida desde el menú, que la edición recoge en cuanto está medida.
    @State private var desdeMenu: OrderAdopt<String>?
    @State private var cuenta = 0
    private let inset: CGFloat = 20
    private let space = "order-pinned"

    var body: some View {
        let pinned = Fijado.todos(library, order: orderRaw)
        let byID = Dictionary(pinned.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let shown = lift.order.count == pinned.count ? lift.order.compactMap { byID[$0] } : pinned
        let ids = pinned.map(\.id)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .lastTextBaseline) {
                Text(L("Fijados")).displayTitle(24)
                Spacer()
                // Sin lápiz (DECISIONS 131) y con «Hecho» en la cabecera de Biblioteca: el hueco se queda para que nada
                // baje al entrar en la edición.
                Color.clear.frame(width: 1, height: 44)
            }
            .padding(.horizontal, inset)
            if pinned.isEmpty {
                // Vacío: el hueco se queda, con lo que hay que hacer para llenarlo.
                HStack(spacing: 18) {
                    RoundedRectangle(cornerRadius: PlaylistCardV11.corner, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [5, 6]))
                        .frame(width: PlaylistCardV11.side, height: PlaylistCardV11.side)
                        .overlay(Image(systemName: "pin").font(.system(size: 30, weight: .medium)).foregroundStyle(.secondary))
                    Text(L("Fija una playlist, un álbum o una carpeta («Fijar arriba» en su menú) y lo tendrás aquí, en el orden que quieras."))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.horizontal, inset)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 18) {
                        ForEach(shown) { f in card(f) }
                    }
                    .coordinateSpace(name: space)
                    .background(OrderAnchorView(anchor: lift.anchor))
                    .onPreferenceChange(OrderFrameKey<String>.self) { lift.frames = $0; recoger() }
                    .overlay(alignment: .topLeading) { liftedCopy(byID) }
                    .overlay(alignment: .topLeading) { if ordering { OrderDebugLabel(text: lift.debug, id: "orden-registro-fijados") } }
                    .overlay(alignment: .topLeading) {
                        if ordering {
                            let moving = shown.count - (lift.drag == nil ? 0 : 1)
                            OrderDebugLabel(text: OrderLog.wiggle(moving: moving, reduced: OrderWiggle.reduced(reduceMotion)),
                                            id: "orden-temblor-fijados")
                        }
                    }
                    .carouselLayout()
                    .padding(.horizontal, carouselUsesMargins ? 0 : inset)
                    // Sitio para la sombra de la portada levantada.
                    .padding(.vertical, ordering ? 8 : 0)
                }
                .carouselScroll(inset: inset)
            }
        }
        .onAppear { lift.order = ids }
        .onChange(of: ids) { now in
            if lift.drag == nil { lift.order = now }
            if now.isEmpty { ordering = false }
        }
        .onChange(of: pressing) { on in if !on { finish() } }
        // Salir de la edición (o irse la pantalla) con una portada cogida la suelta donde está y guarda el orden.
        .onChange(of: ordering) { on in if !on { finish() } else { recoger() } }
        .onDisappear { finish() }
        .destinoAbierto($abierta) { id in byID[id]?.destino() }
    }

    private func setOrdering(_ on: Bool) {
        withAnimation(reduceMotion ? nil : .uiEaseOut(0.25)) { ordering = on }
    }

    private func save(_ ids: [String]) {
        lift.order = ids
        orderRaw = ids.joined(separator: "\n")
    }

    /// Tras el menú, con el dedo moviéndose: a la edición, con la portada cogida bajo el dedo.
    private func cogerDesdeMenu(_ key: String, _ dedo: CGPoint) {
        cuenta += 1
        desdeMenu = OrderAdopt(token: cuenta, key: key, finger: dedo,
                               grab: CGSize(width: PlaylistCardV11.side / 2, height: PlaylistCardV11.side / 2))
        setOrdering(true)
    }

    private func recoger(intentos: Int = 40) {
        guard ordering, let a = desdeMenu, lift.drag == nil else { return }
        guard lift.adopt(a.key, finger: a.finger, grab: a.grab, reduceMotion: OrderWiggle.reduced(reduceMotion),
                         canDropInto: { _, _ in false }, canSwap: { _, _ in true }, axis: .horizontal) else {
            if intentos > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { recoger(intentos: intentos - 1) } }
            return
        }
        desdeMenu = nil
        let fila = lift
        if !FingerTracker.shared.follow(near: a.finger, onMove: { p in fila.move(start: .zero, now: p) },
                                        onEnd: { _ in finish() }) { finish() }
    }

    @ViewBuilder private func card(_ f: Fijado) -> some View {
        if ordering {
            // No se toca: se coge con el dedo quieto y en su sitio queda el hueco.
            let lifted = lift.drag?.id == f.id
            let still = OrderWiggle.reduced(reduceMotion)
            ZStack(alignment: .top) {
                // Tiemblan todas menos la cogida; con «Reducir movimiento», un borde en vez del temblor (prompt 2-0).
                TarjetaFijado(fijado: f).orderWiggle(!lifted && !still, seed: f.id.hashValue).opacity(lifted ? 0 : 1)
                if lifted { OrderHole(radius: PlaylistCardV11.corner, side: PlaylistCardV11.side) }
                else if still { OrderMark(radius: PlaylistCardV11.corner, side: PlaylistCardV11.side) }
            }
            .contentShape(Rectangle())
            .gesture(OrderGesture.lift(pressing: $pressing,
                                       onLift: { lift.lift(f.id, axis: .horizontal, reduceMotion: reduceMotion) },
                                       onMove: { if lift.drag?.id == f.id { lift.move(start: $0, now: $1) } },
                                       onEnd: finish))
            .background(GeometryReader { g in
                Color.clear.preference(key: OrderFrameKey<String>.self, value: [f.id: g.frame(in: .named(space))])
            })
        } else {
            // Un toque abre; mantener pulsado sólo da el menú, aunque tarde (DECISIONS 122).
            BotonEnlace(id: f.id, apertura: $abierta) { TarjetaFijado(fijado: f) }
                .carouselFade()
                .menuPropio(arrastre: musicOrdering ? nil : { cogerDesdeMenu(f.id, $0) }) { f.menu(library, player: player) }
                .background(GeometryReader { g in
                    Color.clear.preference(key: OrderFrameKey<String>.self, value: [f.id: g.frame(in: .named(space))])
                })
        }
    }

    /// La portada levantada, encima del carrusel y en el sitio del dedo, sin animación.
    @ViewBuilder private func liftedCopy(_ byID: [String: Fijado]) -> some View {
        if let d = lift.drag, let f = byID[d.id], let r = d.slots[d.start] {
            TarjetaFijado(fijado: f)
                .frame(width: r.width, height: r.height, alignment: .top)
                .orderLifted(reduceMotion: reduceMotion)
                .offset(x: r.minX + lift.shift.width, y: r.minY + lift.shift.height)
                .accessibilityHidden(true)
        }
    }

    private func finish() {
        guard let d = lift.end(), d.changed else { return }
        save(lift.order)
    }
}
