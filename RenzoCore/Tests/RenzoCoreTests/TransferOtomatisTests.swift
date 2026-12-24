import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Uang keluar dari satu Pocket dan masuk ke Pocket lain dengan nominal sama: kartu Transfer, tidak pernah diam-diam.
@MainActor struct TransferOtomatisTests {
    let wadah = try! wadahUji()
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

    @discardableResult private func kirim(_ isi: String, app: String, menit: Double) throws -> [HasilUji] {
        let hasil = try #require(Pembaca.baca(judul: "Info", isi: isi, app: app, diterima: jam + menit * 60))
        return try catatLaluSetujui(hasil, judul: "Info", isi: isi, app: app, context)
    }
    /// Dua notifikasi, urutan datang bebas.
    @discardableResult private func pasang(
        _ keluar: String, _ masuk: String, keluarDulu: Bool, selang: Double = 1
    ) throws -> [HasilUji] {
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
            ("Transfer Rp150.000 ke WARUNG KARANGAN berhasil", "Transfer masuk Rp150.000 dari ORANG MANDIRI berhasil"),
            (keluar, "Transfer masuk Rp150.000 dari KANTOR HARIAN berhasil"),
            ("Transfer Rp150.000 ke BCA TABUNGAN berhasil", masuk),
        ], [true, false])
    func selaluKartu(isi: (String, String), keluarDulu: Bool) throws {
        let hasil = try pasang(isi.0, isi.1, keluarDulu: keluarDulu)
        guard case .butuhKartu(let p) = hasil.first else { return #expect(Bool(false), "harus kartu") }
        #expect(p.jenis == .transfer && p.pocket === asal && p.pocketTujuan === tujuan)
        let pertama = try #require(try transaksi().first)
        #expect(try transaksi().count == 1 && pertama.jenis != .transfer)
        #expect(try Pencatat.akanDiganti(p, context)?.id == pertama.id)
        #expect(try Pencatat.mirip(p, context) == nil)
        try pilihLaluKonfirmasi(p, context)
        #expect(try transaksi().map(\.jenis) == [.transfer])
        #expect(try transaksi().first?.judul == "Harian Uji ke Simpanan")
        #expect(try kartu().isEmpty)
        #expect(Hitung.saldo(asal) == 850_000 && Hitung.saldo(tujuan) == 1_150_000)
    }

    /// Dua nama tanpa satu kata pun yang sama: tidak dipasangkan (SE No 41).
    @Test(
        arguments: [
            (keluar, "Transfer masuk Rp150.000 dari ORANG KARANGAN berhasil"),
            ("Transfer Rp150.000 ke ADI berhasil", "Transfer masuk Rp150.000 dari ADINDA PALSU berhasil"),
        ], [true, false])
    func namaBedaTidakDipasangkan(isi: (String, String), keluarDulu: Bool) throws {
        let hasil = try pasang(isi.0, isi.1, keluarDulu: keluarDulu)
        #expect(!hasil.contains { if case .butuhKartu(let p) = $0 { p.jenis == .transfer } else { false } })
    }

    nonisolated static let namaLain = "Transfer masuk Rp150.000 dari KARANGAN UJI berhasil"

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
        try pilihLaluKonfirmasi(p, context)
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
        for k in try kartu() { try pilihLaluKonfirmasi(k, context) }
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
    private func kedua(_ keluarDulu: Bool) throws -> [HasilUji] {
        try keluarDulu
            ? kirim(Self.masuk, app: "BCA mobile", menit: 1) : kirim(Self.keluar, app: "Livin' by Mandiri", menit: 1)
    }
    private func pertama(_ keluarDulu: Bool) throws {
        try kirim(keluarDulu ? Self.keluar : Self.masuk, app: keluarDulu ? "Livin' by Mandiri" : "BCA mobile", menit: 0)
    }
    private func harusKartu(_ hasil: [HasilUji]) throws {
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
        try pilihLaluKonfirmasi(try #require(try Pencatat.simpanKePerluDicek(hasil, app: app, context)), context)
        try harusKartu(try kedua(keluarDulu))
    }

    @Test(arguments: ["Gojek", "Shopee"], [true, false])
    func appBerchatDanBankSelaluKartu(appChat: String, chatDulu: Bool) throws {
        let dompet = Pocket(nama: "Dompet Uji", jenis: .ewallet, saldoAwal: 0, urutan: 2)
        context.insert(dompet)
        context.insert(AplikasiNotifikasi(namaApp: appChat, pocket: dompet))
        try context.save()
        let sisi = [(Self.masuk, appChat), (Self.keluar, "Livin' by Mandiri")]
        let (a, b) = chatDulu ? (sisi[0], sisi[1]) : (sisi[1], sisi[0])
        try kirim(a.0, app: a.1, menit: 0)
        for k in try kartu() { try pilihLaluKonfirmasi(k, context) }
        let pertama = try transaksi().map(\.id)
        try harusKartu(try kirim(b.0, app: b.1, menit: 1))
        #expect(try transaksi().map(\.id) == pertama && transaksi().first?.jenis != .transfer)
    }

    @Test(arguments: [true, false])
    func satuTransferSatuNotifikasi(keluarDulu: Bool) throws {
        try pasang(Self.keluar, Self.masuk, keluarDulu: keluarDulu)
        try pilihLaluKonfirmasi(try #require(try kartu().first), context)
        try kirim(Self.keluarPolos, app: "Livin' by Mandiri", menit: 3)
        #expect(try transaksi().filter { $0.jenis == .transfer }.count == 1)
    }
}

/// QA No 137 dan 138: belanja atau uang masuk lain yang lolos penyaring paling jauh jadi kartu.
extension TransferOtomatisTests {
    @Test(
        arguments: [
            ("Transaksi kartu debit Rp150.000 di TOKO CONTOH berhasil", masukPolos),
            ("Rekening kamu didebet Rp150.000 untuk TOKO UJI", masukPolos),
            ("Debit Rp150.000 TOKO UJI berhasil", masukPolos),
            ("Rp150.000 berhasil digunakan di TOKO UJI", masukPolos),
            ("Angsuran Rp150.000 berhasil didebet", masukPolos),
            ("Cicilan Rp150.000 berhasil didebet", masukPolos),
            ("Iuran Rp150.000 berhasil didebet", masukPolos),
            ("Premi Rp150.000 berhasil didebet", masukPolos),
            ("Tarik tunai Rp150.000 berhasil", masukPolos),
            (keluar, "THR Rp150.000 telah masuk ke rekening kamu"),
            (keluar, "Bonus Rp150.000 telah masuk ke rekening kamu"),
            (keluar, "Bagi hasil Rp150.000 telah masuk ke rekening kamu"),
            (keluar, "Dividen Rp150.000 telah masuk ke rekening kamu"),
            (keluar, "Reward Rp150.000 telah masuk ke rekening kamu"),
        ], [true, false])
    func tidakPernahDigabungDiam(isi: (String, String), keluarDulu: Bool) throws {
        let sisi = [(isi.0, "Livin' by Mandiri"), (isi.1, "BCA mobile")]
        let urut = keluarDulu ? sisi : sisi.reversed()
        for (i, (teks, app)) in urut.enumerated() {
            guard let hasil = Pembaca.baca(judul: "Info", isi: teks, app: app, diterima: jam + Double(i) * 60) else { continue }
            try Pencatat.catatOtomatis(hasil, judul: "Info", isi: teks, app: app, context)
        }
        #expect(try transaksi().allSatisfy { $0.jenis != .transfer })
    }
}

/// QA No 140: catatan pertama sudah diedit. Tiap jalan memindahkan Saldo tepat sekali.
extension TransferOtomatisTests {
    /// Catatan pertama diganti Kategorinya, lalu pasangannya datang.
    private func kartuSesudahDiedit(_ keluarDulu: Bool) throws -> (kartu: PerluDicek, pertama: UUID) {
        try pertama(keluarDulu)
        let t = try #require(try transaksi().first)
        t.kategori = try context.fetch(FetchDescriptor<Kategori>())
            .first { $0.jenis == t.kategori?.jenis && $0 !== t.kategori }
        try context.save()
        try harusKartu(try kedua(keluarDulu))
        let p = try #require(try kartu().first)
        #expect(try Pencatat.akanDiganti(p, context)?.id == t.id)
        #expect(try Pencatat.mirip(p, context) == nil)
        return (p, t.id)
    }
    private func saldo(_ a: Int, _ t: Int) {
        #expect(Hitung.saldo(asal) == a && Hitung.saldo(tujuan) == t)
    }

    @Test(arguments: [true, false])
    func dieditLaluDikonfirmasi(keluarDulu: Bool) throws {
        let (p, _) = try kartuSesudahDiedit(keluarDulu)
        try pilihLaluKonfirmasi(p, context)
        #expect(try transaksi().map(\.jenis) == [.transfer])
        saldo(850_000, 1_150_000)
    }

    /// Termasuk jalan "Nanti": kartunya menunggu di Perlu dicek, Jenisnya diubah di sana.
    @Test(arguments: [true, false])
    func dieditLaluDiubahJenisnya(keluarDulu: Bool) throws {
        let (p, pertama) = try kartuSesudahDiedit(keluarDulu)
        try Pencatat.ubahJenis(p, menjadi: keluarDulu ? .pemasukan : .pengeluaran, context)
        #expect(try Pencatat.mirip(p, context) == nil)
        try pilihLaluKonfirmasi(p, context)
        #expect(try transaksi().count == 2 && transaksi().contains { $0.id == pertama })
        saldo(850_000, 1_150_000)
    }

    @Test(arguments: [true, false])
    func dieditLaluDiubahDanDikembalikan(keluarDulu: Bool) throws {
        let (p, _) = try kartuSesudahDiedit(keluarDulu)
        try Pencatat.ubahJenis(p, menjadi: keluarDulu ? .pemasukan : .pengeluaran, context)
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        (p.pocket, p.pocketTujuan) = (asal, tujuan)
        try pilihLaluKonfirmasi(p, context)
        #expect(try transaksi().map(\.jenis) == [.transfer])
        saldo(850_000, 1_150_000)
    }

    @Test(arguments: [true, false])
    func dieditLaluDilewati(keluarDulu: Bool) throws {
        let (p, pertama) = try kartuSesudahDiedit(keluarDulu)
        try Pencatat.lewati(p, context)
        #expect(try transaksi().map(\.id) == [pertama])
        saldo(keluarDulu ? 850_000 : 1_000_000, keluarDulu ? 1_000_000 : 1_150_000)
    }

    @Test(arguments: [true, false])
    func yangPunyaRefundBukanCalon(keluarDulu: Bool) throws {
        try kirim(Self.keluar, app: "Livin' by Mandiri", menit: 0)
        let belanja = try #require(try transaksi().first)
        context.insert(Transaksi(
            jenis: .refund, nominal: 10_000, judul: "Refund Uji", tanggal: jam, pocket: asal,
            kategori: belanja.kategori, refundDari: belanja))
        try context.save()
        try kirim(Self.masuk, app: "BCA mobile", menit: keluarDulu ? 1 : -1)
        #expect(try transaksi().allSatisfy { $0.jenis != .transfer })
        #expect(try kartu().allSatisfy { $0.jenis != .transfer })
    }
}
