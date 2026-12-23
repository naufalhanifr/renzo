import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct GabungSepihakTests {
    let wadah = try! RenzoStore.container(inMemory: true)
    var context: ModelContext { wadah.mainContext }
    let bank = Pocket(nama: "Mandiri Harian", jenis: .bank, saldoAwal: 1_000_000)
    let tabungan = Pocket(nama: "Mandiri Tabungan", jenis: .bank, saldoAwal: 1_000_000, urutan: 1)
    let ojek = Pocket(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, urutan: 2)
    let jam = Calendar.renzo.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 12))!
    let debit = "Rekening kamu telah didebet Rp150.000."
    let isiSaldo = "Isi saldo GoPay Rp150.000 berhasil."

    init() throws {
        try RenzoStore.isiAwal(context)
        for p in [bank, tabungan, ojek] { context.insert(p) }
        for (app, p) in [("Livin' by Mandiri", bank), ("GoPay", ojek)] {
            context.insert(AplikasiNotifikasi(namaApp: app, pocket: p))
        }
        try context.save()
    }

    @discardableResult private func kirim(_ isi: String, app: String = "Livin' by Mandiri", menit: Double = 0) throws
        -> [Pencatat.HasilCatat]
    {
        let hasil = try #require(Pembaca.baca(judul: "Info", isi: isi, app: app, diterima: jam + menit * 60))
        return try Pencatat.catatOtomatis(hasil, judul: "Info", isi: isi, app: app, context)
    }
    private func transaksi() throws -> [Transaksi] {
        try context.fetch(FetchDescriptor<Transaksi>(sortBy: [SortDescriptor(\.tanggal)]))
    }
    private func kartu() throws -> PerluDicek {
        try #require(try context.fetch(FetchDescriptor<PerluDicek>()).first { $0.jenis == .transfer })
    }
    private func konfirmasiDariBank() throws -> UUID? {
        let p = try kartu()
        p.pocket = bank
        #expect(try Pencatat.mirip(p, context) == nil)
        return try Pencatat.konfirmasiGabung(p, context).menggantikan
    }
    private func satuTransfer() throws {
        #expect(try transaksi().map(\.jenis) == [.transfer])
        #expect(Hitung.saldo(bank) == 850_000 && Hitung.saldo(ojek) == 150_000 && Hitung.saldo(tabungan) == 1_000_000)
    }

    @Test(arguments: [true, false])
    func debitTanpaNamaDigabungSaatTransferDikonfirmasi(debitDulu: Bool) throws {
        if debitDulu { try kirim(debit) }
        try kirim(isiSaldo, app: "GoPay", menit: 1)
        if !debitDulu { try kirim(debit, menit: 2) }
        let lama = try #require(try transaksi().first).id
        #expect(try konfirmasiDariBank() == lama)
        try satuTransfer()
    }

    @Test(arguments: [true, false])
    func topUpDariMandiriDuaPocket(debitDulu: Bool) throws {
        let topUp = "Top up Rp150.000 dari Mandiri berhasil masuk ke GoPay kamu."
        if debitDulu { try kirim(debit) }
        try kirim(topUp, app: "GoPay", menit: 1)
        if !debitDulu { try kirim(debit, menit: 2) }
        // Dua Pocket berawalan "Mandiri": pemilik yang memilih asalnya.
        #expect(try kartu().pocket == nil)
        _ = try konfirmasiDariBank()
        try satuTransfer()
    }

    @Test func yangBernamaTidakHilang() throws {
        try kirim("Pembayaran Rp150.000 ke Toko Uji berhasil.")
        try kirim(isiSaldo, app: "GoPay", menit: 1)
        let p = try kartu()
        p.pocket = bank
        #expect(try Pencatat.mirip(p, context) != nil)
        try Pencatat.konfirmasi(p, context)
        #expect(try transaksi().count == 2)
    }

    @Test func yangSudahDieditTidakDigabung() throws {
        try kirim(debit)
        try #require(try transaksi().first).judul = "Sewa Uji"
        try kirim(isiSaldo, app: "GoPay", menit: 1)
        let p = try kartu()
        p.pocket = bank
        try Pencatat.konfirmasi(p, context)
        #expect(try transaksi().count == 2)
    }

    @Test func duaCalonTidakDigabung() throws {
        try kirim(debit)
        let p = try #require(try context.fetch(FetchDescriptor<Transaksi>()).first)
        let kedua = Transaksi(
            jenis: .pengeluaran, nominal: p.nominal, judul: p.judul, tanggal: p.tanggal, pocket: bank,
            kategori: p.kategori, sumber: .notifikasi)
        context.insert(kedua)
        kedua.jejakOtomatis = p.jejakOtomatis
        try kirim(isiSaldo, app: "GoPay", menit: 1)
        let k = try kartu()
        k.pocket = bank
        try Pencatat.konfirmasi(k, context)
        #expect(try transaksi().count == 3)
    }

    @Test func biayaAdminTetapAda() throws {
        try kirim("Rekening kamu telah didebet Rp150.000. Biaya admin Rp1.000")
        try kirim(isiSaldo, app: "GoPay", menit: 1)
        _ = try konfirmasiDariBank()
        #expect(try transaksi().map(\.jenis).filter { $0 == .pengeluaran }.count == 1)
        #expect(Hitung.saldo(bank) == 849_000)
    }

    @Test func merekHanyaCocokKePocketYangTersambung() throws {
        context.insert(Pocket(nama: "Dana Darurat", jenis: .bank, urutan: 3))
        let hasil = try kirim("Top up DANA Rp90.000 berhasil.")
        guard case .butuhKartu(let p) = hasil.first else { return #expect(Bool(false)) }
        #expect(p.jenis == .transfer && p.pocket === bank && p.pocketTujuan == nil)
        #expect(try transaksi().isEmpty)
    }
}
