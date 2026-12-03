import SwiftUI
import UIKit

/// La mascota (3-C; brandbook págs. 15-19 y MARCA/mascota/GUIA.md). Una pose por pantalla como mucho, nunca como logo,
/// nunca triste ni con hambre. Las 11 poses están en Assets (`mascota-<pose>`, @2x/@3x, las mismas imágenes que
/// `drawable-xhdpi/xxhdpi` de Android) a UNA sola escala: la pose de pie, «brazos cruzados», mide 132 pt de alto, así
/// que cada una trae su propio tamaño en pt y nadie la estira; `escala` las reduce todas por el mismo factor (p. ej.
/// 0,6 en una tarjeta). No se redibuja, no se recolorea, no se gira ni se deforma. Decorativa: VoiceOver no la lee.
/// Igual que `Mascota(pose, escala)` de Android (ui/Mascota.kt).
struct Mascota: View {
    /// El nombre de la pose: «brazos-cruzados», «comiendo-pulsos», «con-cascos», «con-movil», «corriendo»,
    /// «de-espaldas», «dormida», «enamorada», «pensando», «saltando» o «victoria».
    let pose: String
    var escala: CGFloat = 1
    var body: some View {
        let tam = UIImage(named: "mascota-\(pose)")?.size ?? CGSize(width: 90, height: 132)
        Image("mascota-\(pose)").resizable().interpolation(.high)
            .frame(width: tam.width * escala, height: tam.height * escala)
            .accessibilityHidden(true)
    }
}

/// «Comer pulsos» (3-C paso B, preparada para la tienda de la 3.1; todavía no la usa ninguna pantalla). Cada vez que
/// `disparo` cambia (y es > 0) caen tres monedas al cuenco de «comiendo pulsos», una tras otra (80 ms entre ellas,
/// 360 ms cada una, con la curva de la marca) y en cada una la mascota da un saltito de 4 pt y vuelve: unos 720 ms.
/// Sólo se mueve la imagen entera. Las monedas son washi con el símbolo de dos arcos en sumi y la línea de tinta (lo
/// decidió Toxbox: sin shu). Con «Reducir movimiento» no se mueve nada ni sale ninguna moneda. Igual que
/// `MascotaComiendo` de Android.
struct MascotaComiendo: View {
    let disparo: Int
    var escala: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var salto: CGFloat = 0
    /// Las monedas en vuelo: su número y si ya han caído (0 arriba → 1 dentro del cuenco).
    @State private var monedas: [Int: CGFloat] = [:]

    private static let numero = 3
    private static let entre: UInt64 = 80_000_000
    private static let caida = 0.36

    var body: some View {
        ZStack(alignment: .bottom) {
            Mascota(pose: "comiendo-pulsos", escala: escala).offset(y: salto)
            ForEach(monedas.keys.sorted(), id: \.self) { i in
                let p = monedas[i] ?? 0
                Moneda(escala: escala)
                    .offset(x: (i % 2 == 0 ? -14 : 14) * (1 - p), y: -150 * escala + 110 * escala * p)
                    .opacity(p < 0.8 ? 1 : 0)
                    .accessibilityIdentifier("monedaPulso")
            }
        }
        .task(id: disparo) {
            guard disparo > 0, !reduceMotion else { return }
            monedas = [:]
            await withTaskGroup(of: Void.self) { grupo in
                for i in 0..<Self.numero {
                    grupo.addTask { @MainActor in
                        try? await Task.sleep(nanoseconds: UInt64(i) * Self.entre)
                        monedas[i] = 0
                        withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: Self.caida)) { monedas[i] = 1 }
                        try? await Task.sleep(nanoseconds: UInt64(Self.caida * 1_000_000_000))
                        monedas[i] = nil
                        // Al entrar en el cuenco: saltito hacia arriba y vuelta.
                        withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.09)) { salto = -4 }
                        try? await Task.sleep(nanoseconds: 90_000_000)
                        withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.13)) { salto = 0 }
                    }
                }
            }
        }
    }
}

private struct Moneda: View {
    let escala: CGFloat
    var body: some View {
        let d = 26 * escala
        ZStack {
            Circle().fill(Tokens.Brand.washi)
            Circle().strokeBorder(Tokens.Brand.sumi, lineWidth: 1.5)
            SimboloPulsos(lado: d * 0.6).foregroundStyle(Tokens.Brand.sumi)
        }
        .frame(width: d, height: d)
        .accessibilityHidden(true)
    }
}
