import SwiftUI

/// Kartu hitam di atas Home: Total Saldo, serta Pemasukan dan Pengeluaran satu Periode.
public struct KartuRingkasan: View {
    var label = "Total Saldo"
    let total: String
    var keterangan = "Semua Pocket"
    /// Tanpa keduanya, kartu hanya berisi satu angka.
    var pemasukan: String?
    var pengeluaran: String?

    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    public init(total: String, pemasukan: String, pengeluaran: String) {
        self.total = total
        self.pemasukan = pemasukan
        self.pengeluaran = pengeluaran
    }

    /// Satu angka saja: Saldo total dan saldo satu Pocket.
    public init(label: String, nilai: String, keterangan: String) {
        self.label = label
        total = nilai
        self.keterangan = keterangan
    }

    public var body: some View {
        let rincian = ukuranHuruf.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spasi.s8))
            : AnyLayout(HStackLayout(spacing: Spasi.s8))
        VStack(alignment: .leading, spacing: Spasi.s12) {
            VStack(alignment: .leading, spacing: Spasi.s4) {
                Text(label).gaya(.label, Warna.teksOnPrimary)
                Text(total)
                    .gaya(.display, Warna.teksOnPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .angkaBergerak(total)
                Text(keterangan).gaya(.label, Warna.teksOnPrimary)
            }
            .accessibilityElement(children: .combine)
            if let pemasukan, let pengeluaran {
                rincian {
                    kotak("Pemasukan", pemasukan, Warna.pemasukan)
                    kotak("Pengeluaran", pengeluaran, Warna.pengeluaran)
                }
            }
        }
        .padding(Spasi.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) { ornamen }
        .clipShape(.rect(cornerRadius: Radius.kartu))
        .permukaan(Warna.inverse, elevasi: .duaGelap)
    }

    private func kotak(_ judul: String, _ nilai: String, _ warna: Color) -> some View {
        VStack(alignment: .leading, spacing: Spasi.s2) {
            Text(judul).gaya(.label, Warna.teksSecondary)
            Text(nilai).gaya(.body, warna).lineLimit(1).minimumScaleFactor(0.5).angkaBergerak(nilai)
        }
        .padding(Spasi.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Warna.card, in: .rect(cornerRadius: Radius.isi))
        .accessibilityElement(children: .combine)
    }

    /// Lingkaran sepusat di sudut kanan atas, titik pusatnya 32 dari kanan dan 16 dari atas.
    private var ornamen: some View {
        ZStack {
            Circle().fill(.white.opacity(0.2)).frame(width: 140, height: 140).blur(radius: 32).offset(x: 8, y: -8)
            ForEach([96, 160, 224], id: \.self) { sisi in
                Circle().strokeBorder(.white.opacity(0.2)).frame(width: CGFloat(sisi), height: CGFloat(sisi))
            }
        }
        .frame(width: 0, height: 0)
        .offset(x: -32, y: 16)
        .accessibilityHidden(true)
    }
}
