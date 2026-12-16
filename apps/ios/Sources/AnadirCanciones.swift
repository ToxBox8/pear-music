import SwiftUI

// «Añadir canciones» a una playlist (bloque N, DECISIONS 129; como `ui/AnadirCanciones.kt` de Android): sin escribir, tus
// favoritos y lo escuchado hace poco; al escribir, todo YouTube Music. Tocar una canción la añade al momento y tocarla
// otra vez (✓) la quita: no hay «Guardar», así que se sale con «‹». Crece desde el botón «Añadir canciones» (iOS 18+).

/// Tus favoritos y, después, lo escuchado hace poco que no esté ya en ellos (por id, o la misma canción en otra subida).
func sugeridas(favoritos: [Song], recientes: [Song]) -> (favoritos: [Song], recientes: [Song]) {
    var ids = Set<String>()
    var nombres = Set<String>()
    func nueva(_ s: Song) -> Bool {
        let id = ids.insert(s.id).inserted
        let nombre = nombres.insert("\(s.title.trimmingCharacters(in: .whitespaces).lowercased())|\(s.artist.trimmingCharacters(in: .whitespaces).lowercased())").inserted
        return nombre && id
    }
    return (Array(favoritos.filter(nueva).prefix(40)), Array(recientes.filter(nueva).prefix(20)))
}

struct AnadirCancionesView: View {
    let playlistID: UUID
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) private var dismiss
    @State private var texto = ""
    @State private var resultados: [Song]?
    @State private var fallo = false
    @State private var alAbrir: Set<String> = []

    var body: some View {
        NavigationStack {
            if let p = library.playlists.first(where: { $0.id == playlistID }) {
                let dentro = Set(p.songs.map(\.id))
                let sug = sugeridas(favoritos: library.favorites, recientes: library.recents)
                let q = texto.trimmingCharacters(in: .whitespaces)
                let nuevas = dentro.subtracting(alAbrir).count
                List {
                    Section {
                        Text(nuevas == 0 ? L("Toca una canción para añadirla a «{0}».", p.name)
                             : nuevas == 1 ? L("1 añadida a «{0}»", p.name) : L("{0} añadidas a «{1}»", nuevas, p.name))
                            .font(.footnote).foregroundStyle(.secondary)
                            .accessibilityIdentifier("cuantasAnadidas")
                            .listRowBackground(Color.clear)
                    }
                    if q.isEmpty {
                        if !sug.favoritos.isEmpty {
                            Section(L("Tus favoritos")) { ForEach(sug.favoritos) { fila($0, dentro: dentro) } }
                        }
                        if !sug.recientes.isEmpty {
                            Section(L("Escuchado hace poco")) { ForEach(sug.recientes) { fila($0, dentro: dentro) } }
                        }
                        if sug.favoritos.isEmpty && sug.recientes.isEmpty { nota(L("Busca una canción para añadirla")) }
                    } else if fallo {
                        nota(L("No se pudo buscar. Revisa tu conexión."))
                    } else if let r = resultados {
                        if r.isEmpty { nota(L("Sin resultados")) } else { Section { ForEach(r) { fila($0, dentro: dentro) } } }
                    } else {
                        HStack { Spacer(); ProgressView(); Spacer() }.padding(.top, 40).listRowBackground(Color.clear)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .themed()
                .searchable(text: $texto, placement: .navigationBarDrawer(displayMode: .always), prompt: L("Canciones, álbumes, artistas…"))
                .navigationTitle(L("Añadir canciones"))
                .navigationBarTitleDisplayMode(.inline)
                .conAtras()
                .onAppear { if alAbrir.isEmpty { alAbrir = dentro } }
                // Busca sola al dejar de escribir; lo que se vuelva a escribir la corta.
                .task(id: q) {
                    fallo = false
                    resultados = nil
                    guard !q.isEmpty else { return }
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    guard !Task.isCancelled else { return }
                    do {
                        let r = try await YTClient.search(q)
                        var vistas = Set<String>()
                        resultados = r.filter { vistas.insert($0.id).inserted }
                    } catch { if !Task.isCancelled { fallo = true } }
                }
            }
        }
    }

    private func nota(_ t: String) -> some View {
        Text(t).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).padding(.top, 40).listRowBackground(Color.clear)
    }

    private func fila(_ s: Song, dentro: Set<String>) -> some View {
        let si = dentro.contains(s.id)
        return Button {
            if si { library.remove(songID: s.id, from: playlistID) }
            else if let p = library.playlists.first(where: { $0.id == playlistID }) { library.add(s, to: p) }
        } label: {
            HStack(spacing: 12) {
                CoverImage(url: s.thumb(160)).frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.title).font(.body.weight(.semibold)).lineLimit(1)
                    Text(s.artist).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: si ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 24)).foregroundStyle(si ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .frame(width: 44, height: 44)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(s.title), \(s.artist). " + (si ? L("Añadida. Toca para quitarla.") : L("Toca para añadirla.")))
        .accessibilityIdentifier("anadir-\(s.id)")
    }
}
