import CoreText
import SwiftUI

/// Gaya teks `Alias/*` di Figma. Ukuran mengikuti Dynamic Type.
public enum GayaTeks {
    /// 28/36
    case display
    /// 20/28 Medium
    case title
    /// 16/24
    case subtitle
    /// 16/24 Medium
    case subtitleMedium
    /// 14/20
    case body
    /// 14/20 Medium
    case bodyMedium
    /// 12/16. Dipakai juga untuk Caption dan Overline.
    case label
    /// 12/16 Medium
    case labelMedium

    private var ukuran: (huruf: CGFloat, baris: CGFloat, acuan: Font.TextStyle) {
        switch self {
        case .display: (28, 36, .title)
        case .title: (20, 28, .title3)
        case .subtitle, .subtitleMedium: (16, 24, .callout)
        case .body, .bodyMedium: (14, 20, .body)
        case .label, .labelMedium: (12, 16, .caption)
        }
    }

    public var font: Font {
        Self.fontTerdaftar
        let nama = switch self {
        case .title, .subtitleMedium, .bodyMedium, .labelMedium: "Outfit-Medium"
        default: "Outfit-Regular"
        }
        return .custom(nama, size: ukuran.huruf, relativeTo: ukuran.acuan)
    }

    /// Selisih tinggi baris Figma dengan tinggi baris bawaan Outfit (1,26 kali ukuran huruf).
    fileprivate var jarakBaris: CGFloat { ukuran.baris - ukuran.huruf * 1.26 }

    static let fontTerdaftar: Void = {
        for nama in ["Outfit-Regular", "Outfit-Medium"] {
            guard let url = Bundle.module.url(forResource: nama, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()
}

extension View {
    public func gaya(_ gaya: GayaTeks, _ warna: Color = Warna.teksPrimary) -> some View {
        font(gaya.font)
            .lineSpacing(gaya.jarakBaris)
            .padding(.vertical, gaya.jarakBaris / 2)
            .foregroundStyle(warna)
    }
}
