import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// No 254, PRD §4.4 "Batas cocok": Bills yang masih tampil Terlewat dikenali pembayarannya, paling jauh satu Periode
/// ke belakang; "Sekali" selama masih tampil. Tetap menunggu Konfirmasi.
@MainActor struct BillsTerlewatTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank = Pocket(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000)
    let kalender = Calendar.renzo

    init() throws {
        try RenzoStore.isiAwal(context)
        context.insert(bank)
        try RenzoStore.pengaturan(context).tanggalMulaiPeriode = 1
        try context.save()
    }

    private func tanggal(_ bulan: Int, _ hari: Int) -> Date {
        kalender.date(from: DateComponents(year: 2025, month: bulan, day: hari, hour: 12))!
    }

    private func kategori() throws -> Kategori? {
        try context.fetch(FetchDescriptor<Kategori>()).first { $0.jenis == .pengeluaran && $0.bisaDipilih }
    }

    @discardableResult private func bills(
        _ nama: String, _ mulai: Date, ulang: Ulang = .bulanan, kali: Int? = nil
    ) throws -> Bills {
        var isian = IsianBills(
            jenis: .bills, nama: nama, nominal: 120_000, jatuhTempoPertama: mulai, pocket: bank, kategori: try kategori())
        isian.ulang = ulang
        isian.berakhirSetelah = kali
        return try KelolaBills.simpan(isian, context)
    }

    private func kartu(_ nominal: Int, _ pada: Date, nama: String? = nil) throws -> PerluDicek {
        let p = PerluDicek(
            sumber: .notifikasi, nominal: nominal, jenis: .pengeluaran, judul: "Uji", tanggal: pada, pocket: bank,
            kategori: try kategori(), namaTerbaca: nama)
        context.insert(p)
        try context.save()
        return p
    }

    private func jumlahTransaksi() throws -> Int { try context.fetchCount(FetchDescriptor<Transaksi>()) }

    @Test func sekaliTerlewatLamaDikenaliLaluLunasSesudahKonfirmasi() throws {
        let b = try bills("Sekali Uji", tanggal(11, 10), kali: 1)
        let sebelum = try jumlahTransaksi()
        let p = try kartu(120_000, tanggal(12, 28))
        #expect(try Pencatat.billsCocok(p, context) === b)
        // Tidak ada yang tercatat tanpa Konfirmasi.
        #expect(try jumlahTransaksi() == sebelum)
        try Pencatat.isiDariBills(p, context)
        let t = try Pencatat.konfirmasi(p, context)
        #expect(t.bills === b)
        #expect(t.jatuhTempoDibayar.map { kalender.isDate($0, inSameDayAs: tanggal(11, 10)) } == true)
    }

    @Test func bulananTerlewatDiPeriodeLaluMelunasiYangTerlama() throws {
        let b = try bills("Bulanan Uji", tanggal(11, 20))
        let p = try kartu(120_000, tanggal(12, 28))
        #expect(try Pencatat.billsCocok(p, context) === b)
        try Pencatat.isiDariBills(p, context)
        let t = try Pencatat.konfirmasi(p, context)
        #expect(t.jatuhTempoDibayar.map { kalender.isDate($0, inSameDayAs: tanggal(11, 20)) } == true)
    }

    @Test func bulananTerlewatSebelumPeriodeLaluTidakDikenali() throws {
        let b = try bills("Bulanan Uji", tanggal(10, 20))
        // Yang di Periode lalu dan Periode ini sudah Lunas: tinggal 20 Okt, di luar batas.
        _ = try KelolaBills.tandaiLunas(b, jatuhTempo: tanggal(11, 20), tanggal: tanggal(11, 20), context)
        _ = try KelolaBills.tandaiLunas(b, jatuhTempo: tanggal(12, 20), tanggal: tanggal(12, 20), context)
        #expect(
            try KelolaBills.belumDibayarCocok(
                120_000, bank, tanggal(12, 28), nama: nil, chat: false, jenis: .pengeluaran, context
            ).isEmpty)
        #expect(try Pencatat.billsCocok(try kartu(120_000, tanggal(12, 28)), context) == nil)
    }

    @Test(arguments: [(144_000, true), (96_000, true), (150_000, false), (90_000, false)])
    func namaCocokDenganBedaPalingBanyakDuaPuluhPersen(nominal: Int, cocok: Bool) throws {
        let b = try bills("Listrik Uji", tanggal(11, 10), kali: 1)
        let p = try kartu(nominal, tanggal(12, 28), nama: "Listrik Uji")
        #expect((try Pencatat.billsCocok(p, context) === b) == cocok)
    }

    /// No 256: nama lain yang terbaca tidak pernah mengisi dari Bills, di seluruh jendela.
    @Test(arguments: [(11, 10), (12, 27)])
    func namaLainTidakDiisiDariBills(bulan: Int, hari: Int) throws {
        _ = try bills("Asuransi Contoh", tanggal(bulan, hari), kali: 1)
        let p = try kartu(120_000, tanggal(12, 28), nama: "Toko Contoh")
        #expect(try Pencatat.billsCocok(p, context) == nil)
        try Pencatat.isiDariBills(p, context)
        #expect(p.judul == "Uji")
        #expect(try Pencatat.konfirmasi(p, context).bills == nil)
    }

    /// No 256, §2: autodebet dalam 3 hari tetap mengisi dari Bills walau namanya lain; lebih dari itu tidak.
    @Test(arguments: [(26, true), (20, false)])
    func autodebetNamaLainDalamTigaHari(hari: Int, cocok: Bool) throws {
        let b = try bills("Asuransi Contoh", tanggal(12, hari), kali: 1)
        let p = try kartu(120_000, tanggal(12, 28), nama: "Toko Contoh")
        p.sidikGambar = Pencatat.tandaAutodebet + "uji"
        #expect((try Pencatat.billsCocok(p, context) === b) == cocok)
        try Pencatat.isiDariBills(p, context)
        #expect((try Pencatat.konfirmasi(p, context).bills === b) == cocok)
    }
}
