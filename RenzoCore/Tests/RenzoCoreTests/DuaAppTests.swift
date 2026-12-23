import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct DuaAppTests {
    let wadah = try! RenzoStore.container(inMemory: true)
    var context: ModelContext { wadah.mainContext }
    let bank = Pocket(nama: "Mandiri Harian", jenis: .bank, saldoAwal: 1_000_000)
    let ojek = Pocket(nama: "Dompet Ojek", jenis: .ewallet, saldoAwal: 0, urutan: 1)
    let jam = Calendar.renzo.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 12))!

    init() throws {
        try RenzoStore.isiAwal(context)
        for p in [bank, ojek] { context.insert(p) }
        for (app, p) in [("Livin' by Mandiri", bank), ("Gojek", ojek), ("GoPay", ojek)] {
            context.insert(AplikasiNotifikasi(namaApp: app, pocket: p))
        }
        try context.save()
    }

    private func terima(
        _ jenis: JenisTransaksi, masuk: Bool, nama: String?, app: String, menit: Double = 0
    ) throws -> PerluDicek? {
        try Pencatat.simpanKePerluDicek(
            HasilBaca(
                nominal: 20_000, jenis: jenis, masuk: masuk, namaTerbaca: nama, judul: nil,
                tanggal: jam + menit * 60, tebakanKategori: nil), app: app, context)
    }
    /// Kabar e-wallet: "Top up Mandiri".
    @discardableResult private func dompet(_ menit: Double = 0, nama: String = "Mandiri") throws -> PerluDicek? {
        try terima(.transfer, masuk: true, nama: nama, app: "Gojek", menit: menit)
    }
    /// Kabar bank: uang keluar tanpa nama.
    @discardableResult private func keluar(_ menit: Double = 0, nama: String? = nil) throws -> PerluDicek? {
        try terima(.pengeluaran, masuk: false, nama: nama, app: "Livin' by Mandiri", menit: menit)
    }

    private func menunggu() throws -> [PerluDicek] {
        try context.fetch(FetchDescriptor<PerluDicek>(sortBy: [SortDescriptor(\.tanggal)]))
    }
    private func konfirmasiTransfer() throws {
        for p in try menunggu().filter({ $0.jenis == .transfer }) { try Pencatat.konfirmasi(p, context) }
    }
    private func jenisTercatat() throws -> [JenisTransaksi] {
        try context.fetch(FetchDescriptor<Transaksi>()).map(\.jenis)
    }
    private func hanyaTransfer(_ jumlah: Int) throws {
        #expect(try jenisTercatat() == Array(repeating: .transfer, count: jumlah))
        #expect(try menunggu().isEmpty)
        #expect(Hitung.saldo(bank) == 1_000_000 - jumlah * 20_000)
        #expect(Hitung.saldo(ojek) == jumlah * 20_000)
    }

    @Test func dompetMenyebutBankJadiTransfer() throws {
        let p = try #require(try dompet())
        #expect(p.jenis == .transfer && p.pocket === bank && p.pocketTujuan === ojek)
    }

    @Test func kalimatTopUpSampaiTransfer() throws {
        let hasil = try #require(
            Pembaca.baca(
                judul: "Top up berhasil", isi: "Top up Rp20.000 dari Mandiri berhasil.", app: "Gojek", diterima: jam))
        let p = try #require(try Pencatat.simpanKePerluDicek(hasil, app: "Gojek", context))
        #expect(p.jenis == .transfer && p.pocket === bank && p.pocketTujuan === ojek)
    }

    @Test func dompetDulu() throws {
        try dompet()
        #expect(try keluar(1) == nil, "satu kartu saja")
        try konfirmasiTransfer()
        try hanyaTransfer(1)
    }

    @Test func dompetSudahDikonfirmasi() throws {
        try dompet()
        try konfirmasiTransfer()
        #expect(try keluar(1) == nil)
        try hanyaTransfer(1)
    }

    @Test func bankDulu() throws {
        try keluar()
        try dompet(1)
        try konfirmasiTransfer()
        try hanyaTransfer(1)
    }

    @Test(arguments: [true, false])
    func bankSudahDikonfirmasi(sebelumKabarDompet: Bool) throws {
        let b = try #require(try keluar())
        if sebelumKabarDompet { try Pencatat.konfirmasi(b, context) }
        let a = try #require(try dompet(1))
        if !sebelumKabarDompet { try Pencatat.konfirmasi(b, context) }
        #expect(try Pencatat.mirip(a, context) == nil)
        try konfirmasiTransfer()
        try hanyaTransfer(1)
    }

    @Test(arguments: [true, false])
    func transferDilewatiTidakMenghilangkanPasangan(dompetDulu: Bool) throws {
        if dompetDulu {
            try dompet()
            try keluar(1)
        } else {
            try keluar()
            try dompet(1)
        }
        try Pencatat.lewati(try #require(try menunggu().first { $0.jenis == .transfer }), context)
        #expect(try menunggu().map(\.jenis) == [.pengeluaran])
    }

    @Test(arguments: ["DBDB", "BDBD", "BBDD", "DDBB", "DBBD"], [true, false])
    func duaTopUpBerselangLimaMenit(urutan: String, langsung: Bool) throws {
        var (d, b) = (0.0, 0.0)
        for huruf in urutan {
            if huruf == "D" {
                try dompet(d * 5)
                d += 1
            } else {
                try keluar(b * 5 + 0.5)
                b += 1
            }
            if langsung { try konfirmasiTransfer() }
        }
        try konfirmasiTransfer()
        try hanyaTransfer(2)
    }

    @Test func pembayaranBernamaTidakDigabung() throws {
        try dompet()
        #expect(try keluar(1, nama: "Warung Contoh") != nil)
        try konfirmasiTransfer()
        #expect(try menunggu().map(\.namaTerbaca) == ["Warung Contoh"])
    }

    @Test func pasanganYangDiubahPemilikTidakDihapus() throws {
        let b = try #require(try keluar())
        try dompet(1)
        b.nominal = 21_000
        try context.save()
        try konfirmasiTransfer()
        #expect(try menunggu().count == 1)
    }

    @Test func transferKetikanSendiriTidakMenelanBelanja() throws {
        context.insert(Transaksi(
            jenis: .transfer, nominal: 20_000, judul: "Transfer", tanggal: jam, pocket: bank, pocketTujuan: ojek,
            sumber: .manual))
        try context.save()
        #expect(try keluar(1) != nil)
    }

    @Test func duaPocketMandiriTidakDitebak() throws {
        context.insert(Pocket(nama: "Mandiri Gaji", jenis: .bank, urutan: 2))
        let p = try #require(try dompet())
        #expect(p.jenis == .transfer && p.pocket == nil && p.pocketTujuan === ojek)
        #expect(try keluar(1) != nil)
    }

    @Test func lawanDicariPerKataUtuh() throws {
        let bca = Pocket(nama: "BCA", jenis: .bank, urutan: 2)
        let blu = Pocket(nama: "Tabungan", jenis: .bank, urutan: 3)
        for p in [bca, blu] { context.insert(p) }
        context.insert(AplikasiNotifikasi(namaApp: "blu by BCA Digital", pocket: blu))
        #expect(try dompet(nama: "BCA")?.pocket === bca)
        #expect(try dompet(20, nama: "BCA Digital")?.pocket === blu)
        #expect(try dompet(40, nama: "Mandir")?.jenis == .pemasukan)
        bank.nama = "Rekening Utama"
        #expect(try dompet(60)?.pocket === bank, "lewat nama app")
    }
}
