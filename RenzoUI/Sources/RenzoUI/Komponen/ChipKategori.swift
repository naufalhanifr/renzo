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
        Button {
            Getar.pilih()
            ketuk()
        } label: {
            LabelChip(nama: nama, ikon: ikon, terpilih: terpilih).animation(Gerak.pudar, value: terpilih)
        }
        .buttonStyle(.kartu)
        .accessibilityAddTraits(terpilih ? .isSelected : [])
    }
}

/// Isi chip, dipakai juga oleh tombol `intent` di snippet.
struct LabelChip: View {
    let nama: String
    let ikon: String?
    let terpilih: Bool

    var body: some View {
        HStack(spacing: Spasi.s8) {
            if let ikon { Image(ikon: ikon) }
            Text(nama).gaya(.labelMedium, terpilih ? Warna.teksOnPrimary : Warna.teksPrimary)
        }
        .foregroundStyle(terpilih ? Warna.teksOnPrimary : Warna.ikonPrimary)
        .padding(.leading, ikon == nil ? Spasi.s16 : Spasi.s12)
        .padding(.trailing, Spasi.s16)
        .frame(minHeight: 40)
        .permukaan(
            terpilih ? Warna.aksi : Warna.card, radius: Radius.pill,
            garis: terpilih ? nil : Warna.garisSubtle, elevasi: terpilih ? .duaGelap : nil)
        .padding(.vertical, Spasi.s2)
        .contentShape(.rect)
    }
}
