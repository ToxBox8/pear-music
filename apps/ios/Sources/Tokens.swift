// Generado por shared/design/gen_tokens.py desde shared/design/tokens.json. No editar a mano.
import SwiftUI

enum Tokens {
    enum Brand {
        static let shu = Color(hex: 0xF4511E)
        static let shuDeep = Color(hex: 0xA3300E)
        static let shuTextLight = Color(hex: 0xB5330F)
        static let shuTextDark = Color(hex: 0xFF6B3D)
        static let kincha = Color(hex: 0xE3A93B)
        static let sumi = Color(hex: 0x0E0E10)
        static let washi = Color(hex: 0xF3EFE6)
    }
    static let artworkFallback: [Color] = [Color(hex: 0xF4511E), Color(hex: 0xE3A93B), Color(hex: 0xA3300E)]

    struct ThemeSpec {
        let name: String
        let blurb: String
        let accent: Color
        /// Acento para texto e iconos sueltos (4,5:1 sobre el fondo), en claro y en oscuro.
        let accentTextLight: Color
        let accentTextDark: Color
        let onAccent: Color
        let scheme: ColorScheme?
        let rounded: Bool
        let maxRadius: CGFloat
    }
    static let themes: [String: ThemeSpec] = [
        "air": ThemeSpec(name: "Aire", blurb: "Plata con Helvetica negra y un anillo de puntos.", accent: Color(hex: 0x111111), accentTextLight: Color(hex: 0x111111), accentTextDark: Color(hex: 0x111111), onAccent: Color(hex: 0xFFFFFF), scheme: .light, rounded: false, maxRadius: 40),
        "glass": ThemeSpec(name: "Cristal", blurb: "Luz difusa con los colores de la carátula.", accent: Color(hex: 0xF4511E), accentTextLight: Color(hex: 0xB5330F), accentTextDark: Color(hex: 0xFF6B3D), onAccent: Color(hex: 0x0E0E10), scheme: nil, rounded: false, maxRadius: 40),
        "neon": ThemeSpec(name: "Neón", blurb: "Rejilla synthwave que avanza mientras suena.", accent: Color(hex: 0xFF2BD6), accentTextLight: Color(hex: 0xFF2BD6), accentTextDark: Color(hex: 0xFF2BD6), onAccent: Color(hex: 0xFFFFFF), scheme: .dark, rounded: true, maxRadius: 40),
        "plain": ThemeSpec(name: "Sistema", blurb: "Sin efectos ni fondos animados.", accent: Color(hex: 0xF4511E), accentTextLight: Color(hex: 0xB5330F), accentTextDark: Color(hex: 0xFF6B3D), onAccent: Color(hex: 0x0E0E10), scheme: nil, rounded: false, maxRadius: 40),
    ]
    static let themeOrder = ["glass", "air", "neon", "plain"]
    static let defaultTheme = "glass"

    enum Radius {
        static let row: CGFloat = 14
        static let card: CGFloat = 16
        static let artworkSmall: CGFloat = 12
        static let artworkCard: CGFloat = 16
        static let artworkPlayer: CGFloat = 22
        static let pill: CGFloat = 14
        static let sheet: CGFloat = 28
        static let playlistCard: CGFloat = 28
        static let miniPlayer: CGFloat = 22
        static let formGroup: CGFloat = 26
    }
    enum TypeSize {
        static let largeTitle: CGFloat = 34
        static let title: CGFloat = 28
        static let title2: CGFloat = 22
        static let title3: CGFloat = 20
        static let headline: CGFloat = 17
        static let body: CGFloat = 17
        static let callout: CGFloat = 16
        static let subheadline: CGFloat = 15
        static let footnote: CGFloat = 13
        static let caption: CGFloat = 12
        static let caption2: CGFloat = 11
        static let displayLibrary: CGFloat = 40
        static let displayScreen: CGFloat = 30
        static let displaySection: CGFloat = 24
        static let displayBalance: CGFloat = 56
    }
    static let playlistPalettes: [[Color]] = [
        [Color(hex: 0xFF5C8C), Color(hex: 0xFA994D)],
        [Color(hex: 0x8C59FF), Color(hex: 0xF266D9)],
        [Color(hex: 0x3380FF), Color(hex: 0x59D9FF)],
        [Color(hex: 0x26BF8C), Color(hex: 0x99F273)],
        [Color(hex: 0xFF9E1A), Color(hex: 0xFFD94D)],
        [Color(hex: 0xF2334D), Color(hex: 0x8C1A73)],
        [Color(hex: 0x404066), Color(hex: 0x8080B3)],
        [Color(hex: 0x1AB3BF), Color(hex: 0x4D66F2)],
    ]
    static let holoRainbow: [Color] = [Color(hex: 0xFF3B30), Color(hex: 0xFF9500), Color(hex: 0xFFE600), Color(hex: 0x34C759), Color(hex: 0x00C7FF), Color(hex: 0x3D5BFF), Color(hex: 0xB34DFF)]
    enum AirLight {
        static let paper = Color(hex: 0xE7E9EC)
        static let panel = Color(hex: 0xD6D9DE)
        static let wheel = Color(hex: 0xF8F9FB)
        static let hub = Color(hex: 0xC9CDD3)
        static let ink = Color(hex: 0x111214)
        static let muted = Color(hex: 0x62666D)
        static let dotOff = Color(hex: 0xA9AEB5)
    }
    enum AirDark {
        static let paper = Color(hex: 0x111112)
        static let panel = Color(hex: 0x1E1E20)
        static let wheel = Color(hex: 0x2C2C2F)
        static let hub = Color(hex: 0x19191B)
        static let ink = Color(hex: 0xFFFFFF)
        static let muted = Color(hex: 0x9A9A9E)
        static let dotOff = Color(hex: 0x4A4A4E)
    }
    enum FolderLight {
        static let tab = Color(hex: 0xEBCC90)
        static let paper = Color(hex: 0xF3EFE6, opacity: 0.941)
        static let edge = Color(hex: 0xFFFFFF, opacity: 0.902)
        static let well = Color(hex: 0x787880, opacity: 0.141)
    }
    enum FolderDark {
        static let tab = Color(hex: 0x5C4927)
        static let paper = Color(hex: 0x2A2722)
        static let edge = Color(hex: 0xFFFFFF, opacity: 0.078)
        static let well = Color(hex: 0xFFFFFF, opacity: 0.078)
    }
    /// Tejas de los iconos de Ajustes (docs/COLOR.md): nunca para texto ni botones.
    struct IconTile { let light: Color; let dark: Color }
    enum IconTiles {
        static let ai = IconTile(light: Color(hex: 0x2E4A8B), dark: Color(hex: 0x4A68B0))
        static let ruri = IconTile(light: Color(hex: 0x1F5FAE), dark: Color(hex: 0x3175CE))
        static let asagi = IconTile(light: Color(hex: 0x0B6F7A), dark: Color(hex: 0x12818C))
        static let wakatake = IconTile(light: Color(hex: 0x2D7449), dark: Color(hex: 0x358454))
        static let matcha = IconTile(light: Color(hex: 0x56702A), dark: Color(hex: 0x617E31))
        static let fuji = IconTile(light: Color(hex: 0x6A4C9C), dark: Color(hex: 0x8465BD))
        static let nezumi = IconTile(light: Color(hex: 0x5C626D), dark: Color(hex: 0x707581))
    }
    static let iconDefaultStyle: [String: String] = ["glass": "color", "air": "mono", "neon": "color", "plain": "color"]
    enum Motion {
        static let easeOut: (Double, Double, Double, Double) = (0.23, 1, 0.32, 1)
        static let easeGrow: (Double, Double, Double, Double) = (0.3, 0.2, 0.1, 1)
        static let fast: Double = 0.15
        static let normal: Double = 0.25
        static let back: Double = 0.32
        static let slow: Double = 0.42
    }
}
