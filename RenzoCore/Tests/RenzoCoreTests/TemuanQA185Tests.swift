import Foundation
import Testing

@testable import RenzoCore

/// QA No 185.
@Test(arguments: [
    (["Total Belanja Rp 50.000", "Diskon -Rp 5.000", "Total Potong Saldo Rp 45.000"], 45_000),
    (["Total Harga Rp 100.000", "Diskon Rp 60.000", "Total Potong Saldo Rp 40.000"], 40_000),
    (["Total Rp 46.000", "Total Limit Tersisa Rp 5.000.000"], 46_000),
])
func totalPotongSaldo(baris: [String], nominal: Int) {
    #expect(Pembaca.baca(baris: baris, diterima: .now)?.nominal == nominal)
}

/// QA No 186: keterangan masuk Perlu Dicek "belum pasti", transaksi sungguhan tetap pasti.
@Test(arguments: [
    ("Ringkasan bulan November: pengeluaran Rp1.200.000", false),
    ("Bulan lalu kamu belanja Rp1.200.000. Lihat rinciannya", false),
    ("Kini biaya admin Rp6.500 per transfer", false),
    ("Mulai 1 Januari biaya admin jadi Rp6.500", false),
    ("Pembayaran tagihan bulan lalu Rp1.200.000 berhasil", true),
    ("Transfer Rp50.000 berhasil. Biaya admin Rp6.500", true),
    ("Biaya admin bulanan Rp6.500 telah didebet", true),
])
func keteranganBelumPasti(isi: String, pasti: Bool) {
    #expect(Pembaca.baca(judul: "", isi: isi, app: "Livin' by Mandiri", diterima: .now)?.pasti == pasti)
}
