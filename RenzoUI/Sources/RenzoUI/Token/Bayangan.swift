import SwiftUI

/// Style `Elevation/*` di Figma.
public enum Elevasi {
    case satu, duaTerang, duaGelap, tiga

    fileprivate struct Lapis: Hashable {
        let warna: Color, y: CGFloat, blur: CGFloat, spread: CGFloat
    }

    fileprivate var lapis: [Lapis] {
        let ambient = Warna.bayanganAmbient, key = Warna.bayanganKey
        return switch self {
        case .satu: [Lapis(warna: ambient, y: 1, blur: 2, spread: 0), Lapis(warna: ambient, y: 4, blur: 12, spread: -4)]
        case .duaTerang: [Lapis(warna: key, y: 1, blur: 2, spread: 0), Lapis(warna: ambient, y: 6, blur: 12, spread: -4)]
        case .duaGelap: [Lapis(warna: key, y: 2, blur: 4, spread: 0), Lapis(warna: key, y: 8, blur: 16, spread: -6)]
        case .tiga: [
                Lapis(warna: ambient, y: 2, blur: 6, spread: 0),
                Lapis(warna: key, y: 12, blur: 24, spread: -6),
                Lapis(warna: ambient, y: 24, blur: 48, spread: -12),
            ]
        }
    }

    /// Garis terang 1 poin di tepi atas.
    fileprivate var sorot: Color {
        switch self {
        case .duaTerang: .white
        case .duaGelap: .white.opacity(0.24)
        case .satu, .tiga: .clear
        }
    }
}

extension View {
    /// Latar kartu, tombol, atau ubin: isi, garis tepi, dan bayangan.
    public func permukaan(
        _ warna: Color,
        radius: CGFloat = Radius.kartu,
        garis: Color? = nil,
        tebalGaris: CGFloat = 1,
        elevasi: Elevasi? = nil
    ) -> some View {
        background {
            let bentuk = RoundedRectangle(cornerRadius: radius, style: .circular)
            ZStack {
                ForEach(elevasi?.lapis ?? [], id: \.self) { lapis in
                    bentuk
                        .inset(by: -lapis.spread)
                        .fill(warna.shadow(.drop(color: lapis.warna, radius: lapis.blur / 2, y: lapis.y)))
                }
                bentuk.fill(warna.shadow(.inner(color: elevasi?.sorot ?? .clear, radius: 0, y: 1)))
                if let garis { bentuk.strokeBorder(garis, lineWidth: tebalGaris) }
            }
        }
    }
}
