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
