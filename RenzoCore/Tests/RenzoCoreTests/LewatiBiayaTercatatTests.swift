import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// "Sama, lewati" atas catatan yang sudah tercatat: biaya yang sama tidak boleh tercatat dua kali.
@MainActor struct LewatiBiayaTercatatTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank: Pocket, gopay: Pocket

    init() throws {
        let context = wadah.mainContext
        try RenzoStore.isiAwal(context)
        bank = try KelolaPocket.buat(
            nama: "Mandiri Uji", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Livin' by Mandiri"], context)
        gopay = try KelolaPocket.buat(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, aplikasi: ["GoPay"], context)
    }

    private func menunggu() throws -> [PerluDicek] { try context.fetch(FetchDescriptor<PerluDicek>()) }

    /// Notifikasinya dikonfirmasi, lalu gambar yang sama dibaca dan Pocket-nya dipilih di popup.
    private func gambarSesudahTercatat(_ isi: String, _ baris: [String], transfer: Bool) throws -> PerluDicek {
        let notif = try #require(Pembaca.baca(judul: "", isi: isi, app: "Livin' by Mandiri", diterima: .now))
        _ = try Pencatat.catatOtomatis(notif, judul: "", isi: isi, app: "Livin' by Mandiri", context)
        if let p = try menunggu().first(where: { $0.indukBiaya == nil }) {
            if transfer { (p.jenis, p.pocket, p.pocketTujuan) = (.transfer, bank, gopay) }
            if !transfer { p.kategori = try KelolaKategori.penampung(.pengeluaran, context) }
            try Pencatat.konfirmasi(p, context)
        }
        #expect(try menunggu().isEmpty)
        let hasil = try #require(Pembaca.baca(baris: baris, diterima: .now))
        let gambar = try #require(try Pencatat.simpanDariGambar(hasil, baris: baris, sumber: .screenshot, context))
        gambar.pocket = bank
        if transfer { (gambar.jenis, gambar.pocketTujuan) = (.transfer, gopay) }
        try context.save()
        #expect(try Pencatat.mirip(gambar, context) != nil)
        return gambar
    }

    private let topUp = [
        "Top Up Berhasil", "Livin' by Mandiri", "GoPay", "Nominal Top Up Rp 100.000", "Biaya Admin Rp 1.000", "Total Rp 101.000",
    ]
    private let bayar = [
        "Pembayaran Berhasil", "Toko Uji", "Nominal Rp 50.000", "Biaya Admin Rp 2.500", "Total Rp 52.500",
    ]

    @Test(arguments: [(" Biaya admin Rp1.000.", 0), ("", 1), (" Biaya admin Rp2.000.", 1)])
    func topUp(biayaNotif: String, sisa: Int) throws {
        let gambar = try gambarSesudahTercatat("Top up GoPay Rp100.000 berhasil." + biayaNotif, topUp, transfer: true)
        let saldo = Hitung.saldo(bank)
        try Pencatat.lewati(gambar, context)
        #expect(try menunggu().count == sisa)
        #expect(Hitung.saldo(bank) == saldo)
        try #require(Urungan.terakhir).kembalikan(context)
        #expect(try menunggu().count == 2)
    }

    /// Dihapus pemilik: biayanya selalu ikut, apa pun isi catatan kembarannya.
    @Test func dihapusBiayanyaIkut() throws {
        let gambar = try gambarSesudahTercatat("Top up GoPay Rp100.000 berhasil.", topUp, transfer: true)
        try Pencatat.lewati(gambar, dihapus: true, context)
        #expect(try menunggu().isEmpty)
        try #require(Urungan.terakhir).kembalikan(context)
        #expect(try menunggu().count == 2)
    }

    @Test(arguments: [(" Biaya admin Rp2.500.", 0), ("", 1)])
    func pembayaran(biayaNotif: String, sisa: Int) throws {
        let gambar = try gambarSesudahTercatat(
            "Pembayaran Rp50.000 ke Toko Uji berhasil." + biayaNotif, bayar, transfer: false)
        try Pencatat.lewati(gambar, context)
        #expect(try menunggu().count == sisa)
        try #require(Urungan.terakhir).kembalikan(context)
        #expect(try menunggu().count == 2)
    }
}
