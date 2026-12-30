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

/// QA No 188: jam buka toko dan baris berlabel lain bukan jam transaksi, dan jamnya tidak pasti.
@Test(arguments: ["Buka 08:00 - 22:00", "Masuk 10:15", "08:00 - 22:00"])
func jamBarisLain(baris: String) throws {
    let teks = "14:06\nBerhasil\n\(baris)\nTanggal\nWaktu\n24 Des 2026\nRp 45.000\n14.05"
    let hasil = try #require(Pembaca.waktu(teks, .renzo))
    #expect(Calendar.renzo.component(.hour, from: hasil.tanggal) == 14)
}

/// Total di ATAS harga: "Total Biaya" adalah biayanya.
@Test(arguments: ["Total", "Total Transaksi", "Total Bayar", "Total Pembayaran", ""], [
    "Nominal", "Harga", "Jumlah Transfer", "Subtotal",
])
func totalDiAtas(atas: String, tengah: String) {
    for (harga, biaya) in [(100_000, 2_500), (10_000, 6_500), (10_000, 10_000)] {
        for terpisah in [false, true] {
            let baris = [(atas, harga + biaya), (tengah, harga), ("Total Biaya", biaya)].flatMap { l, n in
                terpisah && !l.isEmpty ? [l, Rupiah.teks(n)] : ["\(l) \(Rupiah.teks(n))"]
            }
            let h = Pembaca.baca(baris: baris, diterima: .now)
            #expect(h?.nominal == harga && h?.biaya == biaya && h?.pasti == true, "\(baris)")
        }
    }
}

/// Label potongan: yang keluar "Total Biaya". Tidak dikenal di bawah seperempat: angka teratas, belum pasti.
@Test func totalDiAtasLainnya() {
    func baca(_ t: String) -> HasilBaca? { Pembaca.baca(baris: t.components(separatedBy: "\n"), diterima: .now) }
    #expect(baca("Total Rp 100.000\nDeposit Rp 60.000\nTotal Biaya Rp 40.000")?.nominal == 40_000)
    let h = baca("Total Rp 52.500\nEs Teh Rp 50.000\nTotal Biaya Rp 2.500")
    #expect(h?.nominal == 52_500 && h?.biaya == nil && h?.pasti == false)
}

/// Waktu CPU thread ini: waktu menunggu giliran saat Mac sibuk tidak ikut terhitung (No 271).
func waktuCPU(_ kerja: () -> Void) -> Duration {
    func sekarang() -> Duration {
        var t = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t)
        return .seconds(t.tv_sec) + .nanoseconds(t.tv_nsec)
    }
    let awal = sekarang()
    kerja()
    return sekarang() - awal
}

/// Gambar penuh angka mirip jam atau baris "Total Biaya" tetap cepat. Sendirian semuanya di bawah 0,5 detik.
@Test(arguments: [
    ("24 Des 2026", String(repeating: "14:05 ", count: 34)), ("24 Des 2026", String(repeating: "9.05 ", count: 40)),
    ("Total Rp 900.000", "Total Biaya Rp 1.000"), ("Harga Rp 9.000", "Total Biaya Rp 1.000"),
])
func masukanTerburukCepat(atas: String, isi: String) {
    let baris = [atas] + Array(repeating: isi, count: 199)
    let lama = waktuCPU { _ = Pembaca.baca(baris: baris, diterima: .now) }
    print("WAKTU TERBURUK", isi.prefix(14), lama)
    #expect(lama < .seconds(3))
}

/// Potongan bertanda minus dengan label yang tidak dikenal, di baris sendiri: uang keluarnya "Total Biaya".
@Test func potonganBertandaMinusDiBarisSendiri() {
    let baris = ["Berhasil", "Total", "Rp 100.000", "Pengurangan", "-Rp 90.000", "Total Biaya", "Rp 10.000"]
    #expect(Pembaca.baca(baris: baris, diterima: .now)?.nominal == 10_000)
}

/// Biaya di baris terpisah bukan totalnya, jadi "biaya dikurangi diskon" tidak boleh dianggap pasti.
@Test func biayaDikurangiDiskonTidakDianggapPasti() {
    let baris = [
        "Berhasil", "Total", "Rp 52.500", "Biaya Admin", "Rp 3.500", "Diskon", "-Rp 1.000", "Total Biaya", "Rp 2.500",
    ]
    let h = Pembaca.baca(baris: baris, diterima: .now)
    #expect(h?.nominal == 52_500 || h?.pasti == false)
}

/// "Rp16.000" tanpa spasi juga angka di baris sendiri: labelnya di baris atasnya.
@Test func rupiahRapatDiBarisSendiri() {
    let baris = [
        "Berhasil", "Total Transaksi", "Rp515.000", "Biaya Admin", "Rp16.000", "Diskon", "-Rp1.000", "Total Biaya",
        "Rp15.000",
    ]
    let h = Pembaca.baca(baris: baris, diterima: .now)
    #expect(h?.nominal == 515_000 || h?.pasti == false)
}

/// Satu huruf bisa memuat ratusan tanda, jadi baris dipotong per skalar.
@Test func hurufBertumpukCepat() {
    let tumpuk = String(repeating: "a" + String(repeating: "\u{301}", count: 200), count: 200)
    let baris = ["Berhasil", "Total Rp 900.000"] + Array(repeating: tumpuk, count: 198)
    #expect(Pembaca.potong(baris).allSatisfy { $0.unicodeScalars.count <= 200 })
    let lama = waktuCPU { _ = Pembaca.namaDariLayar(baris: baris, nominal: 900_000) }
    #expect(lama < .seconds(3))
}

@Test(arguments: [
    ("Rp50.000 masuk dari Andi Contoh untuk makan minggu lalu", true),
    ("Pembayaran Rp50.000 selesai. Lihat ringkasan transaksi", true),
    ("Transfer Rp50.000 ke Budi Contoh. Biaya Rp0 per transaksi", true),
])
func kejadianSendiriTetapPasti(isi: String, pasti: Bool) {
    let h = Pembaca.baca(judul: "", isi: isi, app: "Livin' by Mandiri", diterima: .now)
    #expect(h?.pasti == pasti && h?.masuk == isi.contains("masuk"))
}

@Test func biayaPengumumanTidakDicatat() {
    let h = Pembaca.baca(
        judul: "", isi: "Transfer Rp50.000 berhasil. Mulai 1 Januari biaya admin menjadi Rp6.500",
        app: "Livin' by Mandiri", diterima: .now)
    #expect(h?.nominal == 50_000 && h?.biaya == nil)
}

/// SE No 40: kartu pada "Transaksi" atau "Belanja" keluar jelas milik pemilik.
@Test(arguments: [
    ("Transaksi Kartu ****1234 Rp20.000 di TOKO UJI berhasil", false),
    ("Belanja dengan kartu debit ****1234 Rp20.000 berhasil", false), ("Pembayaran kartu ****9876 Rp20.000 berhasil", true),
])
func kartuPemilik(isi: String, ragu: Bool) {
    #expect(Pembaca.baca(judul: "", isi: isi, app: "Livin' by Mandiri", diterima: .now)?.pengenalRagu == ragu)
}

/// Sisa QA No 188: masa berlaku dan rencana bukan waktu transaksi.
@Test(arguments: [
    ("Berlaku sampai 25 Des 2026 23:59\n24 Des 2026 14:05", 24), ("24 Des 2026 14:05\nValid until\n25/12/2026 23:59", 24),
    ("Jatuh tempo\n25 Des 2026\n24 Des 2026, 14:05", 24), ("Berlaku sampai 25 Des 2026 23:59", nil),
    ("Estimasi tiba\n25 Des 2026 23:59", nil),
] as [(String, Int?)])
func bukanTanggalTransaksi(teks: String, hari: Int?) {
    let hasil = Pembaca.waktu(teks, .renzo)
    #expect(hasil.map { Calendar.renzo.component(.day, from: $0.tanggal) } == hari)
    #expect(hasil.map { Calendar.renzo.component(.hour, from: $0.tanggal) == 14 && $0.pasti } != false)
}
