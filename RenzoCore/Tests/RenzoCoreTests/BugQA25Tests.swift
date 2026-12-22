import Foundation
import Testing

@testable import RenzoCore

struct KasusQA: CustomTestStringConvertible {
    let no: Int, app: String, judul: String, isi: String
    var jenis: JenisTransaksi = .pengeluaran
    var nominal: Int? = nil
    var nama: String? = nil
    var masuk: Bool? = nil
    var testDescription: String { "\(no)" }
}

private let terbaca: [KasusQA] = [
    .init(no: 1, app: "ShopeePay", judul: "Shopee", isi: "Pesanan gagal dikirim, pembayaran Rp99.000 kami kembalikan", jenis: .refund, nominal: 99_000),
    .init(no: 2, app: "OVO", judul: "OVO", isi: "Saldo OVO Cash terisi Rp125.000", jenis: .transfer, nominal: 125_000, masuk: true),
    .init(no: 3, app: "DANA", judul: "DANA", isi: "Kamu dapat Rp90.000 dari Mira Contoh. Jangan pernah kasih kode verifikasi ke orang lain ya.", jenis: .pemasukan, nominal: 90_000, nama: "Mira Contoh"),
    .init(no: 4, app: "Jago", judul: "Kartu Jago", isi: "Kamu bertransaksi SGD 12.00 di KOPI UJI SINGAPURA"),
    .init(no: 5, app: "wondr by BNI", judul: "wondr", isi: "Pembelian JPY 1.500 di TOKO UJI TOKYO berhasil. Jangan bagikan OTP."),
    .init(no: 6, app: "DANA", judul: "Saldo masuk", isi: "Tina Contoh nransfer Rp27.000 ke kamu", jenis: .pemasukan, nominal: 27_000, nama: "Tina Contoh"),
    .init(no: 7, app: "Bank DKI", judul: "Info", isi: "Transaksi Rp85.000 telah diproses", nominal: 85_000),
    .init(no: 8, app: "ShopeePay", judul: "Pesanan", isi: "Yay! Rp130.500 sudah dibayarkan untuk pesananmu.", nominal: 130_500),
    .init(no: 9, app: "LinkAja", judul: "Sukses", isi: "Donasi Rp10.000 kamu sudah kami terima. Terima kasih!", nominal: 10_000),
    .init(no: 10, app: "wondr by BNI", judul: "wondr", isi: "Penarikan Rp500.000 dari ATM berhasil", jenis: .transfer, nominal: 500_000),
    .init(no: 11, app: "Livin' by Mandiri", judul: "Livin'", isi: "Isi GoPay Rp90.000 dari rekening kamu sukses", jenis: .transfer, nominal: 90_000, nama: "GoPay"),
    .init(no: 12, app: "DANA", judul: "Saldo masuk", isi: "Top up DANA Rp200.000 dari BRI sukses", jenis: .transfer, nominal: 200_000, masuk: true),
    .init(no: 13, app: "OVO", judul: "OVO", isi: "Pembayaran Rp52.400 di Minimarket Uji sukses. Menangkan hadiah Rp1.000.000, cek promonya.", nominal: 52_400, nama: "Minimarket Uji"),
    .init(no: 14, app: "BCA mobile", judul: "BCA mobile", isi: "m-Payment BERHASIL: PDAM KARANGAN Rp143.200", nominal: 143_200, nama: "PDAM Karangan"),
    .init(no: 15, app: "OVO", judul: "OVO", isi: "Kamu baru saja transfer Rp35.000 buat Tomi Contoh", nominal: 35_000, nama: "Tomi Contoh"),
    .init(no: 16, app: "DANA", judul: "Bayar sukses", isi: "Toko Sembako Karangan - Rp58.900", nominal: 58_900, nama: "Toko Sembako Karangan"),
    .init(no: 17, app: "OVO", judul: "OVO", isi: "Dana masuk: Rp73.000 (Gani Contoh)", jenis: .pemasukan, nominal: 73_000, nama: "Gani Contoh"),
    .init(no: 18, app: "OCTO", judul: "OCTO", isi: "Pembayaran kartu Rp320.000 pada RESTO UJI disetujui", nominal: 320_000, nama: "Resto Uji"),
]

@Test(arguments: terbaca) func meleset(k: KasusQA) {
    let h = Pembaca.baca(judul: k.judul, isi: k.isi, app: k.app, diterima: .now)
    let ada = "\(h?.jenis.rawValue ?? "DIBUANG") \(h?.nominal.map(String.init) ?? "-") \(h?.namaTerbaca ?? "-") masuk=\(h?.masuk ?? false) pasti=\(h?.pasti ?? false)"
    #expect(h != nil && h?.jenis == k.jenis && h?.nominal == k.nominal, "QA\(k.no) \(ada)")
    if let n = k.nama { #expect(h?.namaTerbaca == n, "QA\(k.no) \(ada)") }
    if let m = k.masuk { #expect(h?.masuk == m, "QA\(k.no) \(ada)") }
}

@Test(arguments: [
    (19, "Kode aktivasi 662201 untuk transaksi Rp1.500.000. RAHASIA."),
    (20, "Ketuk untuk menyetujui pembayaran Rp230.000"),
    (21, "Pinjaman cair s.d. Rp20.000.000, ajukan sekarang"),
    (22, "E-statement November siap. Total dana masuk Rp6.000.000"),
    (23, "Kamu atur batas harian kartu jadi Rp2.000.000"),
    (24, "Cek! Biaya admin bulanan akan naik jadi Rp15.000"),
    (25, "Driver sudah sampai. Siapkan uang tunai Rp21.000"),
])
func diabaikan(no: Int, isi: String) {
    #expect(Pembaca.baca(judul: "Info", isi: isi, app: "Jago", diterima: .now) == nil, "QA\(no)")
}
