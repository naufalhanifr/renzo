import RenzoCore
import SwiftData
import SwiftUI

/// Pocket yang disembunyikan, bisa ditampilkan lagi.
struct PocketSembunyi: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    // Disaring di sini, bukan lewat `#Predicate`: query bersaring di layar yang didorong membuat NavigationStack
    // menggambar ulang tanpa henti, dan app membeku.
    @Query(sort: \Pocket.urutan) private var semua: [Pocket]
    private var pocket: [Pocket] { semua.filter(\.disembunyikan) }
    @Query private var pengaturan: [Pengaturan]
    @State private var pesan: PesanToast?

    var body: some View {
        let sembunyi = pengaturan.first?.saldoDisembunyikan ?? false
        HalamanIsian("Pocket Disembunyikan", kembali: { tutup() }) {
            ForEach(pocket) { p in
                VStack(spacing: Spasi.s8) {
                    Tumpuk(jarak: Spasi.s12) {
                        HStack(spacing: 0) {
                            // Nama panjang dipotong; jenisnya tetap utuh di baris yang sama.
                            Text(p.nama).gaya(.body, Warna.teksSecondary).lineLimit(1)
                            Text(" · \(p.jenis.label)").gaya(.body, Warna.teksSecondary).fixedSize()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // Saldo mengambil lebarnya dulu; di huruf sangat besar ia turun ke bawah nama.
                        Text(sembunyi ? "Rp ••••••" : Rupiah.teks(Hitung.saldo(p))).gaya(.body)
                            .nominalUtuh().layoutPriority(1)
                    }
                    .padding(Spasi.s12)
                    .accessibilityElement(children: .combine)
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
