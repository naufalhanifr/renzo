import Foundation
import Testing

@testable import RenzoCore

// Semua kalimat di berkas ini karangan. Hanya bentuk "Rp… udah dikirim ke [BANK] [NAMA]" yang pernah terbukti
// di GoPay; kalimat untuk app lain adalah dugaan dan harus dicocokkan lagi dengan notifikasi sungguhan.

struct Kasus: Sendable, CustomTestStringConvertible {
    var app = "GoPay"
    var judul = ""
    var isi: String
    var nominal: Int?
    var jenis = JenisTransaksi.pengeluaran
    var masuk = false
    var nama: String?
    var hasilJudul: String?
    var testDescription: String { judul + " | " + isi }
}

private func baca(_ k: Kasus) -> HasilBaca? {
    Pembaca.baca(judul: k.judul, isi: k.isi, app: k.app, diterima: tgl(2026, 12, 19, 12, 30))
}

@Test(arguments: [
    ("Rp1.000", 1_000), ("Rp 45.000", 45_000), ("Rp1.250.000,00", 1_250_000), ("IDR 45.000", 45_000),
    ("IDR 1,250,000.00", 1_250_000), ("IDR45000", 45_000), ("Rp. 75.500", 75_500), ("rp45.000.", 45_000),
    ("Rp\u{00A0}45.000", 45_000), ("Rp12500", 12_500), ("Rp50rb", 50_000), ("Rp1,5jt", 1_500_000),
    ("Rp 2 juta", 2_000_000), ("Saldo Rp900.000. Bayar Rp45.000", 45_000),
    ("Bayar Rp45.000, sisa saldo Rp900.000", 45_000), ("Biaya admin Rp2.500, transfer Rp100.000", 100_000),
])
func nominalTerbaca(teks: String, nominal: Int) {
    let bersih = teks.replacingOccurrences(of: "\u{00A0}", with: " ")
    #expect(Pembaca.nominal(bersih) == nominal)
}

@Test(arguments: ["Rp", "Rp0", "Saldo kamu Rp50.000", "45.000", "Rp99999999999999999999", "KRp5"])
func nominalTidakTerbaca(teks: String) { #expect(Pembaca.nominal(teks) == nil) }

@Test(arguments: [
    // Bentuk yang terbukti di GoPay, isinya karangan.
    Kasus(
        judul: "Transfer berhasil", isi: "Rp1.000 udah dikirim ke BNI RATNA KARANGAN.", nominal: 1_000,
        nama: "Ratna Karangan", hasilJudul: "Transfer ke Ratna Karangan"),
    // Dugaan.
    Kasus(
        judul: "Pembayaran berhasil", isi: "Kamu bayar Rp45.000 ke Warung Sederhana.", nominal: 45_000,
        nama: "Warung Sederhana", hasilJudul: "Bayar Warung Sederhana"),
    Kasus(
        app: "Livin' by Mandiri", judul: "Transaksi Berhasil",
        isi: "Pembayaran QRIS Rp 127.000,00 di MINIMARKET HARAPAN pada 19 Des 2026 berhasil.", nominal: 127_000,
        nama: "Minimarket Harapan", hasilJudul: "Bayar Minimarket Harapan"),
    Kasus(
        app: "Livin' by Mandiri", judul: "Transfer Berhasil",
        isi: "Transfer Rp 250.000 dari rekening ****1234 ke BCA 0000123456 a.n. DODI KARANGAN telah berhasil.",
        nominal: 250_000, nama: "Dodi Karangan", hasilJudul: "Transfer ke Dodi Karangan"),
    Kasus(
        app: "BCA mobile", judul: "Dana Masuk", isi: "Kamu menerima transfer Rp250.000 dari ANDI KARANGAN.",
        nominal: 250_000, jenis: .pemasukan, masuk: true, nama: "Andi Karangan",
        hasilJudul: "Transfer dari Andi Karangan"),
    Kasus(
        app: "Jago", judul: "Uang masuk", isi: "Rp1.200.000 diterima dari Proyek Karangan. Saldo kamu Rp9.420.000.",
        nominal: 1_200_000, jenis: .pemasukan, masuk: true, nama: "Proyek Karangan",
        hasilJudul: "Transfer dari Proyek Karangan"),
    Kasus(
        app: "Jago", isi: "Transfer Rp75.000 dari SeaBank SITI KARANGAN telah diterima", nominal: 75_000,
        jenis: .pemasukan, masuk: true, nama: "Siti Karangan", hasilJudul: "Transfer dari Siti Karangan"),
    Kasus(
        app: "SeaBank", judul: "Pembayaran diterima",
        isi: "Pembayaran Rp88.000 ke Kedai Teduh sudah diterima merchant.", nominal: 88_000, nama: "Kedai Teduh",
        hasilJudul: "Bayar Kedai Teduh"),
    Kasus(
        judul: "Top up berhasil", isi: "Saldo GoPay kamu bertambah Rp100.000 dari Mandiri.", nominal: 100_000,
        jenis: .transfer, masuk: true, nama: "Mandiri", hasilJudul: "Top up Mandiri"),
    Kasus(
        judul: "Top up berhasil", isi: "Top up Rp100.000 dari Mandiri udah masuk.", nominal: 100_000,
        jenis: .transfer, masuk: true, nama: "Mandiri", hasilJudul: "Top up Mandiri"),
    Kasus(
        app: "Livin' by Mandiri", judul: "Transaksi berhasil", isi: "Top up GoPay sebesar Rp100.000 berhasil.",
        nominal: 100_000, jenis: .transfer, nama: "GoPay", hasilJudul: "Top up GoPay"),
    Kasus(
        app: "Livin' by Mandiri", judul: "Transaksi berhasil", isi: "Tarik tunai Rp500.000 di ATM PASAR KARANGAN berhasil.",
        nominal: 500_000, jenis: .transfer, nama: "Tunai", hasilJudul: "Tarik tunai"),
    Kasus(
        judul: "Refund berhasil", isi: "Refund Rp127.000 dari Minimarket Harapan udah masuk ke saldo kamu.",
        nominal: 127_000, jenis: .refund, masuk: true, nama: "Minimarket Harapan",
        hasilJudul: "Refund Minimarket Harapan"),
    Kasus(
        judul: "Pembayaran berhasil", isi: "Rp45.000 ke Warung Sederhana. Kamu dapat cashback Rp500!", nominal: 45_000,
        nama: "Warung Sederhana", hasilJudul: "Bayar Warung Sederhana"),
    // Nama atau nominal tidak terbaca.
    Kasus(judul: "Pembayaran berhasil", isi: "Pembayaran Rp45.000 berhasil.", nominal: 45_000),
    Kasus(judul: "Pembayaran berhasil", isi: "Pembayaran ke Warung Sederhana berhasil.", nominal: nil,
        nama: "Warung Sederhana", hasilJudul: "Bayar Warung Sederhana"),
])
func transaksiTerbaca(k: Kasus) throws {
    let hasil = try #require(baca(k))
    #expect(hasil.nominal == k.nominal)
    #expect(hasil.jenis == k.jenis)
    #expect(hasil.masuk == k.masuk)
    #expect(hasil.namaTerbaca == k.nama)
    #expect(hasil.judul == k.hasilJudul)
}

@Test(arguments: [
    // Promo
    Kasus(judul: "Promo Desember", isi: "Diskon sampai Rp50.000 buat belanja di Toko Karangan!"),
    Kasus(judul: "Cashback menantimu", isi: "Transfer sekarang, cashback Rp10.000 udah siap buat kamu."),
    Kasus(judul: "Gratis ongkir", isi: "Bayar pakai GoPay min. Rp20.000, dapatkan voucher Rp5.000."),
    Kasus(judul: "Yuk top up", isi: "Top up Rp100.000 dan menangkan hadiah."),
    // OTP
    Kasus(app: "BCA mobile", judul: "Kode OTP", isi: "Kode OTP kamu 482913. Jangan berikan ke siapa pun."),
    Kasus(app: "Jago", isi: "Kode OTP 482913 untuk pembayaran Rp500.000 ke Toko Karangan. Berhasil dikirim."),
    Kasus(app: "Jago", isi: "Kode verifikasi 4821 untuk transaksi Rp500.000."),
    // Belum atau tidak jadi
    Kasus(judul: "Pembayaran gagal", isi: "Pembayaran Rp45.000 ke Warung Sederhana gagal."),
    Kasus(judul: "Menunggu pembayaran", isi: "Bayar Rp45.000 ke Warung Sederhana sebelum jam 12.00."),
    Kasus(judul: "Tagihan listrik", isi: "Tagihan Rp350.000 jatuh tempo besok."),
    Kasus(judul: "Refund diproses", isi: "Refund Rp127.000 dari Minimarket Harapan sedang diproses."),
    // Di luar cakupan
    Kasus(judul: "Pembayaran berhasil", isi: "Pembayaran GoPay Later Rp45.000 di Toko Karangan berhasil."),
    Kasus(app: "BCA mobile", isi: "Pembayaran kartu kredit Rp1.000.000 berhasil."),
    // Bukan transaksi
    Kasus(judul: "Login baru", isi: "Akun kamu berhasil masuk di perangkat baru."),
    Kasus(app: "Shopee", judul: "Paket dikirim", isi: "Paket kamu sudah dikirim ke alamat tujuan."),
    Kasus(app: "Shopee", isi: "Pesanan Rp45.000 dari Toko Karangan telah diterima kurir."),
    Kasus(judul: "Info saldo", isi: "Saldo kamu Rp900.000."),
    Kasus(judul: "", isi: ""),
])
func bukanTransaksi(k: Kasus) { #expect(baca(k) == nil) }

@Test(arguments: [
    ("Kedai Teduh", "Ngopi"), ("Warung Kopi Sudut", "Ngopi"), ("Warung Sederhana", "Makan"),
    ("Toko Karangan", "Belanja"), ("Ojek Pangkalan", "Transport"), ("Ratna Karangan", nil),
])
func kategoriDitebak(nama: String, kategori: String?) {
    #expect(baca(Kasus(judul: "Pembayaran berhasil", isi: "Rp45.000 ke \(nama).", nominal: 0))?.tebakanKategori == kategori)
}

@Test func nomorRekeningTidakIkutTerbaca() throws {
    let hasil = try #require(
        baca(Kasus(judul: "Transfer berhasil", isi: "Rp50.000 udah dikirim ke BCA 0000123456 RATNA KARANGAN.")))
    #expect(!"\(hasil)".contains("0000123456"))
}

@Test func teksPanjangTidakMembuatMacet() {
    let panjang = String(repeating: "1", count: 100_000) + String(repeating: " ke a", count: 20_000)
    let mulai = ContinuousClock.now
    _ = baca(Kasus(judul: "Transfer berhasil", isi: "Rp" + panjang))
    #expect(ContinuousClock.now - mulai < .seconds(1))
}

/// Bug 1–11: (kalimat, nominal, jenis, uang masuk, nama).
@Test(arguments: [
    ("Pembelian paket data Rp50.000 berhasil.", 50_000, JenisTransaksi.pengeluaran, false, String?.none),
    ("Paket internet Rp75.000 berhasil dibeli.", 75_000, .pengeluaran, false, nil),
    ("Pulsa Rp25.000 untuk 0800000000 berhasil dibeli.", 25_000, .pengeluaran, false, nil),
    ("Pembayaran pesanan Rp88.000 ke Toko Karangan berhasil. Pesanan sedang diproses.", 88_000, .pengeluaran, false, "Toko Karangan"),
    ("Pembayaran tagihan internet Rp385.000 jatuh tempo 28 Des berhasil.", 385_000, .pengeluaran, false, nil),
    ("Autodebet cicilan Rp500.000 berhasil dilakukan.", 500_000, .pengeluaran, false, nil),
    ("Saldo kamu berkurang Rp45.000 untuk pembayaran ke Warung Karangan.", 45_000, .pengeluaran, false, "Warung Karangan"),
    ("Saldo kamu terpotong Rp12.000.", 12_000, .pengeluaran, false, nil),
    ("Andi Karangan mengirim Rp75.000 ke kamu.", 75_000, .pemasukan, true, "Andi Karangan"),
    ("Setor tunai Rp1.000.000 berhasil.", 1_000_000, .transfer, true, "Tunai"),
    ("You paid Rp45.000 to Warung Karangan.", 45_000, .pengeluaran, false, "Warung Karangan"),
    ("You received Rp250.000 from Andi Karangan.", 250_000, .pemasukan, true, "Andi Karangan"),
    ("Transfer of Rp100.000 to Ratna Karangan successful.", 100_000, .pengeluaran, false, "Ratna Karangan"),
    ("m-Transfer: BERHASIL 19/12 12:30:00 Ke 0000123456 DODI KARANGAN Rp 50,000.00", 50_000, .pengeluaran, false, "Dodi Karangan"),
    ("Order Rp30.000 berhasil.", 30_000, .pengeluaran, false, nil),
])
func transaksiSelesaiTidakHilang(isi: String, nominal: Int, jenis: JenisTransaksi, masuk: Bool, nama: String?) throws {
    let hasil = try #require(baca(Kasus(isi: isi, nominal: 0)))
    #expect(hasil.nominal == nominal)
    #expect(hasil.jenis == jenis)
    #expect(hasil.masuk == masuk)
    #expect(hasil.namaTerbaca == nama)
}

@Test(arguments: [
    "Kamu menerima tagihan Rp75.000 dari Andi Karangan.",
    "Andi Karangan meminta Rp50.000 dari kamu.",
    "Permintaan uang Rp20.000 dari Andi Karangan sudah masuk.",
    "Andi Karangan ngajak patungan Rp20.000, sudah dibuat.",
    "Andi Karangan requested Rp50.000 from you.",
    "Payment of Rp45.000 to Warung Karangan failed.",
    "Your payment of Rp45.000 is pending.",
    "Get 50% off, pay with transfer and win Rp10.000 reward!",
    "Tagihan internet Rp385.000 jatuh tempo besok, sudah bisa dibayar.",
    "Your OTP is 482913 for payment Rp500.000.",
])
func belumAtauBukanTransaksi(isi: String) { #expect(baca(Kasus(isi: isi, nominal: 0)) == nil) }

@Test func nominalDiAtasBatasDikosongkan() {
    for isi in [
        "Rp9223372036854,99jt udah dikirim ke BANK UJI.",
        "Transfer Rp9223372036854775807 berhasil dikirim ke Toko Uji.",
        "Transfer Rp1.000.000.000.001 berhasil dikirim ke Toko Uji.",
    ] {
        let hasil = Pembaca.baca(judul: "Transfer berhasil", isi: isi, app: "GoPay", diterima: .now)
        #expect(hasil != nil && hasil?.nominal == nil, "\(isi)")
    }
    #expect(Pembaca.nominal("Rp1.000.000.000.000") == Rupiah.maksimum)
}

@Test func karakterTakTerlihatDibuang() {
    let hasil = Pembaca.baca(
        judul: "Pembayaran berhasil", isi: "Kamu membayar Rp5.000 ke Toko\u{202E} Uji\u{200B}", app: "GoPay",
        diterima: .now)
    #expect(hasil?.namaTerbaca == "Toko Uji")
}
