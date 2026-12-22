import SwiftUI

/// `Chip Kategori`: ikon dan nama dalam pil.
public struct ChipKategori: View {
    let nama: String
    let ikon: String
    let terpilih: Bool
    let ketuk: () -> Void

    public init(_ nama: String, ikon: String, terpilih: Bool, ketuk: @escaping () -> Void) {
        self.nama = nama
        self.ikon = ikon
        self.terpilih = terpilih
        self.ketuk = ketuk
    }

    public var body: some View {
        Button(action: ketuk) {
            HStack(spacing: Spasi.s8) {
                Image(ikon: ikon)
                Text(nama).gaya(.label, terpilih ? Warna.teksOnPrimary : Warna.teksPrimary)
            }
            .foregroundStyle(terpilih ? Warna.teksOnPrimary : Warna.ikonPrimary)
            .padding(.leading, Spasi.s12)
            .padding(.trailing, Spasi.s16)
            .frame(minHeight: 40)
            .permukaan(
                terpilih ? Warna.aksi : Warna.card, radius: Radius.pill,
                garis: terpilih ? nil : Warna.garisSubtle, elevasi: terpilih ? .duaGelap : nil)
            .padding(.vertical, Spasi.s2)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(terpilih ? .isSelected : [])
    }
}
