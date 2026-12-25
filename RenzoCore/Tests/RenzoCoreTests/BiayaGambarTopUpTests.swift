import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Gambar top up dan tarik tunai: biaya adminnya ikut dicatat, sama seperti dari notifikasi.
private let gambarBerbiaya: [([String], Int, Int)] = [
    (["Top Up Berhasil", "Nominal Top Up Rp 100.000", "Biaya Admin Rp 1.000", "Total Rp 101.000"], 100_000, 1_000),
    (["Tarik Tunai Berhasil", "Nominal Rp 100.000", "Biaya Admin Rp 6.500", "Total Rp 106.500"], 100_000, 6_500),
]

@Test(arguments: gambarBerbiaya)
func biayaTransferDiGambar(baris: [String], nominal: Int, biaya: Int) {
    let h = Pembaca.baca(baris: baris, diterima: .now)
    #expect(h?.jenis == .transfer && h?.nominal == nominal && h?.biaya == biaya && h?.pasti == true)
}

@MainActor @Test func gambarSesudahNotifikasiTidakMembuatBiayaDobel() throws {
    let wadah = try wadahUji()
    let context = wadah.mainContext
    try RenzoStore.isiAwal(context)
    let bank = try KelolaPocket.buat(
        nama: "Mandiri Uji", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Livin' by Mandiri"], context)
    let gopay = try KelolaPocket.buat(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, aplikasi: ["GoPay"], context)
    let isi = "Top up GoPay Rp100.000 berhasil. Biaya admin Rp1.000."
    let notif = try #require(Pembaca.baca(judul: "", isi: isi, app: "Livin' by Mandiri", diterima: .now))
    _ = try Pencatat.catatOtomatis(notif, judul: "", isi: isi, app: "Livin' by Mandiri", context)
    let baris = ["Top Up Berhasil", "Livin' by Mandiri", "GoPay", "Nominal Top Up Rp 100.000", "Biaya Admin Rp 1.000", "Total Rp 101.000"]
    let hasil = try #require(Pembaca.baca(baris: baris, diterima: .now))
    let gambar = try #require(try Pencatat.simpanDariGambar(hasil, baris: baris, sumber: .screenshot, context))
    // Asal dan tujuan dipilih di popup: baru di situ gambarnya dikenali Mirip.
    (gambar.pocket, gambar.pocketTujuan) = (bank, gopay)
    try context.save()
    let kembar = try #require(try Pencatat.miripMenunggu(gambar, context))
    try Pencatat.lewati(gambar, context)
    try Pencatat.konfirmasi(kembar, context)
    #expect(Hitung.saldo(bank) == 899_000 && Hitung.saldo(gopay) == 100_000)
    #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 0)
}
