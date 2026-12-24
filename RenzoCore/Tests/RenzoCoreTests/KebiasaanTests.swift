import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct KebiasaanTests {
    let suite = "uji-kebiasaan-\(UUID().uuidString)"
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank: Pocket

    init() throws {
        let context = wadah.mainContext
        try RenzoStore.isiAwal(context)
        bank = try KelolaPocket.buat(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Jago"], context)
    }

    private func kartu(_ isi: String, app: String = "Jago", menit: Double = 0) throws -> PerluDicek {
        let waktu = Date.now - 86_400 + menit * 60
        try PengenalPocket.$suite.withValue(suite) {
            let h = try #require(Pembaca.baca(judul: "", isi: isi, app: app, diterima: waktu))
            _ = try Pencatat.catatOtomatis(h, judul: "", isi: isi, app: app, context)
        }
        return try #require(
            try context.fetch(FetchDescriptor<PerluDicek>(sortBy: [SortDescriptor(\.tanggal, order: .reverse)])).first)
    }

    private func masuk(_ nama: String, _ nominal: Int = 45_000, menit: Double = 0) throws -> PerluDicek {
        try kartu(
            "Transfer masuk Rp\(nominal) dari \(nama) ke rekening kamu berhasil.", menit: menit)
    }

    private func keluar(_ nama: String, _ nominal: Int = 45_000, menit: Double = 0) throws -> PerluDicek {
        try kartu("Pembayaran Rp\(nominal) ke \(nama) berhasil.", menit: menit)
    }

    /// SE No 62.
    @Test func nomorRekeningSesudahNamaBukanPotongan() throws {
        #expect(try keluar("PEMILIK UJI ****1234").namaTerbaca == "Pemilik Uji")
    }

    /// SE No 61.
    @Test(arguments: ["PEMILIK U***", "PEMILIK U..."])
    func namaTerpotongTetapBertanda(nama: String) throws {
        let p = try masuk(nama)
        #expect(p.namaTerbaca?.hasSuffix("…") == true)
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        #expect(try Kebiasaan.namaDitanyakan(p, context) == nil)
    }

    /// SE No 58: dua kabar berselang lebih dari 5 menit tidak boleh mengubah Saldo dua kali tanpa peringatan.
    @Test(arguments: [
        "Dana masuk Rp45.000 ke rekening kamu berhasil.",
        // Nama sama di kedua kabar, belum diingat sebagai nama sendiri.
        "Transfer masuk Rp45.000 dari PEMILIK UJI ke rekening kamu berhasil.",
    ])
    func transferPilihanPemilikMenggantikan(isi: String) throws {
        let asal = try KelolaPocket.buat(
            nama: "Mandiri", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Livin' by Mandiri"], context)
        let pertama = try kartu(isi)
        _ = try pilihLaluKonfirmasi(pertama, context)
        let p = try kartu("Transfer Rp45.000 ke PEMILIK UJI berhasil.", app: "Livin' by Mandiri", menit: 10)
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        p.pocket = asal
        p.pocketTujuan = bank
        #expect(try Pencatat.akanDiganti(p, context) != nil)
        _ = try Pencatat.konfirmasi(p, context)
        #expect(Hitung.saldo(asal) == 955_000 && Hitung.saldo(bank) == 1_045_000)
    }

    /// Uang dari orang lain tidak pernah terhapus oleh Transfer yang senominal.
    @Test(arguments: ["BUDI SANTOSO", "BUDI UJI"])
    func uangOrangLainTidakDigantikan(nama: String) throws {
        let asal = try KelolaPocket.buat(
            nama: "Mandiri", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Livin' by Mandiri"], context)
        context.insert(IngatanJenis(sidik: "sendiri:Pemilik Uji", jenis: .transfer))
        _ = try pilihLaluKonfirmasi(try masuk(nama), context)
        let p = try kartu("Transfer Rp45.000 ke PEMILIK UJI berhasil.", app: "Livin' by Mandiri", menit: 360)
        p.pocket = asal
        p.pocketTujuan = bank
        #expect(try Pencatat.akanDiganti(p, context) == nil && Pencatat.mirip(p, context) == nil)
    }

    /// Kabar ulang dari app yang sama dilewati: sisi lainnya yang menyusul tetap diperingatkan.
    @Test func kabarUlangTidakMematikanPeringatanSisiLain() throws {
        let asal = try KelolaPocket.buat(
            nama: "Mandiri", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Livin' by Mandiri"], context)
        context.insert(IngatanJenis(sidik: "sendiri:Pemilik Uji", jenis: .transfer))
        func dariAsal(_ menit: Double) throws -> PerluDicek {
            try kartu("Transfer Rp45.000 ke PEMILIK UJI berhasil.", app: "Livin' by Mandiri", menit: menit)
        }
        let p = try dariAsal(0)
        p.pocket = asal
        p.pocketTujuan = bank
        _ = try pilihLaluKonfirmasi(p, context)
        try Pencatat.lewati(try dariAsal(1), context)
        let q = try masuk("PEMILIK UJI", menit: 11)
        q.pocket = asal
        #expect(try Pencatat.mirip(q, context) != nil)
    }

    /// SE No 58: nama sendiri sudah diingat, lalu kedua bank mengabarkan Transfer yang sama.
    @Test(arguments: [true, false])
    func namaSendiriTidakMencatatDuaKali(keluarDulu: Bool) throws {
        let asal = try KelolaPocket.buat(
            nama: "Mandiri", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Livin' by Mandiri"], context)
        context.insert(IngatanJenis(sidik: "sendiri:Pemilik Uji", jenis: .transfer))
        func dariAsal(_ menit: Double) throws -> PerluDicek {
            try kartu("Transfer Rp45.000 ke PEMILIK UJI berhasil.", app: "Livin' by Mandiri", menit: menit)
        }
        let pertama = try keluarDulu ? dariAsal(0) : masuk("PEMILIK UJI")
        #expect(pertama.jenis == .transfer)
        _ = try keluarDulu ? masuk("PEMILIK UJI", menit: 1) : dariAsal(1)
        let tampil = Pencatat.tampil(try context.fetch(FetchDescriptor<PerluDicek>()))
        let p = try #require(tampil.first)
        #expect(tampil.count == 1 && p.jenis == .transfer && p.pocket === asal && p.pocketTujuan === bank)
        _ = try pilihLaluKonfirmasi(p, context)
        #expect(Hitung.saldo(asal) == 955_000 && Hitung.saldo(bank) == 1_045_000)
    }

    @Test func koreksiHanyaUntukNamaItuDanTidakMembalikArah() throws {
        let p = try masuk("Orang Satu")
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        p.pocket = try KelolaPocket.buat(nama: "Lain Uji", jenis: .bank, saldoAwal: 0, context)
        p.pocketTujuan = bank
        _ = try Pencatat.konfirmasi(p, context)
        #expect(try masuk("Orang Satu", 50_000, menit: 10).jenis == .transfer)
        #expect(try masuk("Orang Dua", 51_000, menit: 20).jenis == .pemasukan)
        // Arah sebaliknya dari nama yang sama tidak ikut.
        #expect(try keluar("Orang Satu", 52_000, menit: 30).jenis == .pengeluaran)
        // Dibalik arahnya: tidak diingat.
        let q = try masuk("Orang Tiga", 53_000, menit: 40)
        try Pencatat.ubahJenis(q, menjadi: .pengeluaran, context)
        _ = try pilihLaluKonfirmasi(q, context)
        #expect(try masuk("Orang Tiga", 54_000, menit: 50).jenis == .pemasukan)
        #expect(try Kebiasaan.diingat(context).map(\.sendiri) == [false])
    }

    @Test func namaSendiriDitanyaSekaliDanCocokUtuh() throws {
        let p = try masuk("Pemilik Uji")
        #expect(try Kebiasaan.namaDitanyakan(p, context) == nil)
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        #expect(try Kebiasaan.namaDitanyakan(p, context) != nil)
        try Kebiasaan.jawabNamaSendiri(p, ya: true, context)
        #expect(try Kebiasaan.namaDitanyakan(p, context) == nil)
        let lagi = try masuk("Pemilik Uji", 60_000, menit: 10)
        #expect(lagi.jenis == .transfer && lagi.pocketTujuan === bank && lagi.pocket == nil)
        let kirim = try keluar("Pemilik Uji", 61_000, menit: 20)
        #expect(kirim.jenis == .transfer && kirim.pocket === bank && kirim.pocketTujuan == nil)
        #expect(try masuk("Pemilik Ujian", 62_000, menit: 30).jenis == .pemasukan)
        #expect(try masuk("Pemilik", 63_000, menit: 40).jenis == .pemasukan)
        // Sekali ini dijadikan Pemasukan (asalnya di luar Renzo): ingatannya tetap.
        try Pencatat.ubahJenis(lagi, menjadi: .pemasukan, context)
        _ = try pilihLaluKonfirmasi(lagi, context)
        #expect(try masuk("Pemilik Uji", 64_000, menit: 50).jenis == .transfer)
        let diingat = try Kebiasaan.diingat(context)
        #expect(diingat.map(\.sendiri) == [true])
        try Kebiasaan.lupakan(diingat[0].id, context)
        #expect(try masuk("Pemilik Uji", 65_000, menit: 60).jenis == .pemasukan)
    }

    @Test(arguments: ["Satu", "A*** U***", "Bank Uji", "Orang Xxxx"])
    func namaYangTidakBisaJadiNamaSendiri(nama: String) throws {
        let p = PerluDicek(
            sumber: .notifikasi, nominal: 1, jenis: .transfer, judul: "Transfer", tanggal: .now, pocket: bank,
            kategori: nil, namaTerbaca: nama)
        p.sidik = Kebiasaan.tandai("uji", masuk: true)
        context.insert(p)
        #expect(try Kebiasaan.namaDitanyakan(p, context) == nil)
    }

    @Test func tidakIkutCadanganDanHilangSaatDipulihkan() throws {
        let p = try masuk("Pemilik Uji")
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        try Kebiasaan.jawabNamaSendiri(p, ya: true, context)
        context.delete(p)
        try context.save()
        let data = try Cadangan.ekspor(context)
        #expect(!String(decoding: data, as: UTF8.self).contains("sendiri:"))
        try PengenalPocket.$suite.withValue(suite) { try Cadangan.impor(data, context) }
        #expect(try Kebiasaan.diingat(context).isEmpty)
    }

    private func catat(
        _ nama: String?, _ nominal: Int, _ kategori: Kategori, _ tanggal: Date = .now
    ) {
        context.insert(
            Transaksi(
                jenis: .pengeluaran, nominal: nominal, judul: "Uji", tanggal: tanggal, pocket: bank,
                kategori: kategori, namaTerbaca: nama))
    }

    private func kategori(_ nama: String) throws -> Kategori {
        let k = try #require(
            try context.fetch(FetchDescriptor<Kategori>()).first {
                $0.nama == nama && $0.induk == nil && $0.jenis == .pengeluaran
            })
        return k.subAktif.first ?? k
    }

    @Test func kategoriPalingSeringSeriYangTerbaru() throws {
        let (a, b) = (try kategori("Belanja"), try kategori("Transport"))
        for (k, hari) in [(a, 3), (a, 2), (b, 1)] { catat("Toko Uji", 1_000, k, .now - Double(hari) * 86_400) }
        #expect(try Pencatat.kategoriDisarankan(nama: "Toko Uji", jenis: .pengeluaran, tebakan: nil, context) === a)
        catat("Toko Uji", 1_000, b)
        #expect(try Pencatat.kategoriDisarankan(nama: "Toko Uji", jenis: .pengeluaran, tebakan: nil, context) === b)
    }

    @Test func lebihBesarSesudahTigaKaliDanLimaKaliLipat() throws {
        let a = try kategori("Belanja")
        let p = PerluDicek(
            sumber: .notifikasi, nominal: 50_000, jenis: .pengeluaran, judul: "Uji", tanggal: .now, pocket: bank,
            kategori: a, namaTerbaca: "Toko Uji")
        context.insert(p)
        catat("Toko Uji", 10_000, a)
        catat("Toko Uji", 10_000, a)
        #expect(try !Kebiasaan.lebihBesar(p, context))
        catat("Toko Uji", 900_000, a)
        #expect(try Kebiasaan.lebihBesar(p, context))
        p.nominal = 49_999
        #expect(try !Kebiasaan.lebihBesar(p, context))
    }

    @Test func tigaKategoriHanyaUntukNamaBaruSesudahLima() throws {
        let (a, b) = (try kategori("Belanja"), try kategori("Transport"))
        let p = PerluDicek(
            sumber: .notifikasi, nominal: 20_000, jenis: .pengeluaran, judul: "Uji", tanggal: .now, pocket: bank,
            kategori: nil)
        context.insert(p)
        for _ in 1...4 { catat(nil, 20_000, b) }
        #expect(try Kebiasaan.kategoriMungkin(p, context).isEmpty)
        catat(nil, 900_000, a, .now - 3 * 86_400 - 43_200)
        #expect(try Kebiasaan.kategoriMungkin(p, context).map(\.nama) == ["Transport", "Belanja"])
        #expect(p.kategori == nil)
        p.namaTerbaca = "Toko Uji"
        catat("Toko Uji", 1, a)
        #expect(try Kebiasaan.kategoriMungkin(p, context).isEmpty)
    }
}
