import Foundation
import SwiftData
import Testing
@testable import RenzoCore

/// Autodebet dan Bills tidak boleh tercatat dua kali.
@MainActor struct BillsDobelTests {
    let wadah = try! RenzoStore.container(inMemory: true)
    var context: ModelContext { wadah.mainContext }
    let bank = Pocket(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000)
    let jam = Calendar.renzo.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
    let hari: TimeInterval = 86_400

    init() throws {
        try RenzoStore.isiAwal(context)
        context.insert(bank)
        context.insert(AplikasiNotifikasi(namaApp: "Livin' by Mandiri", pocket: bank))
        try context.save()
    }

    private func bills(_ nama: String = "Internet Uji", tempo: Date? = nil) throws -> Bills {
        let kategori = try context.fetch(FetchDescriptor<Kategori>()).first { $0.jenis == .pengeluaran }
        return try KelolaBills.simpan(
            IsianBills(
                jenis: .bills, nama: nama, nominal: 150_000, jatuhTempoPertama: tempo ?? jam, pocket: bank,
                kategori: kategori), context)
    }
    @discardableResult private func kirim(_ isi: String, selang: TimeInterval = 0) throws -> [Pencatat.HasilCatat] {
        let hasil = try #require(
            Pembaca.baca(judul: "Info", isi: isi, app: "Livin' by Mandiri", diterima: jam + selang))
        return try Pencatat.catatOtomatis(hasil, judul: "Info", isi: isi, app: "Livin' by Mandiri", context)
    }
    private func transaksi() throws -> [Transaksi] {
        try context.fetch(FetchDescriptor<Transaksi>(sortBy: [SortDescriptor(\.tanggal)]))
    }

    /// 1. Nama berbeda sedikit: tercatat tanpa terhubung, lalu "Tandai lunas" mencatat lagi.
    @Test func tandaiLunasTidakMencatatDuaKali() throws {
        let b = try bills()
        try kirim("Pembayaran ke Provider Karangan Rp150.000 berhasil.")
        #expect(try KelolaBills.calonPembayaran(b, jatuhTempo: jam, context).map(\.id) == transaksi().map(\.id))
    }

    /// 2. Notifikasi datang sesudah "Tandai lunas", berhari-hari kemudian.
    @Test func notifikasiSesudahTandaiLunasTidakOtomatis() throws {
        let b = try bills()
        try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, context)
        let hasil = try kirim("Pembayaran ke Internet Uji Rp150.000 berhasil.", selang: 2 * hari)
        guard case .butuhKartu = hasil.first else { return #expect(Bool(false), "tercatat dobel") }
        #expect(try transaksi().count == 1)
    }

    @Test func pakaiYangSudahAdaTidakMengubahSaldo() throws {
        let b = try bills()
        try kirim("Pembayaran ke Provider Karangan Rp150.000 berhasil.")
        let ada = try #require(try KelolaBills.calonPembayaran(b, jatuhTempo: jam, context).first)
        #expect(try KelolaBills.hubungkanPembayaran(ada, ke: b, jatuhTempo: jam, context))
        #expect(try transaksi().count == 1 && Hitung.saldo(bank) == 850_000)
        #expect(Hitung.statusBills(b, jatuhTempo: jam, hariIni: jam) == .lunas)
        #expect(try KelolaBills.hubungkanPembayaran(ada, ke: b, jatuhTempo: jam, context) == false)
        #expect(try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, context) == nil)
    }

    @Test(arguments: [(-7, 150_000, true), (7, 150_000, true), (-8, 150_000, false), (0, 99_000, false)])
    func batasCalon(selang: Int, nominal: Int, masuk: Bool) throws {
        let b = try bills()
        context.insert(
            Transaksi(
                jenis: .pengeluaran, nominal: nominal, judul: "Lain", tanggal: jam + Double(selang) * hari, pocket: bank))
        #expect(try KelolaBills.calonPembayaran(b, jatuhTempo: jam, context).isEmpty != masuk)
    }

    @Test func namaSamaNominalBedaJadiCalon() throws {
        let b = try bills()
        context.insert(Transaksi(jenis: .pengeluaran, nominal: 155_000, judul: "internet uji", tanggal: jam, pocket: bank))
        #expect(try KelolaBills.calonPembayaran(b, jatuhTempo: jam, context).count == 1)
    }

    @Test func calonDariPocketLainDanKategoriSamaUrutDanDibatasi() throws {
        let b = try bills()
        let lain = Pocket(nama: "Dompet Uji", jenis: .ewallet, saldoAwal: 0)
        context.insert(lain)
        func catat(_ nominal: Int, _ kategori: Kategori?, hariKe: Double = 0) -> Transaksi {
            let t = Transaksi(
                jenis: .pengeluaran, nominal: nominal, judul: "Lain", tanggal: jam + hariKe * hari, pocket: lain,
                kategori: kategori)
            context.insert(t)
            return t
        }
        let batas = catat(165_000, b.kategori)
        _ = catat(165_001, b.kategori)
        _ = catat(150_001, nil)
        let jauh = catat(150_000, nil, hariKe: 3)
        let dekat = catat(150_000, nil, hariKe: 1)
        let calon = try KelolaBills.calonPembayaran(b, jatuhTempo: jam, context)
        #expect(calon.map(\.id) == [dekat.id, jauh.id, batas.id])
        for _ in 0..<5 { _ = catat(150_000, nil) }
        #expect(try KelolaBills.calonPembayaran(b, jatuhTempo: jam, context).count == 5)
        #expect(try KelolaBills.hubungkanPembayaran(batas, ke: b, jatuhTempo: jam, context))
        #expect(batas.nominal == 165_000 && batas.pocket === lain && batas.judul == "Lain" && b.nominal == 150_000)
    }

    @Test func sesudahDicocokkanTidakDitahanLagi() throws {
        let b = try bills()
        try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, context)
        let hasil = try kirim("Pembayaran ke Internet Uji Rp150.000 berhasil.", selang: 2 * hari)
        guard case .butuhKartu(let p) = hasil.first else { return #expect(Bool(false), "harus kartu") }
        #expect(try Pencatat.mirip(p, context)?.bills?.id == b.id)
        try Pencatat.lewati(p, context)
        let lagi = try kirim("Pembayaran ke Toko Uji Rp150.000 berhasil.", selang: 3 * hari)
        guard case .tercatat = lagi.first else { return #expect(Bool(false), "harus otomatis") }
    }

    @Test(arguments: ["Pembayaran Rp150.000 ke PT Karangan berhasil.", "Autodebet Rp150.000 ke PT Karangan berhasil didebet."])
    func tidakDitebak(isi: String) throws {
        let b = try bills()
        // Tanpa kata tagihan atau debet; atau dua Bills yang sama-sama cocok.
        if isi.hasPrefix("Autodebet") { _ = try bills("Air Uji") }
        try kirim(isi, selang: hari)
        #expect(try transaksi().map { $0.bills?.id } == [nil])
        #expect(try KelolaBills.calonPembayaran(b, jatuhTempo: jam, context).count == 1)
    }

    @Test(arguments: [
        ("Rekening kamu telah didebet Rp150.000.", true),
        ("Rekening kamu telah didebet Rp150.000 ke PT Karangan.", false),
        ("Rekening kamu didebet Rp150.000 untuk top up.", false),
        ("Rekening kamu didebet Rp150.000 untuk transfer.", false),
        ("Rekening kamu didebet Rp150.000 via QRIS.", false),
        ("Rekening kamu didebet Rp150.000 untuk tarik tunai.", false),
        ("Tagihan Rp150.000 ke PT Karangan berhasil dibayar.", true),
    ])
    func didebetSajaTidakCukup(isi: String, terhubung: Bool) throws {
        let b = try bills()
        try kirim(isi)
        if !isi.contains("top up") { #expect(try transaksi().count == 1) }
        #expect(try transaksi().contains { $0.bills?.id == b.id } == terhubung)
    }

    @Test func jatuhTempoJauhTidakDihubungkan() throws {
        _ = try bills(tempo: jam + 5 * hari)
        try kirim("Autodebet Rp150.000 ke PT Karangan berhasil didebet.")
        #expect(try transaksi().map { $0.bills?.id } == [nil])
    }

    /// 3. Autodebet dengan nama lain tidak melunasi Bills-nya.
    @Test func autodebetNamaLainTerhubung() throws {
        let b = try bills()
        try kirim("Autodebet Rp150.000 ke PT Karangan berhasil didebet.", selang: hari)
        #expect(try transaksi().map { $0.bills?.id } == [b.id])
    }

    /// App dengan 2+ Pocket selalu lewat kartu; hubungannya sama dengan jalur otomatis.
    @Test func autodebetLewatKartuTerhubung() throws {
        let b = try bills()
        let lain = Pocket(nama: "Dompet Uji", jenis: .bank, saldoAwal: 0)
        context.insert(lain)
        context.insert(AplikasiNotifikasi(namaApp: "Livin' by Mandiri\u{1F}2", pocket: lain))
        try context.save()
        let isi = "Autodebet Rp150.000 ke PT Karangan berhasil."
        try kirim(isi)
        try kirim(isi)  // notifikasi yang sama tetap sekali
        let kartu = try context.fetch(FetchDescriptor<PerluDicek>())
        #expect(kartu.count == 1)
        kartu[0].pocket = bank
        kartu[0].kategori = b.kategori
        #expect(try Pencatat.konfirmasi(kartu[0], context).bills?.id == b.id)
        #expect(try KelolaBills.calonPembayaran(b, jatuhTempo: jam, context).isEmpty)
        try kirim(isi)
        #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 0)
    }

    private func konfirmasiKartu(_ b: Bills) throws {
        for kartu in try context.fetch(FetchDescriptor<PerluDicek>()) {
            kartu.pocket = bank
            (kartu.jenis, kartu.belumPasti) = (.pengeluaran, false)
            kartu.kategori = b.kategori
            try Pencatat.konfirmasi(kartu, context)
        }
    }

    /// Autodebet butuh bukti uang berpindah; "berhasil" atau "aktif" saja jadi kartu, apa pun kata lainnya.
    @Test(arguments: [
        "Autodebet Rp150.000 berhasil.",
        "Autodebet Rp150.000 berhasil dipasang.",
        "Auto debit Rp150.000 sukses.",
        "Debet otomatis Rp150.000 berhasil.",
        "Autodebet Rp150.000 sudah aktif.",
        "Autodebet Rp150.000 berhasil didaftarkan.",
        "Autodebet Rp150.000 telah diaktifkan.",
        "Pendaftaran autodebet tagihan Rp150.000 berhasil.",
        "Autodebet Rp150.000 sudah terdaftar.",
        "Registrasi autodebet tagihan Rp150.000 berhasil.",
        "Daftar autodebet tagihan Rp150.000 berhasil.",
        "Autodebet tagihan Rp150.000 berhasil disetel.",
        "Autodebet Rp150.000 dari rekening yang sudah terdaftar berhasil.",
        "Pendaftaran pembayaran otomatis Rp150.000 berhasil.",
        "Autodebet Rp150.000 akan didebet besok.",
        "Autodebet Rp150.000 dijadwalkan, didebet tanggal 25.",
        "Autodebet Rp150.000 belum dibayar.",
        "Pembayaran autodebet Rp150.000 berhasil dibuat.",
        "Pembayaran otomatis tagihan Rp150.000 berhasil dibuat.",
        "Pembayaran autodebet Rp150.000 sukses dihentikan.",
        "Bayar otomatis tagihan Rp150.000 berhasil.",
    ])
    func tanpaBuktiBayarTidakOtomatis(isi: String) throws {
        try bills()
        if Pembaca.baca(judul: "Info", isi: isi, app: "Livin' by Mandiri", diterima: jam) != nil { try kirim(isi) }
        #expect(try transaksi().isEmpty)
    }

    /// Kartunya dikonfirmasi: pendaftaran tetap tidak melunasi, selebihnya terhubung.
    @Test(arguments: [
        ("Autodebet Rp150.000 berhasil didaftarkan.", false),
        ("Autodebet Rp150.000 telah diaktifkan.", false),
        ("Pendaftaran autodebet tagihan Rp150.000 berhasil.", false),
        ("Autodebet Rp150.000 sudah terdaftar.", false),
        ("Registrasi autodebet tagihan Rp150.000 berhasil.", false),
        ("Daftar autodebet tagihan Rp150.000 berhasil.", false),
        ("Autodebet tagihan Rp150.000 berhasil disetel.", false),
        ("Autodebet Rp150.000 berhasil.", true),
        ("Autodebet Rp150.000 berhasil dibuat.", false),
        ("Autodebet Rp150.000 berhasil dihentikan.", false),
        ("Autodebet Rp150.000 berhasil dinonaktifkan.", false),
        ("Autodebet Rp150.000 berhasil diubah.", false),
        ("Autodebet Rp150.000 belum didebet.", false),
        ("Debet otomatis Rp150.000 berhasil.", true),
        ("Autodebet Rp150.000 dari rekening yang sudah terdaftar berhasil.", true),
    ])
    func kartuAutodebet(isi: String, terhubung: Bool) throws {
        let b = try bills()
        try kirim(isi)
        #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 1)
        try konfirmasiKartu(b)
        #expect(try transaksi().contains { $0.bills != nil } == terhubung)
    }

    @Test(arguments: [
        "Autodebet Rp150.000 berhasil dibayar.",
        "Autodebet Rp150.000 telah didebet.",
        "Auto debit Rp150.000 sudah dipotong.",
        "Pembayaran autodebet Rp150.000 berhasil.",
        "Pembayaran autodebet Rp150.000 berhasil dilakukan.",
        "Pembayaran otomatis Rp150.000 berhasil diproses.",
        "Autodebet Rp150.000 telah didebet. Bukti transaksi disimpan.",
        "Tagihan Rp150.000 berhasil dibayar.",
        "Autodebet Rp150.000 dari rekening terdaftar berhasil didebet.",
        "Autodebet Rp150.000 dari rekening yang sudah terdaftar telah didebet.",
    ])
    func pembayaranSungguhanTetapOtomatis(isi: String) throws {
        let b = try bills()
        try kirim(isi)
        #expect(try transaksi().contains { $0.bills?.id == b.id })
    }

    /// Pesan di chat Gojek atau Shopee tidak melunasi Bills dari katanya saja, juga lewat kartu.
    @Test(arguments: ["Gojek", "Shopee"])
    func appBerchatTidakMelunasiDariKata(app: String) throws {
        let b = try bills()
        context.insert(AplikasiNotifikasi(namaApp: app, pocket: bank))
        try context.save()
        let isi = "Tagihan Rp150.000 berhasil dibayar."
        let hasil = try #require(Pembaca.baca(judul: "Info", isi: isi, app: app, diterima: jam))
        try Pencatat.catatOtomatis(hasil, judul: "Info", isi: isi, app: app, context)
        try konfirmasiKartu(b)
        #expect(try transaksi().count == 1)
        #expect(try transaksi().allSatisfy { $0.bills == nil })
    }

    @Test func biayaPendaftaranTetapOtomatis() throws {
        try kirim("Pembayaran biaya pendaftaran kursus Rp150.000 berhasil.")
        #expect(try transaksi().count == 1)
    }

    /// Lebih panjang dari yang dibaca pembaca: tidak diputuskan otomatis.
    @Test(arguments: [(900, 1), (1_000, 0)])
    func teksKepanjanganLewatKartu(isian: Int, tercatat: Int) throws {
        try kirim("Autodebet Rp150.000 telah didebet. " + String(repeating: "x", count: isian))
        #expect(try transaksi().count == tercatat)
        #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 1 - tercatat)
    }
}
