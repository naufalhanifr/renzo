import Foundation
import SwiftData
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

    @Test func angkaDiAtasBatasDianggapTidakTerbaca() {
        let liar = "9.000.000.000.000.000.000"
        #expect(Pembaca.pesanan(baris: ["Pajak \(liar)", "PPN \(liar)"]).pajak == 0)
        let p = Pembaca.pesanan(baris: ["Kopi Contoh 2 x \(liar)", "Teh Contoh 1 x 5.000"])
        #expect(p.item.map(\.nama) == ["Teh Contoh"])
    }

    @Test func jumlahPajakLayananDiskonBerhentiDiBatas() {
        let batas = "999.999.999.999"
        let p = Pembaca.pesanan(
            baris: ["Pajak", "Service", "Diskon"].flatMap { ["\($0) \(batas)", "\($0) \(batas)"] })
        #expect([p.pajak, p.layanan, p.diskon] == Array(repeating: Rupiah.maksimum, count: 3))
    }

    @Test @MainActor func pesananTersimpanYangLiarDisaringSaatDibaca() throws {
        let context = try wadahUji().mainContext
        let t = Transaksi(
            jenis: .pengeluaran, nominal: 50_000, judul: "Makan Uji", tanggal: .now,
            pocket: Pocket(nama: "Tunai Uji", jenis: .tunai), sumber: .manual)
        context.insert(t)
        let a = UUID()
        let liar = PesananSplit(
            item: [
                .init(nama: "Meluap", jumlah: 2, harga: .max), .init(nama: "Minus", jumlah: -1, harga: 1000),
                .init(nama: "Nol", jumlah: 0, harga: 1000), .init(nama: "Harga minus", harga: -1),
                .init(nama: "Baik", harga: 1000, pemesan: [.init(bagian: a, porsi: .max), .init(bagian: a, porsi: 0)]),
            ], pajak: .max, layanan: .min, diskon: 500)
        context.insert(StrukSplit(transaksi: t.id, pesanan: try JSONEncoder().encode(liar)))
        #expect(
            SplitBill.pesanan(t)
                == PesananSplit(item: [.init(nama: "Baik", harga: 1000)], diskon: 500))
    }

    /// No 80: deretan spasi panjang tidak membekukan pembaca, dan hasilnya sama.
    @Test func spasiPanjangDirapatkan() {
        let lebar = String(repeating: " ", count: 190)
        let mulai = Date.now
        _ = Pembaca.pesanan(baris: Array(repeating: "a" + lebar + "b", count: 500))
        #expect(Date.now.timeIntervalSince(mulai) < 3)
        #expect(
            Pembaca.pesanan(baris: ["Kopi    Contoh   2 x   25.000    50.000", "PB1     5.000"])
                == Pembaca.pesanan(baris: ["Kopi Contoh 2 x 25.000 50.000", "PB1 5.000"]))
    }
}
