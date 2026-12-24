import Foundation
import Testing

@testable import RenzoCore

// Kalimat karangan dari daftar bug QA. `dibaca == nil` berarti harus diabaikan.

struct Laporan: Sendable, CustomTestStringConvertible {
    var bug: Int
    var isi: String
    var jenis: JenisTransaksi?
    var nominal: Int?
    var testDescription: String { "\(bug): \(isi)" }
}

private func k(_ bug: Int, _ isi: String, _ jenis: JenisTransaksi?, _ nominal: Int? = nil) -> Laporan {
    Laporan(bug: bug, isi: isi, jenis: jenis, nominal: nominal)
}

private let laporan: [Laporan] = [
    k(18, "Transfer Rp500.000 ke DODI KARANGAN berhasil. Biaya admin Rp6.500", .pengeluaran, 500_000),
    k(19, "Top Up OVO Cash sebesar Rp100.000 berhasil", .transfer, 100_000),
    k(19, "Penarikan uang tunai Rp300.000 di ATM berhasil", .transfer, 300_000),
    k(20, "Transfer ke BCA - DODI KARANGAN sebesar Rp 1.500.000 telah berhasil.", .pengeluaran, 1_500_000),
    k(21, "Transfer Rp50k ke Dodi Karangan berhasil", .pengeluaran, 50_000),
    k(21, "Transfer Rp2 miliar ke Dodi Karangan berhasil", .pengeluaran, 2_000_000_000),
    k(21, "Transfer Rp 50 000 ke Dodi Karangan berhasil", .pengeluaran, 50_000),
    k(22, "Diskon Rp10.000 dipakai. Bayar Rp40.000 ke Toko Karangan berhasil", .pengeluaran, 40_000),
    k(22, "Hemat Rp10.000. Bayar Rp40.000 ke Toko Karangan berhasil", .pengeluaran, 40_000),
    k(22, "Total Rp50.000, diskon Rp10.000, dibayar Rp40.000", .pengeluaran, 40_000),
    k(22, "Ongkir Rp12.000. Bayar Rp62.000", .pengeluaran, 62_000),
    k(23, "Kamu bayar Rp14.000 untuk GoRide. Kasih rating driver yuk!", .pengeluaran, 14_000),
    k(23, "Trx QRIS Rp 45.000,00 di WARUNG KARANGAN 19/12 12:30", .pengeluaran, 45_000),
    k(23, "Pengeluaran sebesar Rp45.000 dari rekening Anda", .pengeluaran, 45_000),
    k(23, "Kamu baru saja menggunakan Rp45.000 di Warung Karangan", .pengeluaran, 45_000),
    k(23, "Rp50.000 dari Kantong Utama ke Dodi Karangan", .pengeluaran, 50_000),
    k(23, "Kamu mentransfer Rp20.000 ke Dodi Karangan", .pengeluaran, 20_000),
    k(23, "Biaya administrasi bulanan Rp12.500 telah didebet dari rekening Anda", .pengeluaran, 12_500),
    k(23, "Biaya admin Rp6.500 telah didebet", .pengeluaran, 6_500),
    k(24, "Kamu terima Rp75.000 dari Andi Karangan", .pemasukan, 75_000),
    k(24, "+Rp2.000.000 transfer dari ANDI KARANGAN", .pemasukan, 2_000_000),
    k(24, "Pemasukan sebesar Rp75.000 ke rekening Anda dari ANDI KARANGAN", .pemasukan, 75_000),
    k(24, "Bunga tabungan Rp1.250 telah dibayarkan.", .pemasukan, 1_250),
    k(24, "Rp75.000 dari Andi Karangan sudah mendarat di bluAccount kamu", .pemasukan, 75_000),
    k(24, "Cashback Rp5.000 udah masuk ke GoPay kamu", .pemasukan, 5_000),
    k(25, "Pesanan dibatalkan. Dana Rp27.000 telah dikembalikan ke ShopeePay kamu.", .refund, 27_000),
    k(25, "Pengembalian dana Rp27.000 sudah masuk ke ShopeePay", .refund, 27_000),
    k(25, "Rp27.000 dari Toko Karangan udah dikembaliin ke GoPay kamu", .refund, 27_000),
    k(25, "Uang kamu Rp27.000 sudah dikembalikan", .refund, 27_000),
    k(26, "Bayar Rp30.000 ke Kopi Later Karangan berhasil", .pengeluaran, 30_000),
    k(26, "Bayar Rp30.000 ke Pinjam Buku Karangan berhasil", .pengeluaran, 30_000),
    k(26, "Transfer Rp50.000 ke Andi Karangan berhasil. Catatan: bayar pinjaman kemarin", .pengeluaran, 50_000),
    k(27, "Transfer Rp50.000 ke Andi Karangan berhasil. Pesan: refund tiket", .pengeluaran, 50_000),
    k(27, "Transfer Rp50.000 ke Andi Karangan berhasil. Catatan: patungan top up game", .pengeluaran, 50_000),
    k(28, "Pembayaran Rp50.000 ke Toko Karangan tidak berhasil.", nil),
    k(28, "Pembayaran Rp50.000 belum berhasil. Coba lagi ya", nil),
    k(28, "Transfer Rp50.000 ke Dodi Karangan nggak berhasil", nil),
    k(28, "Pembayaran Rp50.000 ke Toko Karangan sudah lewat batas waktu", nil),
    k(28, "Transfer Rp50.000 ke Dodi Karangan tertunda, dana sudah dipotong", nil),
    k(28, "Transaksi Rp50.000 GAGAL. Dana telah dikembalikan ke rekening Anda", nil),
    k(57, "Pembelian Token Listrik Rp100.000 berhasil. No. Token 0000 0000 0000 0000 0000", .pengeluaran, 100_000),
    k(58, "Dana Rp75.000 telah dikredit ke rekening Anda", .pemasukan, 75_000),
    k(58, "Incoming transfer of IDR 75,000 from ANDI KARANGAN", .pemasukan, 75_000),
    k(58, "Rp75.000 sudah sampai di GoPay kamu", .pemasukan, 75_000),
    k(58, "Rp75.000 dari Andi Karangan udah nyampe", .pemasukan, 75_000),
    k(58, "Saldo nambah Rp75.000 dari Andi Karangan", .pemasukan, 75_000),
    k(59, "Pesanan dibatalkan, Rp27.000 kembali ke ShopeePay kamu", .refund, 27_000),
    k(59, "Reversal transaksi Rp27.000 telah dikreditkan ke rekening Anda", .refund, 27_000),
    k(60, "Setujui transaksi Rp500.000 di Toko Karangan", nil),
    k(60, "Autodebet Rp385.000 dijadwalkan tanggal 20", nil),
    k(60, "Deposito Rp10.000.000 sudah diperpanjang", nil),
    k(60, "Kamu sudah bayar tagihan? Bayar sekarang dan hemat Rp20.000", nil),
    k(60, "Transaksi Rp500.000 di Toko Karangan berhadiah payung. Sudah ribuan yang menerima!", nil),
    k(60, "Rp100.000 dipindahkan dari Kantong Utama ke Kantong Liburan", .transfer, 100_000),
    k(61, "Rp50.000 udah dikirim ke BCA 0000123456 BUDI CONTOH.", .pengeluaran, 50_000),
    k(9, "Kamu bisa menerima Rp75.000 dengan ajak teman. Sudah coba?", nil),
    k(29, "Masukkan PIN untuk pembayaran Rp500.000 yang sudah dibuat", nil),
    k(29, "Gunakan kode 123456 untuk transaksi Rp500.000 di Toko Karangan. Kode dikirim BRI.", nil),
    k(29, "Security code 123456 telah dikirim untuk pembayaran Rp500.000", nil),
    k(29, "Token 123456 untuk transfer Rp500.000 sudah dibuat", nil),
    k(30, "Voucher Rp25.000 sudah masuk ke akun kamu. Pakai sekarang!", nil),
    k(30, "Simpan Rp1.000.000 sekarang, bunga masuk tiap hari", nil),
    k(30, "Selamat! Pembayaran berhasil dengan voucher bisa hemat Rp15.000. Cek sekarang", nil),
    k(30, "Kirim uang Rp10.000 ke teman, menangkan motor. Sudah siap?", nil),
    k(30, "Investasi mulai Rp10.000, sudah lebih dari 1 juta nasabah bayar pakai Livin", nil),
    k(30, "Ajak teman, terima Rp50.000 per orang. Uang langsung masuk ke GoPay kamu", nil),
    k(30, "Selesaikan transaksi Rp50.000 dan terima koin. Sudah 2 dari 3 transaksi", nil),
    k(31, "Tagihan listrik Rp385.000 sudah terbit. Bayar sebelum 20 Des", nil),
    k(31, "Saatnya bayar listrik Rp385.000. Sudah siap?", nil),
    k(31, "Pesanan sudah dibuat. Segera lakukan pembayaran Rp88.000 sebelum 23:59", nil),
    k(31, "Transfer terjadwal Rp50.000 ke Dodi Karangan akan dikirim besok", nil),
    k(31, "Autodebet Rp385.000 akan dilakukan besok. Pastikan saldo sudah cukup", nil),
    k(31, "Kode pembayaran Rp385.000 sudah dibuat. Selesaikan sebelum 23:59", nil),
    k(32, "Transaksi KK Rp88.000 di TOKO KARANGAN berhasil", nil),
    k(32, "Pembayaran Rp88.000 dengan cicilan Kredivo berhasil", nil),
    k(33, "Limit transfer Anda sudah diubah menjadi Rp50.000.000", nil),
    k(33, "Kantong Liburan sudah masuk 50% dari target Rp5.000.000", nil),
    k(33, "Kamu udah bayar total Rp1.500.000 bulan ini", nil),
    k(33, "Bulan ini uang masuk Rp5.000.000 dan uang keluar Rp4.000.000", nil),
    k(33, "Barang telah diterima? Konfirmasi untuk lepas dana Rp88.000 ke penjual", nil),
    k(33, "Kiriman kamu udah diterima oleh Dodi. Ongkir Rp15.000", nil),
    k(33, "Paket COD Rp88.000 akan diterima hari ini. Siapkan pembayaran", nil),
]

/// Setiap kalimat ketiga disisihkan: hasilnya diukur terpisah.
private func meleset(_ l: Laporan) -> Bool {
    let hasil = Pembaca.baca(judul: "", isi: l.isi, app: "Livin' by Mandiri", diterima: .now)
    return hasil?.jenis != l.jenis || (l.jenis != nil && hasil?.nominal != l.nominal)
}

@Test(arguments: laporan.enumerated().filter { $0.offset % 3 != 2 }.map(\.element))
func laporanQA(l: Laporan) { #expect(!meleset(l)) }

@Test(arguments: laporan.enumerated().filter { $0.offset % 3 == 2 }.map(\.element))
func laporanQADisisihkan(l: Laporan) { #expect(!meleset(l)) }

@Test(arguments: [
    ("Dana sebesar Rp 2.000.000,- telah masuk ke rekening Anda dari PT KARANGAN JAYA", true, 2_000_000),
    ("Bunga Rp1.250 telah masuk ke rekening kamu.", true, 1_250),
    ("Transaksi sukses. -Rp45.000 di TOKO KARANGAN", false, 45_000),
    ("Rp30.000 sudah masuk ke GoPay kamu", true, 30_000),
    ("+Rp15.000 ke saldo", true, 15_000),
])
func arahTegas(isi: String, masuk: Bool, nominal: Int) {
    let hasil = Pembaca.baca(judul: "", isi: isi, app: "Uji", diterima: .now)
    #expect(hasil?.pasti == true)
    #expect(hasil?.masuk == masuk)
    #expect(hasil?.nominal == nominal)
    if isi.contains("PT KARANGAN") { #expect(hasil?.namaTerbaca == "PT Karangan Jaya") }
}

@Test func biayaAdminDipisah() {
    let hasil = Pembaca.baca(
        judul: "", isi: "Transfer Rp500.000 ke DODI KARANGAN berhasil. Biaya admin Rp6.500", app: "BCA mobile",
        diterima: .now)
    #expect(hasil?.biaya == 6_500 && hasil?.tebakanKategori != "Admin")
}

@Test func duaAngkaTanpaPetunjukDikosongkan() {
    let hasil = Pembaca.baca(
        judul: "Pembayaran berhasil", isi: "Rp50.000 Rp40.000 di Toko Karangan", app: "GoPay", diterima: .now)
    #expect(hasil != nil && hasil?.nominal == nil)
}

@Test(arguments: ["Transfer Rp200.000 berhasil.", "Rp75.000 Andi Karangan berhasil", "Transaksi Rp50.000 berhasil"])
func arahTidakJelas(isi: String) {
    #expect(Pembaca.baca(judul: "", isi: isi, app: "GoPay", diterima: .now)?.pasti == false)
}

/// Berapa bagian kalimat uji yang jatuh ke "belum pasti".
@Test func bagianBelumPasti() {
    let hasil = laporan.compactMap { Pembaca.baca(judul: "", isi: $0.isi, app: "Livin' by Mandiri", diterima: .now) }
    let ragu = laporan.filter {
        Pembaca.baca(judul: "", isi: $0.isi, app: "Livin' by Mandiri", diterima: .now)?.pasti == false
    }
    print("BELUM PASTI \(ragu.count) dari \(hasil.count): \(ragu.map(\.isi))")
    #expect(ragu.count * 100 <= hasil.count * 15)
}
