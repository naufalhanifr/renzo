import RenzoCore
import SwiftData
import SwiftUI

/// "Perlu dicek": hasil baca yang menunggu konfirmasi.
struct DaftarPerluDicek: View {
    @Environment(\.dismiss) private var tutup
    @Query(sort: \PerluDicek.tanggal, order: .reverse) private var semua: [PerluDicek]
    @State private var kartu: PerluDicek?

    @Environment(\.accessibilityReduceMotion) private var diam

    var body: some View {
        // Biaya admin yang induknya masih menunggu tidak tampil sendiri.
        let daftar = Pencatat.tampil(semua)
        HalamanIsian("Perlu Dicek", kembali: { tutup() }) {
            if daftar.isEmpty {
                EmptyState(
                    ikon: "success", judul: "Semua Sudah Dicek",
                    isi: "Tidak ada transaksi yang menunggu konfirmasi.")
                .setinggi(0.8)
            } else {
                Text("Belum tercatat. Ketuk untuk konfirmasi.")
                    .gaya(.body, Warna.teksSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // Lazy: barisnya bisa ratusan.
                LazyVStack(spacing: 0) {
                    ForEach(daftar) { p in
                        if !p.terhapus {
                            Button { kartu = p } label: {
                                BarisTransaksi(p, denganTanggal: true, pemisah: p !== daftar.last)
                            }
                            .buttonStyle(.baris)
                            .transition(.opacity.animation(Gerak.pudar))
                        }
                    }
                }
                .permukaan(Warna.card, elevasi: .satu)
                .animation(diam ? nil : Gerak.pindah, value: daftar.map(\.id))
            }
        }
        .kartuKonfirmasi($kartu, lanjut: true)
    }
}
