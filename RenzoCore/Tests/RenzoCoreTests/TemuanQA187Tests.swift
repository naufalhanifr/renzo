import Foundation
import Testing

@testable import RenzoCore

/// QA No 187 dan sisa No 66: (baris, nominal, biaya, pasti).
@Test(arguments: [
    ("Deposit Rp 60.000\nTotal Rp 100.000\nTotal Biaya Rp 40.000", 40_000, 0, true),
    ("Nominal Rp 50.000\nTotal Biaya Rp 52.500", 52_500, 0, nil),
    ("Total Rp 52.500\nTunai Rp 60.000\nKembali Rp 7.500\nTotal Biaya Rp 2.500", 52_500, 0, nil),
    ("Harga Rp 50.000\nTotal Biaya Rp 2.500", 2_500, 0, false),
    ("Nominal Rp 50.000\nBiaya Admin Gratis\nTotal Biaya Rp 2.500", 50_000, 0, false),
    ("Jumlah 2\nHarga Rp 50.000\nTotal Biaya Rp 2.500", 50_000, 0, false),
    ("Nominal Rp 100.000\nTotal Biaya Rp 40.000", 100_000, 40_000, false),
] as [(String, Int, Int, Bool?)])
func totalBiayaDanSisanya(teks: String, nominal: Int, biaya: Int, pasti: Bool?) {
    let hasil = Pembaca.baca(baris: teks.components(separatedBy: "\n"), diterima: .now)
    #expect(hasil?.nominal == nominal && (hasil?.biaya ?? 0) == biaya)
    if let pasti { #expect(hasil?.pasti == pasti) }
}

/// QA No 188: jam buka toko dan baris berlabel lain bukan jam transaksi, dan jamnya tidak pasti.
@Test(arguments: ["Buka 08:00 - 22:00", "Masuk 10:15", "08:00 - 22:00"])
func jamBarisLain(baris: String) throws {
    let teks = "14:06\nBerhasil\n\(baris)\nTanggal\nWaktu\n24 Des 2026\nRp 45.000\n14.05"
    let hasil = try #require(Pembaca.waktu(teks, .renzo))
    #expect(Calendar.renzo.component(.hour, from: hasil.tanggal) == 14)
}
