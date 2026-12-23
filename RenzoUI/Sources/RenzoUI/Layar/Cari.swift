import RenzoCore
import SwiftData
import SwiftUI

/// "Cari": Transaksi di semua Periode, dari Judul, Kategori, Pocket, atau nominal.
struct Cari: View {
    @Environment(\.dismiss) private var tutup
    @Query private var transaksi: [Transaksi]
    @State private var kata = ""
    @State private var dilihat: Transaksi?
    /// Dari Stats: hanya Periode ini.
    var periode: Periode?

    /// Selama isian belum diubah, hasilnya persis Kategori atau sub ini, sama dengan angka di Stats.
    private var kategori: Kategori?

    init() {}

    init(kategori: Kategori, periode: Periode) {
        _kata = State(initialValue: kategori.jalur)
        self.kategori = kategori
        self.periode = periode
    }

    var body: some View {
        let dalam = transaksi.filter { periode?.memuat($0.tanggal) ?? true }
        let hasil = kategori.flatMap { k in
            kata == k.jalur ? Hitung.milik(k, di: dalam) : nil
        } ?? Hitung.cari(kata, di: dalam)
        HalamanIsian("Cari", kembali: { tutup() }) {
            Input(periode.map { "\($0.pendek) \(Calendar.renzo.component(.year, from: $0.selesai))" } ?? "Semua Periode", contoh: "Judul, Kategori, Pocket, nominal", nilai: $kata)
                .autocorrectionDisabled()
            if !hasil.isEmpty {
                LazyVStack(spacing: 0) {
                    ForEach(hasil) { t in
                        if !t.terhapus {
                            Button { dilihat = t } label: {
                                BarisTransaksi(t, denganTanggal: true, pemisah: t !== hasil.last)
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
                    isi: "Coba Judul, Kategori, Pocket, atau nominal lain.")
            }
        }
        .detailTransaksi($dilihat)
    }
}
