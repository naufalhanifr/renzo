import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Uang keluar dari satu Pocket dan masuk ke Pocket lain dengan nominal sama: satu Transfer.
@MainActor struct TransferOtomatisTests {
    let wadah = try! RenzoStore.container(inMemory: true)
    var context: ModelContext { wadah.mainContext }
    let asal = Pocket(nama: "Harian Uji", jenis: .bank, saldoAwal: 1_000_000)
    let tujuan = Pocket(nama: "Simpanan", jenis: .bank, saldoAwal: 1_000_000, urutan: 1)
    let jam = Calendar.renzo.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 12))!

    nonisolated static let keluar = "Transfer Rp150.000 ke PENGUJI UJI berhasil"
    nonisolated static let masuk = "Transfer masuk Rp150.000 dari PENGUJI UJI berhasil"
    nonisolated static let keluarPolos = "Rekening kamu telah didebet Rp150.000."
    nonisolated static let masukPolos = "Transfer masuk Rp150.000 berhasil."

    init() throws {
        try RenzoStore.isiAwal(context)
        for p in [asal, tujuan] { context.insert(p) }
        for (app, p) in [("Livin' by Mandiri", asal), ("BCA mobile", tujuan)] {
            context.insert(AplikasiNotifikasi(namaApp: app, pocket: p))
        }
        try context.save()
    }

    @discardableResult private func kirim(_ isi: String, app: String, menit: Double) throws -> [Pencatat.HasilCatat] {
        let hasil = try #require(Pembaca.baca(judul: "Info", isi: isi, app: app, diterima: jam + menit * 60))
        return try Pencatat.catatOtomatis(hasil, judul: "Info", isi: isi, app: app, context)
    }
    /// Dua notifikasi, urutan datang bebas.
    @discardableResult private func pasang(
        _ keluar: String, _ masuk: String, keluarDulu: Bool, selang: Double = 1
    ) throws -> [Pencatat.HasilCatat] {
        let sisi = [(keluar, "Livin' by Mandiri"), (masuk, "BCA mobile")]
        let (a, b) = keluarDulu ? (sisi[0], sisi[1]) : (sisi[1], sisi[0])
        try kirim(a.0, app: a.1, menit: 0)
        return try kirim(b.0, app: b.1, menit: selang)
    }
    private func transaksi() throws -> [Transaksi] {
        try context.fetch(FetchDescriptor<Transaksi>(sortBy: [SortDescriptor(\.tanggal)]))
    }
    private func kartu() throws -> [PerluDicek] { try context.fetch(FetchDescriptor<PerluDicek>()) }

    @Test(
        arguments: [
            (keluar, masuk),
            (keluar, "Transfer masuk Rp150.000 dari PENGUJI U berhasil"),
            ("Transfer Rp150.000 ke P UJI berhasil", masuk),
            ("Transfer Rp150.000 ke PENGUJI berhasil", masuk),
            (keluarPolos, masuk),
            (keluar, masukPolos),
            (keluarPolos, masukPolos),
            ("Transfer Rp150.000 ke BCA TABUNGAN berhasil", masuk),
            (keluar, "Transfer masuk Rp150.000 dari KANTOR HARIAN berhasil"),
        ], [true, false])
    func digabungOtomatis(isi: (String, String), keluarDulu: Bool) throws {
        let hasil = try pasang(isi.0, isi.1, keluarDulu: keluarDulu)
        guard case .tercatat(let t, let diganti) = hasil.first else { return #expect(Bool(false), "harus otomatis") }
        #expect(t.jenis == .transfer && t.pocket === asal && t.pocketTujuan === tujuan && diganti != nil)
        #expect(t.judul == "Harian Uji ke Simpanan")
        #expect(try transaksi().count == 1)
        #expect(try kartu().isEmpty)
        #expect(Hitung.saldo(asal) == 850_000 && Hitung.saldo(tujuan) == 1_150_000)
    }

    nonisolated static let namaLain = "Transfer masuk Rp150.000 dari ORANG KARANGAN berhasil"

    @Test(arguments: [true, false])
    func namaBedaJadiKartuTransfer(keluarDulu: Bool) throws {
        let hasil = try pasang(Self.keluar, Self.namaLain, keluarDulu: keluarDulu)
        guard case .butuhKartu(let p) = hasil.first else { return #expect(Bool(false), "harus kartu") }
        #expect(p.jenis == .transfer && p.pocket === asal && p.pocketTujuan === tujuan)
        #expect(try transaksi().count == 1)
        try Pencatat.konfirmasi(p, context)
        #expect(try transaksi().map(\.jenis) == [.transfer])
        #expect(Hitung.saldo(asal) == 850_000 && Hitung.saldo(tujuan) == 1_150_000)
    }

    @Test(arguments: [true, false])
    func kartuDilewatiCatatanPertamaTetap(keluarDulu: Bool) throws {
        try pasang(Self.keluar, Self.namaLain, keluarDulu: keluarDulu)
        let pertama = try transaksi().map(\.id)
        try Pencatat.lewati(try #require(try kartu().first), context)
        #expect(try transaksi().map(\.id) == pertama && pertama.count == 1)
    }

    /// Disimpan sebagai catatan biasa: di Pocket app pengirimnya, catatan pertama tetap.
    @Test(arguments: [true, false])
    func kartuDiubahJadiCatatanBiasa(keluarDulu: Bool) throws {
        try pasang(Self.keluar, Self.namaLain, keluarDulu: keluarDulu)
        let p = try #require(try kartu().first)
        try Pencatat.ubahJenis(p, menjadi: keluarDulu ? .pemasukan : .pengeluaran, context)
        #expect(p.pocket === (keluarDulu ? tujuan : asal) && p.pocketTujuan == nil)
        try Pencatat.konfirmasi(p, context)
        #expect(try transaksi().count == 2)
        #expect(Hitung.saldo(asal) == 850_000 && Hitung.saldo(tujuan) == 1_150_000)
    }

    @Test(
        arguments: [
            ("Pembayaran QRIS Rp150.000 ke TOKO UJI berhasil", masuk),
            ("Pembayaran Rp150.000 ke TOKO UJI berhasil", masukPolos),
            ("Pembelian Rp150.000 di TOKO UJI berhasil", masuk),
            ("Pembayaran tagihan Rp150.000 berhasil dibayar.", masuk),
            (keluar, "Cashback Rp150.000 masuk ke rekening kamu berhasil"),
            (keluar, "Bunga tabungan Rp150.000 telah masuk ke rekening kamu"),
            (keluar, "Gaji Rp150.000 telah masuk ke rekening kamu"),
        ], [true, false])
    func belanjaDanPemasukanLainTidakDigabung(isi: (String, String), keluarDulu: Bool) throws {
        try pasang(isi.0, isi.1, keluarDulu: keluarDulu)
        #expect(try transaksi().allSatisfy { $0.jenis != .transfer })
        #expect(try kartu().allSatisfy { $0.jenis != .transfer })
    }

    @Test(arguments: [true, false])
    func selangEnamMenitTidakDigabung(keluarDulu: Bool) throws {
        try pasang(Self.keluar, Self.masuk, keluarDulu: keluarDulu, selang: 6)
        #expect(try transaksi().map(\.jenis).contains(.transfer) == false && transaksi().count == 2)
    }

    @Test(arguments: [true, false])
    func pocketSamaTidakDigabung(keluarDulu: Bool) throws {
        let isi = keluarDulu ? [Self.keluar, Self.masuk] : [Self.masuk, Self.keluar]
        for (i, teks) in isi.enumerated() { try kirim(teks, app: "Livin' by Mandiri", menit: Double(i)) }
        #expect(try transaksi().allSatisfy { $0.jenis != .transfer })
        #expect(try kartu().allSatisfy { $0.jenis != .transfer })
    }

    @Test func duaCalonTidakDitebak() throws {
        try kirim(Self.keluar, app: "Livin' by Mandiri", menit: 0)
        try kirim(Self.keluarPolos, app: "Livin' by Mandiri", menit: 1)
        for k in try kartu() { try Pencatat.konfirmasi(k, context) }
        try kirim(Self.masuk, app: "BCA mobile", menit: 2)
        #expect(try transaksi().allSatisfy { $0.jenis != .transfer })
        #expect(try kartu().allSatisfy { $0.jenis != .transfer })
    }
}

extension TransferOtomatisTests {
    /// Uang keluar yang cocok dengan Bills, sudah atau belum tercatat, bukan sisi Transfer.
    @Test(arguments: [true, false])
    func pembayaranBillsTidakDigabung(keluarDulu: Bool) throws {
        let kategori = try context.fetch(FetchDescriptor<Kategori>()).first { $0.jenis == .pengeluaran }
        try KelolaBills.simpan(
            IsianBills(
                jenis: .bills, nama: "Internet Uji", nominal: 150_000, jatuhTempoPertama: jam, pocket: asal,
                kategori: kategori), context)
        try pasang(Self.keluarPolos, Self.masuk, keluarDulu: keluarDulu)
        #expect(try transaksi().allSatisfy { $0.jenis != .transfer })
        #expect(try kartu().allSatisfy { $0.jenis != .transfer })
    }
}

extension TransferOtomatisTests {
    private func kedua(_ keluarDulu: Bool) throws -> [Pencatat.HasilCatat] {
        try keluarDulu
            ? kirim(Self.masuk, app: "BCA mobile", menit: 1) : kirim(Self.keluar, app: "Livin' by Mandiri", menit: 1)
    }
    private func pertama(_ keluarDulu: Bool) throws {
        try kirim(keluarDulu ? Self.keluar : Self.masuk, app: keluarDulu ? "Livin' by Mandiri" : "BCA mobile", menit: 0)
    }
    private func harusKartu(_ hasil: [Pencatat.HasilCatat]) throws {
        guard case .butuhKartu = hasil.first else { return #expect(Bool(false), "harus kartu") }
        #expect(try transaksi().count == 1)
    }

    @Test(arguments: [true, false])
    func yangDieditTidakDigantikanOtomatis(keluarDulu: Bool) throws {
        try pertama(keluarDulu)
        try #require(try transaksi().first).judul = "Sewa Uji"
        try harusKartu(try kedua(keluarDulu))
    }

    @Test(arguments: [true, false])
    func yangDikonfirmasiLewatKartuTidakDigantikanOtomatis(keluarDulu: Bool) throws {
        let (isi, app) = keluarDulu ? (Self.keluar, "Livin' by Mandiri") : (Self.masuk, "BCA mobile")
        let hasil = try #require(Pembaca.baca(judul: "Info", isi: isi, app: app, diterima: jam))
        try Pencatat.konfirmasi(try #require(try Pencatat.simpanKePerluDicek(hasil, app: app, context)), context)
        try harusKartu(try kedua(keluarDulu))
    }

    @Test(arguments: [true, false])
    func gojekYangMenggantikanLewatKartu(keluarDulu: Bool) throws {
        let dompet = Pocket(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, urutan: 2)
        context.insert(dompet)
        context.insert(AplikasiNotifikasi(namaApp: "Gojek", pocket: dompet))
        try context.save()
        // Bank selalu lebih dulu: Gojek yang menyusul akan menghapus catatan.
        try kirim(keluarDulu ? Self.keluar : Self.masuk, app: "Livin' by Mandiri", menit: 0)
        try harusKartu(try kirim(keluarDulu ? Self.masuk : Self.keluar, app: "Gojek", menit: 1))
    }

    @Test(arguments: [true, false])
    func satuTransferSatuNotifikasi(keluarDulu: Bool) throws {
        try pasang(Self.keluar, Self.masuk, keluarDulu: keluarDulu)
        try kirim(Self.keluarPolos, app: "Livin' by Mandiri", menit: 3)
        #expect(try transaksi().filter { $0.jenis == .transfer }.count == 1)
    }
}
