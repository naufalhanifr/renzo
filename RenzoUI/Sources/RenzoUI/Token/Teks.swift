import CoreText
import SwiftUI

/// Gaya teks `Alias/*` di Figma. Ukuran mengikuti Dynamic Type.
public enum GayaTeks {
    /// 32/40 SemiBold, hanya angka utama.
    case display
    /// 22/32 Medium
    case title
    /// 18/26 Medium
    case subtitle
    /// 16/24
    case body
    /// 16/24 Medium
    case bodyMedium
    /// 14/20. Dipakai juga untuk Caption.
    case label
    /// 14/20 Medium
    case labelMedium
    /// 12/16, hanya Overline, nominal kalender, sumbu grafik, dan label tab bar.
    case kecil
    /// 12/16 Medium
    case kecilMedium

    private var ukuran: (huruf: CGFloat, baris: CGFloat, acuan: Font.TextStyle) {
        switch self {
        case .display: (32, 40, .title)
        case .title: (22, 32, .title3)
        case .subtitle: (18, 26, .headline)
        case .body, .bodyMedium: (16, 24, .callout)
        case .label, .labelMedium: (14, 20, .body)
        case .kecil, .kecilMedium: (12, 16, .caption)
        }
    }

    public var font: Font {
        Self.fontTerdaftar
        let nama = switch self {
        case .display: "Outfit-SemiBold"
        case .title, .subtitle, .bodyMedium, .labelMedium, .kecilMedium: "Outfit-Medium"
        case .body, .label, .kecil: "Outfit-Regular"
        }
        return .custom(nama, size: ukuran.huruf, relativeTo: ukuran.acuan)
    }

    /// Selisih tinggi baris Figma dengan tinggi baris bawaan Outfit (1,26 kali ukuran huruf).
    fileprivate var jarakBaris: CGFloat { ukuran.baris - ukuran.huruf * 1.26 }

    static let fontTerdaftar: Void = {
        for nama in ["Outfit-Regular", "Outfit-Medium", "Outfit-SemiBold"] {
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
