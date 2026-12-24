import Foundation
import Testing

@testable import RenzoCore

/// Jumlah yang tercatat harus sama dengan uang yang keluar.
@Test(arguments: [
    // Nominal + biaya = total: terpisah.
    (["Nominal Rp 50.000", "Biaya Admin Rp 2.500", "Total Rp 52.500"], 50_000, 2_500),
    // Selain itu satu Pengeluaran sebesar total.
    (["Nominal Rp 52.500", "Biaya Admin Rp 2.500", "Total Rp 52.500"], 52_500, nil),
    (["Harga 50.000", "Biaya Pengiriman 12.000", "Biaya lainnya 2.000", "Diskon -4.000", "Total pembayaran 60.000"], 60_000, nil),
    (["Nominal Rp 50.000", "Total Rp 45.000", "Total Diskon Rp 5.000"], 45_000, nil),
    // Hanya nominal: seperti semula.
    (["Nominal Rp 50.000", "Biaya Admin Rp 2.500"], 50_000, 2_500),
    // Satu-satunya angka adalah biayanya.
    (["Transaksi Berhasil", "Biaya admin Rp2.500"], 2_500, nil),
] as [([String], Int, Int?)])
func biayaDiGambar(baris: [String], nominal: Int, biaya: Int?) throws {
    let h = try #require(Pembaca.baca(baris: baris, diterima: .now))
    #expect(h.nominal == nominal && h.biaya == biaya)
}

@Test func barisBiayaBukanPetunjukKategori() throws {
    let h = try #require(
        Pembaca.baca(baris: ["Harga 50.000", "Biaya layanan 2.000", "Total pembayaran 52.000"], diterima: .now))
    #expect(h.tebakanKategori != "Admin")
}

@Test(arguments: [
    ("Total pembayaran Rp60.000 termasuk biaya layanan Rp2.000.", 60_000, nil),
    ("Pembayaran Rp60.000 berhasil, sudah termasuk biaya layanan Rp2.000.", 60_000, nil),
    ("Pembayaran Rp60.000 berhasil, include biaya admin Rp2.000.", 60_000, nil),
    ("Pembayaran Rp60.000 berhasil, belum termasuk biaya layanan Rp2.000.", 60_000, 2_000),
    ("Transfer Rp100.000 berhasil. Biaya admin Rp2.500.", 100_000, 2_500),
] as [(String, Int, Int?)])
func biayaDiNotifikasi(isi: String, nominal: Int, biaya: Int?) throws {
    let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
    #expect(h.nominal == nominal && h.biaya == biaya && h.tebakanKategori != (biaya == nil ? "Admin" : "-"))
}
