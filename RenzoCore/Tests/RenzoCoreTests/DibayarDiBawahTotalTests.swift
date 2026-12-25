import Foundation
import Testing
@testable import RenzoCore

/// Struk dengan "Dibayar", "Jumlah Bayar", "Bayar", atau "Nominal" di bawah total: hubungan angkanya yang menentukan.
private let strukDibayar: [([String], Int)] = [
    (["Total Belanja Rp 50.000", "Diskon -Rp 5.000", "Dibayar Rp 45.000"], 45_000),
    (["Total", "Rp 45.000", "Dibayar", "Rp 50.000", "Kembali", "Rp 5.000"], 45_000),
    (["Total Rp 45.000", "Jumlah Bayar Rp 50.000", "Kembalian Rp 5.000"], 45_000),
    (["Total Rp 45.000", "Bayar Rp 50.000", "Kembali Rp 5.000"], 45_000),
    (["Total Rp 100.000", "Dibayar Rp 40.000", "Sisa Rp 60.000"], 40_000),
    (["Total Rp 100.000", "Sudah Dibayar Rp 40.000", "Sisa Rp 60.000"], 40_000),
    (["Total Belanja Rp 50.000", "Biaya Layanan Rp 2.500", "Diskon -Rp 5.000", "Nominal Rp 47.500"], 47_500),
    (["Total Belanja Rp 50.000", "Biaya Layanan Rp 2.500", "Jumlah Bayar Rp 52.500"], 52_500),
    (["Subtotal Rp 50.000", "Biaya Layanan Rp 2.500", "Diskon -Rp 5.000", "Jumlah Bayar Rp 47.500"], 47_500),
    (["Harga Rp 50.000", "Biaya Layanan Rp 2.500", "Diskon -Rp 5.000", "Jumlah Bayar Rp 47.500"], 47_500),
    (["Total Harga Rp 50.000", "Biaya Layanan Rp 2.500", "Diskon -Rp 5.000", "Jumlah Bayar Rp 47.500"], 47_500),
    (["Total Rp 102.500", "Nominal Rp 100.000", "Biaya Admin Rp 2.500"], 102_500),
    (["Nominal Rp 50.000", "Biaya Admin Rp 2.500", "Biaya Layanan Rp 1.000", "Total Transaksi Rp 53.500"], 53_500),
    (["Nominal Rp 50.000", "Biaya Admin Rp 2.500", "Cashback -Rp 1.000", "Total Transaksi Rp 51.500"], 51_500),
]

@Test(arguments: strukDibayar)
func hubunganDibayar(baris: [String], uang: Int) {
    let h = Pembaca.baca(baris: ["Pembayaran Berhasil"] + baris, diterima: .now)
    #expect((h?.nominal ?? 0) + (h?.biaya ?? 0) == uang && h?.pasti == true)
}

@Test(arguments: [
    ["Total Rp 50.000", "Dibayar Rp 45.000"],
    ["Total Rp 100.000", "Dibayar Rp 40.000", "Sisa Saldo Rp 60.000"],
    ["Total Rp 100.000", "Uang Muka Rp 40.000", "Sisa Rp 60.000"],
    ["Total Rp 100.000", "DP Rp 40.000", "Sisa Rp 60.000"],
    ["Nominal Rp 50.000", "Biaya Admin Rp 2.500", "Biaya Layanan Rp 1.000"],
    ["Nominal Rp 50.000", "Biaya Admin Rp 2.500", "Cashback -Rp 1.000"],
])
func dibayarTanpaHubunganBelumPasti(baris: [String]) {
    #expect(Pembaca.baca(baris: ["Pembayaran Berhasil"] + baris, diterima: .now)?.pasti == false)
}

private func notif(_ isi: String) -> HasilBaca? {
    Pembaca.baca(judul: "", isi: isi, app: "Livin' by Mandiri", diterima: .now)
}

@Test func biayaPerTransaksiMilikTransaksinya() {
    let h = notif("Transfer Rp50.000 berhasil. Biaya admin Rp2.500 per transaksi")
    #expect(h?.nominal == 50_000 && h?.biaya == 2_500)
    #expect(h?.pasti == notif("Transfer Rp50.000 berhasil. Biaya admin Rp2.500")?.pasti)
    let umum = notif("Transfer Rp50.000 berhasil. Mulai 1 Januari biaya admin menjadi Rp6.500")
    #expect(umum?.biaya == nil && umum?.pasti == notif("Transfer Rp50.000 berhasil")?.pasti)
}

@Test func biayaDiSampingTotalPembayaran() {
    let termasuk = notif("Transfer Rp50.000 ke Toko Uji berhasil, biaya admin Rp2.500 (termasuk).")
    #expect(termasuk?.nominal == 50_000 && termasuk?.biaya == nil)
    let ragu = notif("Total pembayaran Rp50.000 ke Toko Uji berhasil, biaya admin Rp2.500.")
    #expect(ragu?.pasti == false)
    let tambah = notif("Pembayaran Rp50.000 ditambah biaya admin Rp2.500, total pembayaran Rp52.500.")
    #expect(tambah?.nominal == 50_000 && tambah?.biaya == 2_500)
}
