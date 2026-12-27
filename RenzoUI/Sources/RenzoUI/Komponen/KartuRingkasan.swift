import SwiftUI

/// Kartu hitam di atas Home: Total Saldo, serta Pemasukan dan Pengeluaran satu Periode.
public struct KartuRingkasan: View {
    var label = "Total Saldo"
    let total: String
    var keterangan = "Semua Pocket"
    /// Tanpa keduanya, kartu hanya berisi satu angka.
    var pemasukan: String?
    var pengeluaran: String?
    /// Satuan kecil di kanan angka, misalnya "per hari".
    var satuan: String?

    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    public init(total: String, pemasukan: String, pengeluaran: String) {
        self.total = total
        self.pemasukan = pemasukan
        self.pengeluaran = pengeluaran
    }

    /// Satu angka saja: Saldo total dan saldo satu Pocket.
    public init(label: String, nilai: String, satuan: String? = nil, keterangan: String) {
        self.satuan = satuan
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
                if let satuan {
                    // Tidak muat sebaris: satuannya turun, angkanya tidak ikut mengecil.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: Spasi.s4) {
                            angka.fixedSize()
                            Text(satuan).gaya(.label, Warna.teksOnPrimary).fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            angka
                            Text(satuan).gaya(.label, Warna.teksOnPrimary)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(total) \(satuan)")
                } else {
                    angka
                }
                // Baris yang dipisah pemanggil masing-masing mengecil, tidak patah.
                if keterangan.contains("\n") {
                    ForEach(keterangan.components(separatedBy: "\n"), id: \.self) {
                        Text($0).gaya(.label, Warna.teksOnPrimary).nominalUtuh()
                    }
                } else {
                    Text(keterangan).gaya(.label, Warna.teksOnPrimary)
                }
            }
            .accessibilityElement(children: .combine)
            if let pemasukan, let pengeluaran {
                rincian {
                    kotak("Pemasukan", pemasukan, Warna.pemasukanOnInverse)
                    kotak("Pengeluaran", pengeluaran, Warna.pengeluaranOnInverse)
                }
                // Kedua kotak setinggi yang tertinggi, juga saat satu angkanya mengecil.
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(Spasi.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) { ornamen }
        .clipShape(.rect(cornerRadius: Radius.kartu))
        .permukaan(Warna.inverse, elevasi: .duaGelap)
    }

    private var angka: some View {
        Text(total)
            .gaya(.display, Warna.teksOnPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .angkaBergerak(total)
    }

    private func kotak(_ judul: String, _ nilai: String, _ warna: Color) -> some View {
        VStack(alignment: .leading, spacing: Spasi.s2) {
            Text(judul).gaya(.label, Warna.teksOnInverseMuted)
            Text(nilai).gaya(.bodyMedium, warna).nominalUtuh().angkaBergerak(nilai)
        }
        .padding(Spasi.s12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Warna.kacaGelapIsi, in: .rect(cornerRadius: Radius.isi))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.isi).strokeBorder(Warna.kacaGelapGaris)
        }
        .overlay {
            // Kilau 1 di tepi atas, di dalam garis.
            RoundedRectangle(cornerRadius: Radius.isi - 1).inset(by: 0.5)
                .stroke(LinearGradient(colors: [Warna.kacaGelapKilau, .clear], startPoint: .top, endPoint: .center))
                .padding(1)
        }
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
