import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// QA No 184: "Sama, lewati" tidak menghilangkan biaya admin yang belum tercatat.
@MainActor struct LewatiBiayaTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank: Pocket, gopay: Pocket

    init() throws {
        let context = wadah.mainContext
        try RenzoStore.isiAwal(context)
        bank = try KelolaPocket.buat(
            nama: "Mandiri Uji", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Livin' by Mandiri"], context)
        // Dua bank: asal isi saldo belum diketahui saat tiba, jadi biayanya tetap menempel di kartu bank.
        _ = try KelolaPocket.buat(nama: "BCA Uji", jenis: .bank, saldoAwal: 0, aplikasi: ["BCA mobile"], context)
        gopay = try KelolaPocket.buat(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, aplikasi: ["GoPay"], context)
    }

    private let isiEwallet = "Isi saldo GoPay Rp237.000 berhasil."
    private let isiBank = "Top up e-wallet Rp237.000 berhasil. Biaya admin Rp1.000."

    private func kartu(_ isi: String, _ app: String, menit: Double) throws -> PerluDicek {
        let hasil = try #require(Pembaca.baca(judul: "", isi: isi, app: app, diterima: .now - 600 + menit * 60))
        _ = try Pencatat.catatOtomatis(hasil, judul: "", isi: isi, app: app, context)
        let p = try #require(
            try menunggu().filter { $0.indukBiaya == nil && $0.namaApp == app }.max { $0.dibuat < $1.dibuat })
        return p
    }

    private func menunggu() throws -> [PerluDicek] { try context.fetch(FetchDescriptor<PerluDicek>()) }
    private func induk() throws -> [UUID?] { try menunggu().compactMap(\.indukBiaya) }

    /// Yang lebih dulu menunggu; yang belakangan dilewati.
    private func dua(bankDulu: Bool) throws -> (kembar: PerluDicek, dilewati: PerluDicek) {
        let a = bankDulu ? try kartu(isiBank, "Livin' by Mandiri", menit: 0) : try kartu(isiEwallet, "GoPay", menit: 0)
        let b = bankDulu ? try kartu(isiEwallet, "GoPay", menit: 1) : try kartu(isiBank, "Livin' by Mandiri", menit: 1)
        // Asal dan tujuan dipilih di popup, sesudah keduanya tiba.
        for p in [a, b] { (p.jenis, p.pocket, p.pocketTujuan) = (.transfer, bank, gopay) }
        b.gantikan = nil
        try context.save()
        #expect(try Pencatat.miripMenunggu(b, context) === a)
        return (a, b)
    }

    @Test(arguments: [false, true])
    func biayaTetapDibayarBank(bankDulu: Bool) throws {
        let (kembar, dilewati) = try dua(bankDulu: bankDulu)
        try Pencatat.lewati(dilewati, context)
        #expect(try induk() == [kembar.id])
        try Pencatat.konfirmasi(kembar, context)
        #expect(Hitung.saldo(bank) == 762_000 && Hitung.saldo(gopay) == 237_000)
        #expect(try menunggu().isEmpty)
    }

    @Test func kembarSudahPunyaBiayaTidakDobel() throws {
        let a = try kartu(isiBank, "Livin' by Mandiri", menit: 0)
        let b = try kartu(isiBank, "Livin' by Mandiri", menit: 3)
        for p in [a, b] { (p.jenis, p.pocket, p.pocketTujuan) = (.transfer, bank, gopay) }
        #expect(try induk().count == 2)
        try Pencatat.lewati(b, context)
        #expect(try induk() == [a.id])
    }

    @Test(arguments: [(1_000, 2_000), (2_000, 1_000)])
    func biayaBedaTetapMenunggu(pertama: Int, kedua: Int) throws {
        let isi = { (n: Int) in "Top up e-wallet Rp237.000 berhasil. Biaya admin Rp\(n)." }
        let a = try kartu(isi(pertama), "Livin' by Mandiri", menit: 0)
        let b = try kartu(isi(kedua), "Livin' by Mandiri", menit: 3)
        for p in [a, b] { (p.jenis, p.pocket, p.pocketTujuan) = (.transfer, bank, gopay) }
        try context.save()
        let id = b.id
        try Pencatat.lewati(b, context)
        #expect(try menunggu().count == 3)
        try #require(Urungan.terakhir).kembalikan(context)
        #expect(try menunggu().count == 4)
        try Pencatat.lewati(try #require(try menunggu().first { $0.id == id }), context)
        try Pencatat.konfirmasi(a, context)
        let sisa = try #require(try menunggu().first)
        #expect(sisa.nominal == kedua)
        #expect(try menunggu().count == 1)
        try Pencatat.konfirmasi(sisa, context)
        #expect(Hitung.saldo(bank) == 760_000 && Hitung.saldo(gopay) == 237_000)
        #expect(try menunggu().isEmpty)
    }

    @Test func dihapusBiayanyaIkut() throws {
        let (_, dilewati) = try dua(bankDulu: false)
        try Pencatat.lewati(dilewati, dihapus: true, context)
        #expect(try induk().isEmpty)
    }

    @Test func undoMengembalikanBiaya() throws {
        let (_, dilewati) = try dua(bankDulu: false)
        let id = dilewati.id
        try Pencatat.lewati(dilewati, context)
        try #require(Urungan.terakhir).kembalikan(context)
        #expect(try induk() == [id])
        let kembali = try #require(try menunggu().first { $0.id == id })
        #expect(try Pencatat.biaya(kembali, context)?.jenisDipilih == false)
    }
}
