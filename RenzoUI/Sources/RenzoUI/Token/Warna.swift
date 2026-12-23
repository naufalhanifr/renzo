import SwiftUI

/// Koleksi Semantic di Figma Design System. Light dan Dark bernilai sama, jadi cukup satu nilai.
public enum Warna {
    public static let teksPrimary = Color(hex: 0x17181C)
    public static let teksSecondary = Color(hex: 0x3A3D45)
    public static let teksTertiary = Color(hex: 0x6B6F7A)
    public static let teksDisabled = Color(hex: 0x9A9EA8)
    public static let teksOnPrimary = Color.white

    public static let pemasukan = Color(hex: 0x1C4FB8)
    public static let pengeluaran = Color(hex: 0xB81C1C)
    public static let sukses = Color(hex: 0x007F38)
    public static let peringatan = Color(hex: 0xAC4B00)
    public static let bahaya = Color(hex: 0xB81C1C)
    public static let info = Color(hex: 0x00729B)

    public static let page = Color(hex: 0xF8F8F9)
    public static let card = Color.white
    public static let subtle = Color(hex: 0xF1F2F4)
    public static let inverse = Color(hex: 0x17181C)
    public static let latarSukses = Color(hex: 0xE5F8E8)
    public static let latarPeringatan = Color(hex: 0xFFEEE6)
    public static let latarBahaya = Color(hex: 0xFAE8E8)
    public static let latarInfo = Color(hex: 0xE4F5FE)

    public static let garisSubtle = Color(hex: 0xE4E6EA)
    public static let garisStrong = Color(hex: 0xC9CCD3)
    public static let garisFocus = Color(hex: 0x17181C)
    public static let pemisah = Color(hex: 0xF1F2F4)

    public static let aksi = Color(hex: 0x17181C)
    public static let aksiPressed = Color(hex: 0x3A3D45)
    public static let aksiDisabled = Color(hex: 0xE4E6EA)

    public static let ikonPrimary = Color(hex: 0x17181C)
    public static let ikonSecondary = Color(hex: 0x6B6F7A)

    public static let kacaIsi = Color.white.opacity(0.65)
    public static let kacaGaris = Color.white.opacity(0.60)
    // Kaca di atas permukaan gelap.
    public static let kacaGelapIsi = Color.white.opacity(0.12)
    public static let kacaGelapGaris = Color.white.opacity(0.20)
    public static let kacaGelapKilau = Color.white.opacity(0.18)
    public static let teksOnInverseMuted = Color.white.opacity(0.80)
    public static let pemasukanOnInverse = Color(hex: 0xC4D8FF)
    public static let pengeluaranOnInverse = Color(hex: 0xFFC9C9)
    public static let tirai = Color(hex: 0x17181C).opacity(0.40)

    static let bayanganAmbient = Color(hex: 0x17181C).opacity(0.06)
    static let bayanganKey = Color(hex: 0x17181C).opacity(0.12)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
