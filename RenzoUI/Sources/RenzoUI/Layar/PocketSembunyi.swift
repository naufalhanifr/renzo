import RenzoCore
import SwiftData
import SwiftUI

/// Pocket yang disembunyikan, bisa ditampilkan lagi.
struct PocketSembunyi: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @Query(filter: #Predicate<Pocket> { $0.disembunyikan }, sort: \Pocket.urutan) private var pocket: [Pocket]
    @Query private var pengaturan: [Pengaturan]
    @State private var pesan: PesanToast?

    var body: some View {
        let sembunyi = pengaturan.first?.saldoDisembunyikan ?? false
        HalamanIsian("Pocket disembunyikan", kembali: { tutup() }) {
            ForEach(pocket) { p in
                VStack(spacing: Spasi.s8) {
                    BarisIsian(
                        "\(p.nama) · \(p.jenis.label)",
                        nilai: sembunyi ? "Rp ••••••" : Rupiah.teks(Hitung.saldo(p)), panah: false)
                    Button("Tampilkan lagi") {
                        // Dihitung sebelum menyimpan: daftarnya langsung berkurang sesudahnya.
                        let terakhir = pocket.count == 1
                        do {
                            try KelolaPocket.tampilkan(p, context)
                            if terakhir { tutup() }
                        } catch {
                            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
                        }
                    }
                    .buttonStyle(.kedua)
                }
                .padding(Spasi.s8)
                .permukaan(Warna.card, elevasi: .satu)
            }
        }
        .toast($pesan)
    }
}
