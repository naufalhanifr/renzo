import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct RefundTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank = Pocket(nama: "Mandiri", jenis: .bank, saldoAwal: 1_000_000)
    let jam = Calendar.renzo.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 12))!
    let belanja: Transaksi
    let refund: Transaksi

    init() throws {
        try RenzoStore.isiAwal(wadah.mainContext)
        wadah.mainContext.insert(bank)
        belanja = Transaksi(jenis: .pengeluaran, nominal: 100_000, judul: "Bayar Uji", tanggal: jam, pocket: bank)
        refund = Transaksi(jenis: .refund, nominal: 30_000, judul: "Refund Uji", tanggal: jam, pocket: bank)
        wadah.mainContext.insert(belanja)
        wadah.mainContext.insert(refund)
        refund.refundDari = belanja
        try wadah.mainContext.save()
    }

    private func pengeluaran() throws -> Int {
        Hitung.total(
            try context.fetch(FetchDescriptor<Transaksi>()), di: Periode(tanggalMulai: 1, memuat: jam)
        ).pengeluaran
    }
    private func kartu(_ jenis: JenisTransaksi, _ nominal: Int) -> PerluDicek {
        let p = PerluDicek(sumber: .notifikasi, nominal: nominal, jenis: jenis, judul: "", tanggal: jam, pocket: bank)
        context.insert(p)
        return p
    }

    @Test func nominalTidakBolehDiBawahRefund() throws {
        #expect(throws: GalatCatat.dibawahRefund(minimal: 30_000)) {
            try Pencatat.periksaUbah(belanja, jenis: .pengeluaran, nominal: 29_999)
        }
        #expect(throws: GalatCatat.dibawahRefund(minimal: 30_000)) {
            try Pencatat.periksaUbah(belanja, jenis: .pemasukan, nominal: 100_000)
        }
        try Pencatat.periksaUbah(belanja, jenis: .pengeluaran, nominal: 30_000)
        try Pencatat.periksaUbah(refund, jenis: .refund, nominal: 1)
        #expect(Hitung.saldo(bank) == 930_000)
        #expect(try pengeluaran() == 70_000)
    }

    @Test func refundMelebihiMembawaSisa() throws {
        let p = kartu(.refund, 80_000)
        p.refundDari = belanja
        #expect(throws: GalatCatat.refundMelebihi(sisa: 70_000)) { try Pencatat.konfirmasi(p, context) }
        #expect(Hitung.saldo(bank) == 930_000)
        #expect(try pengeluaran() == 70_000)
    }

    /// Pengeluaran asal diubah selagi Refund-nya menunggu: cadangan tetap bisa dipulihkan, Refund tidak tercatat.
    @Test(arguments: [true, false])
    func asalRefundMenungguBukanPengeluaranLagi(lewatPeriksa: Bool) throws {
        _ = try Pencatat.hapusTransaksi(refund, context)
        let p = kartu(.refund, 30_000)
        p.refundDari = belanja
        try context.save()
        // `false`: data yang sudah terlanjur begini dari versi terpasang.
        if lewatPeriksa { try Pencatat.periksaUbah(belanja, jenis: .pemasukan, nominal: 100_000) }
        belanja.jenis = .pemasukan
        try context.save()
        #expect(Cadangan.bisaDipulihkan(try Cadangan.ekspor(context)))
        #expect(throws: GalatCatat.pengeluaranAsalKosong) { try Pencatat.konfirmasi(p, context) }
    }

    @Test func eksporYangTidakBisaDipulihkanGagal() throws {
        belanja.judul = String(repeating: "a", count: Cadangan.ukuranMaksimum)
        #expect(throws: GalatCadangan.terlaluBesar) { try Cadangan.ekspor(context) }
        belanja.judul = "Bayar Uji"
        belanja.nominal = -1
        #expect(throws: GalatCadangan.rusak) { try Cadangan.ekspor(context) }
    }

    @Test func hapusPengeluaranIkutMenghapusRefund() throws {
        #expect(Pencatat.totalRefund(belanja) == 30_000)
        let harapan = Set([belanja.id, refund.id])
        #expect(Set(try Pencatat.hapusTransaksi(belanja, context)) == harapan)
        #expect(try context.fetchCount(FetchDescriptor<Transaksi>()) == 0)
        #expect(Hitung.saldo(bank) == 1_000_000)
        #expect(try pengeluaran() == 0)
    }

    @Test func hapusRefundSajaMenyisakanPengeluaran() throws {
        _ = try Pencatat.hapusTransaksi(refund, context)
        #expect(Hitung.saldo(bank) == 900_000)
        #expect(try pengeluaran() == 100_000)
    }

    @Test func gantiJenisLaluKembaliMenjagaKategori() throws {
        let kategori = try context.fetch(FetchDescriptor<Kategori>())
        let ngopi = try #require(kategori.first { $0.nama == "Ngopi" })
        let gaji = try #require(kategori.first { $0.nama == "Gaji" })
        let p = kartu(.pengeluaran, 20_000)
        p.kategori = ngopi
        for jenis in [JenisTransaksi.transfer, .pengeluaran, .refund, .pengeluaran, .pemasukan] {
            try Pencatat.ubahJenis(p, menjadi: jenis, context)
        }
        p.kategori = gaji
        try Pencatat.ubahJenis(p, menjadi: .pengeluaran, context)
        #expect(p.kategori === ngopi)
        try Pencatat.ubahJenis(p, menjadi: .pemasukan, context)
        #expect(p.kategori === gaji)
    }
}
