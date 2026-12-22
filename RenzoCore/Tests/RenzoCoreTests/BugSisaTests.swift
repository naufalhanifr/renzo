import Foundation
import Testing

@testable import RenzoCore

private func baca(_ isi: String, _ app: String = "Uji") -> HasilBaca? {
    Pembaca.baca(judul: "", isi: isi, app: app, diterima: .now)
}

@Test(arguments: [
    ("Transfer of IDR 250,000.00 to DODI KARANGAN was successful.", "Dodi Karangan"),
    ("Andi Karangan udah kirim Rp75.000", "Andi Karangan"),
    ("Andi Karangan mengirimkan Rp75.000", "Andi Karangan"),
    ("Andi Karangan mentransfer Rp75.000", "Andi Karangan"),
    ("Transfer Rp75.000 ke M. Dodi Karangan berhasil", "M. Dodi Karangan"),
    ("Bayar Rp20.000 ke Teman Kopi Karangan berhasil", "Teman Kopi Karangan"),
    ("Bayar Rp20.000 ke Total Karangan berhasil", "Total Karangan"),
    ("Transfer Rp75.000 ke BANK DKI DODI KARANGAN berhasil", "Dodi Karangan"),
    ("Transfer Rp75.000 ke BANK MEGA DODI KARANGAN berhasil", "Dodi Karangan"),
    ("Bayar Rp20.000 ke Dana Karangan Store berhasil", "Dana Karangan Store"),
    ("Bayar Rp20.000 ke Permata Karangan Salon berhasil", "Permata Karangan Salon"),
    ("Transfer Rp75.000 ke DODI KARANGAN 19 Des 2026 berhasil", "Dodi Karangan"),
    ("Bayar Rp20.000 di WARUNG KARANGAN 19/12 12:30 berhasil", "Warung Karangan"),
])
func namaTerbaca(isi: String, nama: String) {
    let terbaca = baca(isi)?.namaTerbaca
    #expect(terbaca == nama, "\(terbaca ?? "nil")")
}

@Test(arguments: [
    ("Transfer 50.000 rupiah ke Dodi Karangan berhasil", 50_000),
    ("Transfer 50.000 ke Dodi Karangan berhasil", 50_000),
    ("Transfer Rp1.500 .000 ke Dodi Karangan berhasil", 1_500_000),
])
func nominalTanpaRp(isi: String, nominal: Int) {
    #expect(baca(isi)?.nominal == nominal)
}

@Test(arguments: [
    ("Isi saldo DANA Rp100.000 via BCA berhasil", "DANA"),
    ("Saldo OVO kamu bertambah Rp100.000 dari top up BCA", "OVO"),
])
func asalTopUp(isi: String, app: String) {
    let hasil = baca(isi, app)
    #expect(hasil?.namaTerbaca == "BCA")
    #expect(hasil?.masuk == true)
    #expect(hasil?.jenis == .transfer)
}

@Test func topUpDanDanaPenjualan() {
    #expect(baca("Top-up GoPay 0800000000 sebesar Rp100.000 berhasil", "BCA mobile")?.namaTerbaca?.lowercased() == "gopay")
    #expect(baca("Top up Rp100.000 berhasil. Saldo GoPay kamu Rp150.000", "GoPay")?.namaTerbaca == nil)
    let jual = baca("Dana penjualan Rp88.000 sudah masuk ke saldo ShopeePay kamu", "Shopee")
    #expect(jual?.masuk == true)
    #expect(jual?.pasti == true)
}
