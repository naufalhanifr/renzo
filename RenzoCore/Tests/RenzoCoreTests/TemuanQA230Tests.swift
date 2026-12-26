import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// QA No 230: keterangan waktu bukan nama toko.
private func namaNotif(_ isi: String) -> String? {
    Pembaca.baca(judul: "", isi: isi, app: "Livin' by Mandiri", diterima: .now)?.namaTerbaca
}

@Test(arguments: [
    "pada 26 Des 2026", "pada 26 Dec 2026", "pada 26/12/2026", "pada 26 Desember 2026 pukul 14.05", "pada 26Des26 14:05",
    "pada 26 Agt 2026", "pada tanggal 26 Des 2026", "pada Sabtu, 26 Des 2026", "pada hari Sabtu", "pada hari ini",
    "pada 14.05 WIB", "pada pukul 14.05", "pada jam 14:05", "at 14:05", "untuk bulan Desember 2026",
    "untuk periode Des 2026", "untuk Desember 2026", "di CICILAN RUMAH UJI pada 26 Des 2026",
    "di PULSA CONTOH pada 26/12/2026",
])
func keteranganWaktuBukanNama(ekor: String) {
    #expect(namaNotif("Pembayaran Rp250.000 \(ekor) berhasil.") == nil)
    #expect(namaNotif("Transfer Rp250.000 \(ekor) berhasil.") == nil)
}

private let kasusNamaBerwaktu: [(String, String)] = [
    ("di KOPI 26 DESA pada 26 Des 2026", "Kopi 26 Desa"), ("di 7-Eleven Contoh pada 26 Des 2026", "7-Eleven Contoh"),
    ("di 5 Januari Cafe pada 26 Des 2026", "5 Januari Cafe"), ("di Sabtu Minggu Cafe pada 26 Des 2026", "Sabtu Minggu Cafe"),
    ("pada Minimarket Harapan pada 26 Des 2026", "Minimarket Harapan"), ("ke Andi Contoh pada 26 Des 2026", "Andi Contoh"),
    ("di GoPay pada 26 Des 2026", "GoPay"), ("pada merchant Kopi Contoh", "Kopi Contoh"),
    ("pada 26 Des 2026 di Toko Contoh", "Toko Contoh"),
]

@Test(arguments: kasusNamaBerwaktu)
func namaBerwaktuTetapTerbaca(ekor: String, nama: String) {
    #expect(namaNotif("Pembayaran Rp250.000 \(ekor) berhasil.") == nama)
}

@Test(arguments: ["26 Des 2026", "Desember 2026", "Sabtu, 26 Des 2026"])
func nilaiBerlabelBerupaWaktuBukanNama(waktu: String) {
    let gambar = ["Pembayaran Berhasil", "Ke", waktu, "Total", "Rp 250.000"]
    #expect(Pembaca.baca(baris: gambar, diterima: .now)?.namaTerbaca == nil)
    let layar = ["Pembayaran Berhasil", "Rp 250.000", "Penerima", waktu]
    #expect(Pembaca.namaDariLayar(baris: layar, nominal: 250_000) == nil)
}

/// Sesudah kata penunjuk orang, satu nama bulan tanpa angka adalah nama orang.
@Test(arguments: [
    ("Transfer Rp50.000 ke Mei berhasil.", "Mei"), ("Transfer Rp50.000 kepada APRIL berhasil.", "April"),
    ("Kamu menerima Rp50.000 dari Mei.", "Mei"), ("Kamu menerima Rp50.000 dari JUNI pada 26 Des 2026.", "Juni"),
])
func namaBulanSesudahPenunjukOrang(isi: String, nama: String) {
    #expect(namaNotif(isi) == nama)
}

@Test(arguments: [
    "Transfer Rp50.000 ke 26 Mei berhasil.", "Kamu menerima Rp50.000 dari Sabtu.",
    "Pembayaran Rp50.000 untuk Mei 2027 berhasil.", "Pembayaran Rp50.000 untuk Mei berhasil.",
    "Pembayaran Rp50.000 pada April berhasil.",
])
func selainItuTetapKeteranganWaktu(isi: String) {
    #expect(namaNotif(isi) == nil)
}

/// Pelaku kalimat ("… udah kirim") juga orang.
@Test(arguments: [
    ("Mei udah kirim", "Mei"), ("Mei sudah kirim", "Mei"), ("Mei mengirim", "Mei"), ("Andi udah kirim", "Andi"),
    ("Sabtu udah kirim", nil), ("26 Mei udah kirim", nil),
] as [(String, String?)])
func namaBulanSebagaiPelaku(awal: String, nama: String?) {
    #expect(namaNotif("\(awal) Rp50.000 ke kamu.") == nama)
}

@Test func nilaiBerlabelBerupaNamaBulanTerbaca() {
    let gambar = ["Pembayaran Berhasil", "Penerima", "Mei", "Total", "Rp 250.000"]
    #expect(Pembaca.baca(baris: gambar, diterima: .now)?.namaTerbaca == "Mei")
    let layar = ["Pembayaran Berhasil", "Rp 250.000", "Penerima", "Mei"]
    #expect(Pembaca.namaDariLayar(baris: layar, nominal: 250_000) == "Mei")
}

@MainActor @Test func tanpaNamaMakaLayarDiminta() throws {
    let wadah = try wadahUji()
    let context = wadah.mainContext
    try RenzoStore.isiAwal(context)
    _ = try KelolaPocket.buat(
        nama: "Mandiri Uji", jenis: .bank, saldoAwal: 0, aplikasi: ["Livin' by Mandiri"], context)
    let isi = "Pembayaran Rp250.000 pada 26 Des 2026 berhasil."
    let hasil = try #require(Pembaca.baca(judul: "", isi: isi, app: "Livin' by Mandiri", diterima: .now))
    let catatan = try Pencatat.catatOtomatis(hasil, judul: "", isi: isi, app: "Livin' by Mandiri", context)
    #expect(try Pencatat.perluLayar(catatan, context) != nil)
}
