import Foundation
import Testing

@testable import RenzoCore

/// Struk karangan.
struct StrukPesananTests {
    private func ringkas(_ p: PesananSplit) -> [String] { p.item.map { "\($0.nama)|\($0.jumlah)|\($0.harga)" } }

    @Test func tigaBentukBarisPesananDanPotongan() {
        let p = Pembaca.pesanan(baris: [
            "14.05", "WARUNG UJI", "Jl. Contoh 1", "Telp 021 5550000", "19/12/2026 12:30",
            "Nasi Goreng 2 x 25.000 50.000", "Sate Ayam", "1 x 20.000 20.000", "4 Es Teh 20.000",
            "Kerupuk Rp 3.000", "3 Bakwan 10.000",
            "Subtotal 103.000", "PB1 10% 10.300", "Service Charge 5.150", "Diskon -3.000", "Total 115.450",
            "Tunai 120.000", "Kembali 4.550",
        ])
        #expect(
            ringkas(p) == [
                "Nasi Goreng|2|25000", "Sate Ayam|1|20000", "Es Teh|4|5000", "Kerupuk|1|3000",
                "3× Bakwan|1|10000",
            ])
        #expect((p.pajak, p.layanan, p.diskon) == (10_300, 5_150, 3_000))
        #expect(p.selisih(dari: 115_450) == 0 && p.selisih(dari: 120_000) == 4_550)
    }

    @Test func tanpaPesananDanAngkaBesarTidakMeluap() {
        #expect(Pembaca.pesanan(baris: ["Transfer Berhasil", "Nominal Rp 50.000 termasuk PPN"]).item.count <= 1)
        let besar = PesananSplit(item: (0..<300).map { _ in .init(nama: "A", jumlah: .max, harga: .max) })
        #expect(besar.jumlahTertulis == Rupiah.maksimum)
    }
}
