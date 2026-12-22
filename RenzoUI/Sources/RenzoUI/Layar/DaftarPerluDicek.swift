import RenzoCore
import SwiftData
import SwiftUI

/// "Perlu dicek": hasil baca yang menunggu konfirmasi.
struct DaftarPerluDicek: View {
    @Environment(\.dismiss) private var tutup
    @Query(sort: \PerluDicek.tanggal, order: .reverse) private var daftar: [PerluDicek]
    @State private var kartu: PerluDicek?

    var body: some View {
        HalamanIsian("Perlu dicek", kembali: { tutup() }) {
            if daftar.isEmpty {
                EmptyState(
                    ikon: "receipt", judul: "Semua sudah dicek",
                    isi: "Tidak ada transaksi yang menunggu konfirmasi.")
                .containerRelativeFrame(.vertical) { tinggi, _ in tinggi * 0.8 }
            } else {
                Text("Belum tercatat. Ketuk untuk konfirmasi.")
                    .gaya(.body, Warna.teksSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 0) {
                    ForEach(daftar) { p in
                        Button { kartu = p } label: {
                            BarisTransaksi(p, denganTanggal: true, pemisah: p !== daftar.last)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .permukaan(Warna.card, elevasi: .satu)
            }
        }
        .kartuKonfirmasi($kartu)
    }
}
