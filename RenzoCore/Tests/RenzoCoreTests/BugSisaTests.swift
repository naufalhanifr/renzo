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

@Test(arguments: [
    "Kamu telah mengirim Rp100.000 ke DODI KARANGAN",
    "Kamu mengirimkan Rp100.000 ke Dodi Karangan.",
    "Kamu telah membeli pulsa Rp50.000",
    "Dana sebesar Rp75.000 telah ditransfer ke Dodi Karangan.",
    "Pajak bunga Rp250 telah didebet",
])
func keluarTegas(isi: String) {
    #expect(baca(isi)?.pasti == true)
    #expect(baca(isi)?.masuk == false)
}

@Test(arguments: [
    "Pembatalan transaksi Rp50.000 berhasil",
    "Uang kembali Rp50.000 untuk Toko Karangan",
    "Top up Rp100.000 berhasil",
    "Transfer Rp100.000 ke rekening kamu",
])
func arahRagu(isi: String) {
    #expect(baca(isi)?.pasti == false)
}

@Test(arguments: [
    "Transfer Rp0 ke Dodi Karangan berhasil",
    "Tabungan berjangka mulai Rp500.000, bunga 6% per tahun",
    "Setujui pembayaran Rp250.000 di aplikasi dalam 3 menit",
])
func bukanUangBerpindah(isi: String) {
    #expect(baca(isi) == nil)
}

@Test(arguments: ["terpakai", "kepakai", "dipakai", "digunakan"])
func terpakaiBerartiKeluar(kata: String) {
    let hasil = baca("Transaksi Rp25.000 dengan Kantin Uji berhasil \(kata)")
    #expect(hasil?.pasti == true && hasil?.masuk == false)
}

@Test func pembayaranDiterimaTanpaPetunjukRagu() {
    #expect(baca("Pembayaran Rp75.000 diterima")?.pasti == false)
    #expect(baca("Pembayaran Rp75.000 ke Toko Karangan sudah diterima")?.masuk == false)
    #expect(baca("Pembayaran kamu Rp75.000 sudah diterima")?.pasti == true)
}

@Test(arguments: [
    ("Honor Rp900.000 sudah cair ke rekeningmu", JenisTransaksi.pemasukan),
    ("Barang retur diterima. Rp12.000 balik ke OVO kamu", .refund),
    ("Rp80.000 dari rekening BNI kamu sudah jadi saldo OVO", .transfer),
    ("Tono Uji bayar patungan ke kamu Rp17.500", .pemasukan),
])
func uangMasukDikenali(isi: String, jenis: JenisTransaksi) {
    let hasil = baca(isi, "OVO")
    #expect(hasil?.jenis == jenis && hasil?.masuk == true && hasil?.pasti == true)
    if jenis == .transfer { #expect(hasil?.namaTerbaca == "BNI") }
}

@Test(arguments: [
    "Jangan beritahu angka 135790 ke siapa pun. Dipakai untuk bayar Rp10.000",
    "Ada permintaan bayar Rp10.000 dari perangkat lain",
    "Punya Rp500.000 nganggur? Bisa jadi cuan",
    "Jangan lupa, besok ada autodebet Rp10.000",
    "Pemasukanmu minggu ini Rp10.000",
    "Kantong Sepeda kamu sudah Rp10.000",
])
func kabarBukanTransaksi(isi: String) {
    #expect(baca(isi) == nil)
}

@Test(arguments: [
    ("Pembayaran QRIS\nSalon Karangan\nRp10.000", "Salon Karangan"),
    ("+ Rp10.000 · Tono Uji", "Tono Uji"),
    ("Kiriman Rp10.000 dari Tono Uji mendarat", "Tono Uji"),
    ("Transfer dana masuk\nPengirim: TONO UJI\nJumlah: Rp10.000", "Tono Uji"),
    ("Tono Uji sent you Rp10.000", "Tono Uji"),
    ("Tono Uji bayar patungan ke kamu Rp17.500", "Tono Uji"),
])
func namaDiBentukLain(isi: String, nama: String) {
    let terbaca = baca(isi)?.namaTerbaca
    #expect(terbaca == nama, "\(terbaca ?? "nil")")
}

@Test func valasMasukPerluDicekTanpaNominal() {
    let hasil = baca("You paid USD 3.50 at TOKO KARANGAN")
    #expect(hasil != nil && hasil?.nominal == nil && hasil?.jenis == .pengeluaran)
    #expect(baca("Trx Rp40.000 rek 1111 BERHASIL")?.pasti == false)
}

/// Transaksi dengan ekor promo, peringatan, atau ajakan tidak boleh dibuang.
@Test(arguments: [
    ("Transaksi QRIS", "QRIS Rp27.500 di WARUNG KARANGAN 19/12/26 12:30 BERHASIL. Jangan bagikan PIN dan OTP Anda.", 27_500),
    ("Uang masuk", "Budi Karangan transfer Rp20.000 buat patungan makan.", 20_000),
    ("Pembayaran berhasil", "Rp60.000 dibayar ke Toko Karangan. Dapatkan cashback s.d. Rp5.000 di transaksi berikutnya.", 60_000),
    ("", "Transfer Rp10.000 ke Tono Uji berhasil. Ayo ajak teman dan menangkan hadiah!", 10_000),
    ("", "Rp15.000 berhasil dibayar. Pengeluaranmu bulan ini makin rapi.", 15_000),
    ("", "Pembayaran Rp12.000 sukses. Jika gagal tercatat, hubungi kami.", 12_000),
    ("", "Rp9.000 didebet untuk paket data, pesanan diproses.", 9_000),
    ("Kliring", "Dana masuk Rp750.000 dr SITI KARANGAN ket: bayar utang", 750_000),
])
func ekorTidakMembuang(judul: String, isi: String, nominal: Int) {
    let hasil = Pembaca.baca(judul: judul, isi: isi, app: "Uji", diterima: .now)
    #expect(hasil?.nominal == nominal)
}

@Test func valasDanNama() {
    let asing = Pembaca.baca(judul: "Card transaction", isi: "USD 9.99 charged at KARANGAN STORE.", app: "Uji", diterima: .now)
    #expect(asing != nil && asing?.nominal == nil && asing?.masuk == false)
    let kliring = baca("Dana masuk Rp750.000 dr SITI KARANGAN ket: bayar utang")
    #expect(kliring?.masuk == true && kliring?.pasti == true && kliring?.namaTerbaca == "Siti Karangan")
    #expect(baca("Pembayaran Rp75.000 diterima.")?.namaTerbaca == nil)
}

@Test func kodeTransaksiTidakMembuang() {
    #expect(baca("QRIS Rp10.000 di Toko Karangan, kode transaksi 123456")?.nominal == 10_000)
}

@Test(arguments: [
    ("Pembayaran Rp70.000 ke Apotek Karangan berhasil. Jika gagal, dana kembali dalam 1x24 jam.", 70_000, "Apotek Karangan"),
    ("Kamu bayar Rp22.000 di Kedai Karangan. Yuk, isi saldo biar makin lancar!", 22_000, "Kedai Karangan"),
])
func ekorTidakMenentukanIsi(isi: String, nominal: Int, nama: String) {
    let hasil = baca(isi)
    #expect(hasil?.jenis == .pengeluaran && hasil?.pasti == true)
    #expect(hasil?.nominal == nominal && hasil?.namaTerbaca == nama)
}

@Test(arguments: [
    "Pembayaran kartu kredit Rp900.000 dari rekening Anda berhasil.",
    "Pembayaran tagihan GoPay Later Rp120.000 pakai saldo GoPay berhasil.",
    "Bayar SPayLater Rp150.000 berhasil dari saldo ShopeePay.",
])
func bayarTagihanKreditDicatat(isi: String) {
    let hasil = baca(isi)
    #expect(hasil?.jenis == .pengeluaran && hasil?.pasti == true && hasil?.nominal != nil)
}

@Test func kreditDipakaiAtauTidakJelas() {
    #expect(baca("Pembayaran Rp50.000 di Toko Karangan pakai SPayLater berhasil") == nil)
    #expect(baca("Transaksi kartu kredit Rp50.000 di Toko Karangan berhasil") == nil)
    #expect(baca("Tagihan PayLater Rp50.000 jatuh tempo besok") == nil)
    #expect(baca("Kartu kredit Rp50.000 berhasil diproses")?.pasti == false)
}

@Test func jamDiTeksDidahulukan() {
    let tiba = Calendar.renzo.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 10))!
    func waktu(_ isi: String) -> Int {
        let t = Pembaca.baca(judul: "", isi: isi, app: "Uji", diterima: tiba)!.tanggal
        return Calendar.renzo.component(.hour, from: t)
    }
    #expect(waktu("Bayar Rp10.000 di Toko Karangan 23/12/2026 08:15 berhasil") == 8)
    #expect(waktu("Bayar Rp10.000 di Toko Karangan berhasil") == 10)
}

@Test func bayarKreditTanpaSumberRagu() {
    #expect(baca("Pembayaran kartu kredit Rp1.000.000 berhasil.")?.pasti == false)
}
