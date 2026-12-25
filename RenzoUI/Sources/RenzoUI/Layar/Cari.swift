import RenzoCore
import SwiftData
import SwiftUI

/// "Cari": Transaksi di semua Periode, dari Judul, Kategori, Pocket, atau nominal.
struct Cari: View {
    @Environment(\.dismiss) private var tutup
    @Query private var transaksi: [Transaksi]
    @State private var kata = ""
    @State private var dilihat: Transaksi?
    var body: some View {
        let hasil = Hitung.cari(kata, di: transaksi)
        HalamanIsian("Cari", kembali: { tutup() }) {
            Input("Semua Periode", contoh: "Nama, Kategori, Pocket, nominal", nilai: $kata)
                .autocorrectionDisabled()
            if !hasil.isEmpty {
                LazyVStack(spacing: 0) {
                    ForEach(hasil) { t in
                        if !t.terhapus {
                            Button { dilihat = t } label: {
                                BarisTransaksi(t, denganTanggal: true, pemisah: t !== hasil.last)
                                    .keteranganTurun()
                            }
                            .buttonStyle(.baris)
                        }
                    }
                }
                .permukaan(Warna.card, elevasi: .satu)
                .transition(.ganti)
            } else if !kata.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                EmptyState(
                    ikon: "search32", judul: "Tidak Ada Hasil",
                    isi: "Coba Nama, Kategori, Pocket, atau nominal lain.")
            }
        }
        .detailTransaksi($dilihat)
    }
}
