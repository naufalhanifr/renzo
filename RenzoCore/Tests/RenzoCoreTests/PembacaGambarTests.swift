import Foundation
import Testing

@testable import RenzoCore

@Test func buktiTransfer() {
    let h = Pembaca.baca(
        baris: [
            "Transfer Berhasil", "19 Des 2026 12:30", "Nama Penerima", "BUDI CONTOH", "Nominal Rp 50.000",
            "Biaya Admin Rp 2.500", "Total Rp 52.500",
        ], diterima: .now)
    #expect(h?.nominal == 50_000 && h?.biaya == 2_500 && h?.namaTerbaca == "Budi Contoh")
    #expect(h?.tanggal == tgl(2026, 12, 19, 12, 30))
}

@Test func strukBelanja() {
    let h = Pembaca.baca(
        baris: [
            "TOKO KARANGAN", "Kasir: 01", "19/12/2026 09:15", "Roti 12.000", "Susu 18.000", "Subtotal 30.000",
            "TOTAL 30.000", "Tunai 50.000", "Kembali 20.000",
        ], diterima: .now)
    #expect(h?.nominal == 30_000 && h?.namaTerbaca == "Toko Karangan" && h?.jenis == .pengeluaran)
}

@Test(arguments: [["Transaksi Gagal", "Rp 50.000"], ["Halo"], []])
func gambarBukanTransaksi(baris: [String]) { #expect(Pembaca.baca(baris: baris, diterima: .now) == nil) }
