import SwiftUI

/// `Button` di Figma. Tombol utama ditaruh paling kanan.
public struct GayaTombol: ButtonStyle {
    enum Tipe { case primary, secondary, tertiary, destructive }

    let tipe: Tipe
    @Environment(\.isEnabled) private var aktif

    public func makeBody(configuration: Configuration) -> some View {
        let ditekan = configuration.isPressed
        configuration.label
            .gaya(.labelMedium, warnaTeks)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Spasi.s20)
            .padding(.vertical, Spasi.s8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .permukaan(latar(ditekan), garis: garis, elevasi: ditekan || !aktif ? nil : elevasi)
            .contentShape(.rect)
    }

    private var warnaTeks: Color {
        if !aktif { return Warna.teksDisabled }
        return tipe == .primary || tipe == .destructive ? Warna.teksOnPrimary : Warna.teksPrimary
    }

    private func latar(_ ditekan: Bool) -> Color {
        switch tipe {
        case .primary: aktif ? (ditekan ? Warna.aksiPressed : Warna.aksi) : Warna.aksiDisabled
        case .secondary: ditekan ? Warna.subtle : Warna.card
        case .tertiary: ditekan ? Warna.subtle : .clear
        case .destructive: Warna.bahaya.opacity(ditekan ? 0.85 : 1)
        }
    }

    private var garis: Color? {
        guard tipe == .secondary else { return nil }
        return aktif ? Warna.garisStrong : Warna.garisSubtle
    }

    private var elevasi: Elevasi? {
        switch tipe {
        case .primary: .duaGelap
        case .secondary: .duaTerang
        case .tertiary: nil
        case .destructive: .duaGelap
        }
    }
}

extension ButtonStyle where Self == GayaTombol {
    public static var utama: GayaTombol { GayaTombol(tipe: .primary) }
    public static var kedua: GayaTombol { GayaTombol(tipe: .secondary) }
    public static var ketiga: GayaTombol { GayaTombol(tipe: .tertiary) }
    /// Untuk menghapus yang tidak bisa dibatalkan.
    public static var hapus: GayaTombol { GayaTombol(tipe: .destructive) }
}

/// Tombol ikon di header: lingkaran 36, area sentuh 44.
public struct TombolIkon: View {
    let ikon: String
    let label: String
    var titik = false
    let aksi: () -> Void

    public init(ikon: String, label: String, titik: Bool = false, aksi: @escaping () -> Void) {
        self.ikon = ikon
        self.label = label
        self.titik = titik
        self.aksi = aksi
    }

    public var body: some View {
        Button(action: aksi) {
            Image(ikon: ikon)
                .foregroundStyle(Warna.ikonPrimary)
                .frame(width: 36, height: 36)
                .permukaan(Warna.card, radius: Radius.pill, elevasi: .satu)
                .overlay(alignment: .topLeading) {
                    if titik {
                        Circle()
                            .fill(Warna.bahaya)
                            .frame(width: 8, height: 8)
                            .background { Circle().fill(Warna.card).padding(-1) }
                            .offset(x: 20, y: 8)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
