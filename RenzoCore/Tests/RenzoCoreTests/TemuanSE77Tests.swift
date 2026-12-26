import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// SE No 77: uang keluar atau masuk tanpa nama tidak digabung diam-diam ke Transfer yang senominal.
@MainActor struct TemuanSE77Tests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank = Pocket(nama: "Mandiri Uji", jenis: .bank, saldoAwal: 1_000_000)
    let ojek = Pocket(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, urutan: 1)
    let jam = Calendar.renzo.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 12))!
    let isiSaldo = "Top up Rp50.000 dari Mandiri berhasil."
    nonisolated static let belanja = [
        "Pembayaran QRIS Rp50.000 pada 26 Des 2026 berhasil.", "Pembayaran QRIS Rp50.000 berhasil.",
        "Pembayaran Rp50.000 berhasil.", "Pembayaran Rp50.000 pada 26 Des 2026 berhasil.",
        "Pembayaran tagihan Rp50.000 berhasil.", "Rekening kamu telah didebet Rp50.000.",
    ]

    init() throws {
        try RenzoStore.isiAwal(context)
        for p in [bank, ojek] { context.insert(p) }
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
    private func transaksi() throws -> [Transaksi] { try context.fetch(FetchDescriptor<Transaksi>()) }
    private func menunggu() throws -> [PerluDicek] { try context.fetch(FetchDescriptor<PerluDicek>()) }
    private func isi(_ hasil: [Pencatat.HasilCatat]) throws -> PerluDicek {
        switch try #require(hasil.first) {
        case .butuhKartu(let p), .perluDicek(let p): p
        }
    }
    private func topUp() throws -> PerluDicek {
        let p = try isi(try kirim(isiSaldo, app: "GoPay"))
        #expect(p.jenis == .transfer)
        p.pocket = bank
        return p
    }
    private func saldo(_ b: Int) { #expect(Hitung.saldo(bank) == b && Hitung.saldo(ojek) == 50_000) }

    @Test(arguments: belanja, [true, false])
    func belanjaTampilMirip(kalimat: String, sudahDikonfirmasi: Bool) throws {
        let t = try topUp()
        if sudahDikonfirmasi { try pilihLaluKonfirmasi(t, context) }
        let p = try isi(try kirim(kalimat, menit: 2))
        #expect(p.jenis == .pengeluaran && p.pocket === bank)
        #expect(try Pencatat.mirip(p, context) != nil || Pencatat.miripMenunggu(p, context) != nil)
        if !sudahDikonfirmasi { try pilihLaluKonfirmasi(t, context) }
        // Konfirmasi belakangan tidak menghapus kartunya.
        #expect(try menunggu().map(\.id) == [p.id])
        #expect(try Pencatat.mirip(p, context) != nil)
        try pilihLaluKonfirmasi(p, context)
        #expect(try transaksi().count == 2)
        saldo(900_000)
    }

    @Test(arguments: [true, false])
    func samaLewatiTidakMenambahCatatan(sudahDikonfirmasi: Bool) throws {
        let t = try topUp()
        if sudahDikonfirmasi { try pilihLaluKonfirmasi(t, context) }
        let p = try isi(try kirim("Pembayaran Rp50.000 berhasil.", menit: 2))
        try Pencatat.lewati(p, context)
        if !sudahDikonfirmasi { try pilihLaluKonfirmasi(t, context) }
        #expect(try transaksi().map(\.jenis) == [.transfer] && menunggu().isEmpty)
        saldo(950_000)
    }

    @Test(arguments: [
        "Top up Rp50.000 berhasil.", "Isi saldo Rp50.000 berhasil.", "Transfer Rp50.000 berhasil.",
    ], [true, false])
    func kabarPindahanTetapDigabung(kalimat: String, sudahDikonfirmasi: Bool) throws {
        let t = try topUp()
        if sudahDikonfirmasi { try pilihLaluKonfirmasi(t, context) }
        #expect(try kirim(kalimat, menit: 2).isEmpty)
        if !sudahDikonfirmasi { try pilihLaluKonfirmasi(t, context) }
        #expect(try transaksi().map(\.jenis) == [.transfer] && menunggu().isEmpty)
        saldo(950_000)
    }

    @Test(arguments: [true, false])
    func uangMasukTanpaSebutanTampil(sudahDikonfirmasi: Bool) throws {
        let t = try isi(try kirim("Transfer Rp50.000 ke GoPay berhasil."))
        #expect(t.jenis == .transfer && t.pocketTujuan === ojek)
        if sudahDikonfirmasi { try pilihLaluKonfirmasi(t, context) }
        let p = try isi(try kirim("Kamu menerima Rp50.000.", app: "GoPay", menit: 2))
        #expect(p.jenis == .pemasukan && p.pocket === ojek)
        #expect(try Pencatat.mirip(p, context) != nil || Pencatat.miripMenunggu(p, context) != nil)
        if !sudahDikonfirmasi { try pilihLaluKonfirmasi(t, context) }
        #expect(try menunggu().map(\.id) == [p.id])
    }

    @Test(arguments: ["Cashback Rp50.000 masuk berhasil.", "Kamu menerima Rp50.000 berhasil."], [true, false])
    func cashbackSesudahTransferTampil(kalimat: String, sudahDikonfirmasi: Bool) throws {
        let t = try isi(try kirim("Transfer Rp50.000 ke GoPay berhasil."))
        if sudahDikonfirmasi { try pilihLaluKonfirmasi(t, context) }
        let p = try isi(try kirim(kalimat, app: "GoPay", menit: 2))
        #expect(p.jenis == .pemasukan && p.pocket === ojek)
        if !sudahDikonfirmasi { try pilihLaluKonfirmasi(t, context) }
        #expect(try menunggu().map(\.id) == [p.id] && Pencatat.mirip(p, context) != nil)
    }

    /// Pembayaran datang lebih dulu dan masih menunggu: Transfer yang dikonfirmasi tidak menghapusnya.
    @Test(arguments: ["Pembayaran Rp50.000 berhasil.", "Rekening kamu telah didebet Rp50.000."], [true, false])
    func pembayaranDuluTetapMenunggu(kalimat: String, pilihSendiri: Bool) throws {
        let p = try isi(try kirim(kalimat))
        let t = try topUp()
        #expect(t.gantikan == nil)
        t.jenisDipilih = pilihSendiri
        try pilihLaluKonfirmasi(t, context)
        #expect(try menunggu().map(\.id) == [p.id] && Pencatat.mirip(p, context) != nil)
        try pilihLaluKonfirmasi(p, context)
        saldo(900_000)
    }

    private func transferKeOjek(menit: Double = 2) throws -> PerluDicek {
        try isi(try kirim("Transfer Rp50.000 ke GoPay berhasil.", menit: menit))
    }

    @Test(arguments: [
        "Cashback Rp50.000 masuk berhasil.", "Bunga Rp50.000 diterima.", "Gaji Rp50.000 masuk.",
        "Refund Rp50.000 diterima.", "Hadiah Rp50.000 sudah masuk ke GoPay kamu.", "Bonus Rp50.000 masuk.",
    ], [true, false])
    func bukanPindahanTetapMenunggu(kalimat: String, pilihSendiri: Bool) throws {
        let p = try isi(try kirim(kalimat, app: "GoPay"))
        let t = try transferKeOjek()
        #expect(try Pencatat.barisDiganti(t, context) == nil)
        t.jenisDipilih = pilihSendiri
        try pilihLaluKonfirmasi(t, context)
        #expect(try menunggu().map(\.id) == [p.id])
    }

    @Test(arguments: ["Dana masuk Rp50.000.", "Kamu menerima Rp50.000."])
    func uangMasukDuluDilebur(kalimat: String) throws {
        let p = try isi(try kirim(kalimat, app: "GoPay"))
        let judul = p.judul
        let t = try transferKeOjek()
        #expect(try Pencatat.barisDiganti(t, context) == judul + " · 12.00")
        try pilihLaluKonfirmasi(t, context)
        #expect(try menunggu().isEmpty)
        #expect(try transaksi().map(\.jenis) == [.transfer])
        saldo(950_000)
    }

    @Test func duaUangMasukSatuYangDilebur() throws {
        try kirim("Dana masuk Rp50.000.", app: "GoPay")
        try kirim("Dana masuk Rp50.000.", app: "GoPay", menit: 1)
        let t = try transferKeOjek()
        try pilihLaluKonfirmasi(t, context)
        #expect(try menunggu().map(\.jenis) == [.pemasukan])
    }

    @Test(arguments: [true, false])
    func transferDilewatiAtauDigantiKartuTetapAda(dilewati: Bool) throws {
        let p = try isi(try kirim("Dana masuk Rp50.000.", app: "GoPay"))
        let t = try transferKeOjek()
        if dilewati {
            try Pencatat.lewati(t, context)
        } else {
            try Pencatat.ubahJenis(t, menjadi: .pengeluaran, context)
            #expect(try Pencatat.barisDiganti(t, context) == nil)
            try pilihLaluKonfirmasi(t, context)
        }
        #expect(try menunggu().map(\.id) == [p.id])
    }

    /// Uang keluar yang masih menunggu lalu uang masuk di Pocket lain: satu popup Transfer, hasilnya sama dengan
    /// urutan lain. Kata bayar tetap tidak dipasangkan.
    @Test(arguments: [
        ("Dana keluar Rp50.000 berhasil.", true), ("Transaksi Rp50.000 dari rekening kamu berhasil.", true),
        ("Rp50.000 didebit dari rekening Anda.", true), ("Rekening kamu telah didebet Rp50.000.", true),
        ("Pembayaran Rp50.000 berhasil.", false),
    ])
    func keluarMenungguLaluMasuk(kalimat: String, dipasangkan: Bool) throws {
        let p = try isi(try kirim(kalimat))
        let t = try isi(try kirim("Dana masuk Rp50.000.", app: "GoPay", menit: 2))
        #expect((t.jenis == .transfer) == dipasangkan)
        #expect(try (Pencatat.barisDiganti(t, context) != nil) == dipasangkan)
        guard dipasangkan else { return #expect(try menunggu().count == 2 && p.jenis == .pengeluaran) }
        try pilihLaluKonfirmasi(t, context)
        #expect(try transaksi().map(\.jenis) == [.transfer] && menunggu().isEmpty)
        saldo(950_000)
    }

    @Test func notifikasiSamaTidakDiprosesDuaKali() throws {
        try kirim("Pembayaran Rp50.000 berhasil.")
        #expect(try kirim("Pembayaran Rp50.000 berhasil.").isEmpty)
    }
}
