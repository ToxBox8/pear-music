import SwiftUI
import UIKit

// MARK: - «Importar música» (bloque 3, 3-E bis; DECISIONS 111, 113 y 114)
// Un solo botón (el + de Biblioteca y «Música propia») abre esta hoja. Arriba, de dónde: este dispositivo, Apple Music,
// Spotify y YouTube Music; debajo, «Otras» (SimpMusic y la copia de la biblioteca). Cada opción lleva un ⓘ con una guía
// corta, con pasos y sin jerga. Sin shu en la lista (es elegir): el único, «Importar» dentro de cada opción. La hoja
// lleva el fondo del tema y las filas de Ajustes (DECISIONS 113, PROVISIONAL: todo en `HojaConTema`). Igual que
// ui/ImportarMusica.kt de Android; diferencia aceptada: en iOS, para elegir varias se toca «Seleccionar».

/// DECISIONS 113 (PROVISIONAL): true vuelve las hojas «Importar música» y «Mover a…» al `Form` nativo de antes.
let hojaNativa = false

extension View {
    /// El fondo del tema detrás del `Form` (la luz de la carátula en Cristal, el papel de Aire, la rejilla de Neón; en
    /// Sistema, el gris de siempre). Igual que `HojaConTema` de Android.
    @ViewBuilder func hojaConTema() -> some View { if hojaNativa { self } else { self.themed() } }
    /// Las filas y tarjetas de Ajustes en una sección de la hoja.
    @ViewBuilder func filaDeHoja() -> some View { if hojaNativa { self } else { self.glassRow() } }
}

/// El final de una tarea en una hoja (p. ej. «Verano 2026» importada): la mascota, el ✓ en verde con el título (el color
/// nunca es la única pista), el detalle en `.primary` (es lo que explica) y `boton` como el único shu de la pantalla.
/// Igual que `ResultadoHoja` de Android.
struct ResultadoHoja: View {
    let pose: String
    let titulo: String
    let detalle: String
    let boton: String
    let id: String
    let accion: () -> Void
    var body: some View {
        Section {
            VStack(spacing: 0) {
                Mascota(pose: pose, escala: 0.8)
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green).accessibilityHidden(true)
                    Text(titulo).font(.title2).multilineTextAlignment(.center)
                }
                .padding(.top, 14)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Text(detalle).font(.subheadline).foregroundStyle(.primary).multilineTextAlignment(.center).padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 12)
            .listRowBackground(Color.clear)
            .accessibilityIdentifier("resultadoHoja")
        }
        Section {
            Button(boton, action: accion)
                .buttonStyle(PillButtonStyle(prominent: true)).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                .accessibilityIdentifier(id)
        }
    }
}

/// Un aviso dentro de su tarjeta: icono en `tinte` y texto en `.primary` (docs/COLOR.md: error y éxito no son marca).
struct TarjetaAviso: View {
    let texto: String
    let icono: String
    let tinte: Color
    var body: some View {
        Section {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: icono).foregroundStyle(tinte).accessibilityHidden(true)
                Text(texto).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        }
        .filaDeHoja()
    }
}

/// De dónde se importa.
enum Origen: String, CaseIterable, Hashable {
    case dispositivo, appleMusic, spotify, youTube, simpMusic, csv, copia

    var titulo: String {
        switch self {
        case .dispositivo: return L("Desde este dispositivo")
        case .appleMusic: return L("Desde Apple Music")
        case .spotify: return L("Desde Spotify")
        case .youTube: return L("Desde YouTube Music")
        case .simpMusic: return L("Desde SimpMusic")
        case .csv: return L("Archivo CSV de Exportify")
        case .copia: return L("Importar copia de la biblioteca")
        }
    }
    var subtitulo: String {
        switch self {
        // iOS: en el selector de Archivos se toca «Seleccionar» (diferencia aceptada; Android: «Mantén pulsada…»).
        case .dispositivo: return L("Tus archivos de audio. Toca «Seleccionar» para elegir varias.")
        case .appleMusic: return L("Con el enlace de una playlist")
        case .spotify: return L("Con el enlace o con un archivo de Exportify")
        case .youTube: return L("Con el enlace de una playlist o un álbum. Llegan exactas.")
        case .simpMusic: return L("Su copia .backup")
        case .csv: return L("Listas largas de Spotify")
        case .copia: return L("Un library.json de Jiyu Pulse, sin borrar nada")
        }
    }
    var icono: String {
        switch self {
        case .dispositivo: return "iphone"
        case .appleMusic, .spotify, .youTube: return "link"
        case .simpMusic: return "clock.arrow.circlepath"
        case .csv: return "doc.text"
        case .copia: return "square.and.arrow.down"
        }
    }
    /// El logo oficial (docs/legal/marcas-terceros.md, DECISIONS 114 y bloque N), tal cual y sin teñir: con los iconos
    /// «De colores», Apple Music el suyo de color y Spotify el verde sólo si la fila es blanca o negra pura y opaca (lo
    /// dice su guía: tema Sistema en claro); si no, negro en claro y blanco en oscuro. YouTube Music no ofrece su icono a
    /// terceros: sólo el nombre, con el icono de enlace. Como `Origen.logo()` de Android.
    func logo(oscuro: Bool, color: Bool, filaPura: Bool) -> String? {
        switch self {
        case .appleMusic: return color ? "marca-apple-music-color" : (oscuro ? "marca-apple-music-blanco" : "marca-apple-music-negro")
        case .spotify: return color && filaPura ? "marca-spotify-verde" : (oscuro ? "marca-spotify-blanco" : "marca-spotify-negro")
        default: return nil
        }
    }
    /// Los pasos de la guía de cada opción: frases cortas, en el orden en que se hacen. Iguales que Android salvo el de
    /// elegir varias (en iOS, «Seleccionar»).
    var pasos: [String] {
        switch self {
        case .dispositivo: return [
            L("Toca «Desde este dispositivo». Se abre el selector de archivos de tu móvil."),
            L("Busca tus canciones. Suelen estar en «Audio», «Música» o «Descargas»."),
            L("Para elegir varias, toca «Seleccionar» y después toca las que quieras."),
            L("Toca «Seleccionar» o «Abrir». Jiyu Pulse hace una copia de cada una."),
            L("Cuando acabe, puedes borrar los originales si quieres ahorrar espacio."),
        ]
        case .appleMusic: return [
            L("Abre la playlist en Apple Music."),
            L("Toca ⋯ (los tres puntos) › Compartir › Copiar enlace."),
            L("Vuelve aquí, toca «Desde Apple Music» y después «Pegar»."),
            L("Toca «Importar». Buscamos cada canción en YouTube Music y te enseñamos las dudosas antes de guardar."),
        ]
        case .spotify: return [
            L("Abre la playlist en Spotify y toca ⋯ › Compartir › Copiar enlace."),
            L("Vuelve aquí, toca «Desde Spotify», «Pegar» e «Importar». Así llegan unas 100 canciones como mucho."),
            L("¿Es más larga? En el navegador, entra en exportify.app y toca «Get started» para entrar con tu cuenta de Spotify."),
            L("Busca la playlist y toca «Export»: se guarda un archivo .csv en Descargas."),
            L("Aquí, en «Desde Spotify», toca «Elegir el archivo de Exportify» y elige ese archivo."),
        ]
        case .youTube: return [
            L("Abre la playlist o el álbum en YouTube Music (o en YouTube)."),
            L("Toca Compartir › Copiar enlace."),
            L("Vuelve aquí, toca «Desde YouTube Music», «Pegar» e «Importar»."),
            L("No hace falta iniciar sesión, pero la lista tiene que ser pública u oculta: las privadas no se pueden leer."),
        ]
        case .simpMusic: return [
            L("En SimpMusic, ve a Ajustes › Copia de seguridad y haz una copia. Se guarda un archivo .backup."),
            L("Aquí, en «Más opciones», toca «Desde SimpMusic» y elige ese archivo."),
            L("Marca las playlists que quieras traer y toca «Importar»."),
        ]
        case .csv: return [
            L("En el navegador, entra en exportify.app y toca «Get started» para entrar con tu cuenta de Spotify."),
            L("Busca la playlist y toca «Export»: se guarda un archivo .csv en Descargas."),
            L("Aquí, en «Más opciones», toca «Archivo CSV de Exportify» y elige ese archivo. Vienen todas las canciones."),
        ]
        case .copia: return [
            L("En el otro móvil, abre Inicio › ⋯ › Ajustes › Ayuda y soporte › Tus datos › «Exportar copia». Se guarda un archivo library.json."),
            L("Pásalo a este móvil (por ejemplo, por correo o con tu nube)."),
            L("Aquí, en «Más opciones», toca «Importar copia de la biblioteca» y elige ese archivo. Se añade lo que no tengas y no se borra nada."),
        ]
        }
    }
}

/// Lo que se apila en la hoja: el enlace de un servicio o la guía de una opción.
enum PasoImportar: Hashable { case enlace(Origen), guia(Origen) }

/// La lista de la hoja (bloque N): arriba Spotify, Apple Music, YouTube Music y este dispositivo; plegado en «Más
/// opciones» (`importMore`, como Android), SimpMusic, el CSV de Exportify y la copia de la biblioteca. «Exportar copia»
/// está en Ajustes › Ayuda y soporte › Tus datos. `elegir` abre una opción; `guia`, su ⓘ.
struct ListaImportar: View {
    let elegir: (Origen) -> Void
    let guia: (Origen) -> Void
    let activa: Bool
    @AppStorage("importMore") private var abierto = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Section {
            ForEach([Origen.spotify, .appleMusic, .youTube, .dispositivo], id: \.self) { FilaOrigen(o: $0, elegir: elegir, guia: guia) }
        }
        .filaDeHoja()
        .disabled(!activa)
        Section {
            Button {
                withAnimation(reduceMotion ? nil : .uiEaseOut(0.25)) { abierto.toggle() }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Más opciones")).foregroundStyle(Color(uiColor: .label))
                        Text(L("SimpMusic, archivo CSV y copia de la biblioteca")).font(.footnote).foregroundStyle(Color(uiColor: .secondaryLabel))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Color(uiColor: .tertiaryLabel))
                        .rotationEffect(.degrees(abierto ? 180 : 0))
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(abierto ? L("Abierto") : L("Cerrado"))
            .accessibilityIdentifier("masOpcionesImportar")
            if abierto {
                ForEach([Origen.simpMusic, .csv, .copia], id: \.self) { FilaOrigen(o: $0, elegir: elegir, guia: guia) }
            }
        }
        .filaDeHoja()
        .disabled(!activa)
    }
}

private struct FilaOrigen: View {
    let o: Origen
    let elegir: (Origen) -> Void
    let guia: (Origen) -> Void
    @Environment(\.colorScheme) private var scheme
    @AppStorage("iconStyle") private var estilo = ""
    @AppStorage("theme") private var tema = AppTheme.glass.rawValue
    var body: some View {
        HStack(spacing: 0) {
            Button { elegir(o) } label: {
                HStack(spacing: 12) {
                    // Fila blanca pura: sólo en el tema Sistema en claro (en oscuro, el gris de las filas no es negro puro).
                    let pura = tema == AppTheme.plain.rawValue && scheme == .light
                    if let logo = o.logo(oscuro: scheme == .dark, color: !EstiloIconos.monocromo(elegido: estilo, tema: tema), filaPura: pura) {
                        // El logo tal cual, a 26 pt (por encima del mínimo de Spotify, con su zona libre).
                        Image(logo).resizable().renderingMode(.original).scaledToFit().frame(width: 26, height: 26).frame(width: 28)
                            .accessibilityHidden(true)
                    } else {
                        Image(systemName: o.icono).font(.body).frame(width: 28).foregroundStyle(Color(uiColor: .label)).accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(o.titulo).foregroundStyle(Color(uiColor: .label))
                        Text(o.subtitulo).font(.footnote).foregroundStyle(Color(uiColor: .secondaryLabel)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("origen-\(o.rawValue)")
            // ⓘ: 44 pt, del color del texto secundario (sin shu: no es la acción de la fila).
            Button { guia(o) } label: {
                Image(systemName: "info.circle").font(.title3).foregroundStyle(Color(uiColor: .secondaryLabel))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Cómo se hace: {0}", o.titulo))
            .accessibilityIdentifier("guia-\(o.rawValue)")
        }
    }
}

/// La guía de una opción: los pasos numerados y, debajo, el botón para hacerlo ya.
struct GuiaImportar: View {
    let o: Origen
    let hacerlo: () -> Void
    var body: some View {
        Section {
            Text(o.titulo).font(.title2).accessibilityAddTraits(.isHeader).listRowBackground(Color.clear)
        }
        Section {
            ForEach(Array(o.pasos.enumerated()), id: \.offset) { i, paso in
                HStack(alignment: .top, spacing: 12) {
                    // El número del paso, en relleno neutro (no es una acción).
                    Text("\(i + 1)").font(.footnote.weight(.semibold)).frame(width: 26, height: 26)
                        .background(Circle().fill(Color(.systemFill)))
                    Text(paso).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
        }
        .filaDeHoja()
        Section {
            Button(action: hacerlo) { Label(L("Hacerlo ahora"), systemImage: o.icono).foregroundStyle(.tint).frame(minHeight: 44) }
                .accessibilityIdentifier("hacerloAhora")
        }
        .filaDeHoja()
    }
}
