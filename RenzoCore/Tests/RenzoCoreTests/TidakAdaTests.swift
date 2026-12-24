import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Pocket untuk app dengan beberapa kantong, "Tidak Ada di Renzo", dan "Jangan Dicatat".
@MainActor struct TidakAdaTests {
    let suite = "uji-tidak-ada-\(UUID().uuidString)"
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }

    init() throws { try RenzoStore.isiAwal(context) }

    private func pocket(_ nama: String, _ app: String?, _ jenis: JenisPocket = .bank) throws -> Pocket {
        try KelolaPocket.buat(nama: nama, jenis: jenis, saldoAwal: 1_000_000, aplikasi: app.map { [$0] } ?? [], context)
    }

    private func kirim(_ isi: String, app: String = "Jago", menit: Double = 0) throws -> [Pencatat.HasilCatat] {
        let waktu = tgl(2026, 12, 19) + menit * 60
        let hasil = try #require(Pembaca.baca(judul: "", isi: isi, app: app, diterima: waktu))
        return try Pencatat.catatOtomatis(hasil, judul: "", isi: isi, app: app, context)
    }

    private func popup(_ isi: String, app: String = "Jago", menit: Double = 0) throws -> PerluDicek {
        guard case .butuhKartu(let p) = try kirim(isi, app: app, menit: menit).first else {
            Issue.record("bukan popup")
            throw GalatCatat.nominalKosong
        }
        return p
    }

    private func bayar(_ kantong: String, _ nominal: String = "20.000") -> String {
        "Bayar Rp\(nominal) ke Toko Uji dari \(kantong) berhasil"
    }

    private var menunggu: Int { (try? context.fetchCount(FetchDescriptor<PerluDicek>())) ?? -1 }
    private var tercatat: Int { (try? context.fetchCount(FetchDescriptor<Transaksi>())) ?? -1 }

    @Test(arguments: [("Jago", JenisPocket.bank), ("GoPay", .ewallet)], [1, 4])
    func pengenalDiingatBaruDanTidakAda(app: (String, JenisPocket), jumlah: Int) throws {
        try PengenalPocket.$suite.withValue(suite) {
            let semua = try (0..<jumlah).map { try pocket("Uji \($0)", app.0, app.1) }
            let baru = try popup(bayar("Kantong Jajan"), app: app.0)
            #expect(baru.pocket == nil)
            baru.pocket = semua[0]
            try pilihLaluKonfirmasi(baru, context)
            #expect(try popup(bayar("Kantong Jajan", "30.000"), app: app.0, menit: 60).pocket === semua[0])
            #expect(try popup("Bayar Rp40.000 ke Toko Uji berhasil", app: app.0, menit: 120).pocket === (jumlah == 1 ? semua[0] : nil))
            #expect(try popup(bayar("rekening ****1234", "50.000"), app: app.0, menit: 180).pocket == nil)
        }
    }

    @Test(arguments: [0, 1, 2])
    func namaKantongCocok(jumlah: Int) throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            let cocok = try ["Jago Jajan", "Jajan Kantor"].prefix(jumlah).map { try pocket($0, "Jago") }
            #expect(try popup(bayar("Kantong Jajan")).pocket === (jumlah == 1 ? cocok[0] : nil))
        }
    }

    @Test func dilewatiDiamLaluDitanyaLagiSesudahPocketDitambah() throws {
        try PengenalPocket.$suite.withValue(suite) {
            let utama = try pocket("Jago Utama", "Jago")
            let p = try popup(bayar("Kantong Jajan") + " biaya admin Rp2.500")
            #expect(Pencatat.bolehTidakAda(untuk: p, tujuan: false) && !Pencatat.bolehTidakAda(untuk: p, tujuan: true))
            #expect(try Pencatat.tidakAdaDiRenzo(p, context) == "Kantong Jajan")
            #expect(menunggu == 0 && tercatat == 0 && Hitung.saldo(utama) == 1_000_000)
            #expect(try kirim(bayar("Kantong Jajan", "30.000"), menit: 60).isEmpty && menunggu == 0)

            let jajan = try pocket("Jago Jajan", "Jago")
            #expect(try popup(bayar("Kantong Jajan", "40.000"), menit: 120).pocket === jajan)
        }
    }

    @Test func urungkanMengembalikanKartuDanPengenalnya() throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            let p = try popup(bayar("Kantong Jajan"))
            let id = p.id
            try Pencatat.tidakAdaDiRenzo(p, context)
            try #require(Urungan.terakhir).kembalikan(context)
            let kembali = try #require(try context.fetch(FetchDescriptor<PerluDicek>()).first)
            #expect(kembali.id == id && Pencatat.bolehTidakAda(untuk: kembali, tujuan: false))
            #expect(try kirim(bayar("Kantong Jajan", "30.000"), menit: 60).count == 1)
        }
    }

    @Test func transferKePocketTerdaftarTetapDitanyakan() throws {
        try PengenalPocket.$suite.withValue(suite) {
            let utama = try pocket("Jago Utama", "Jago")
            let tabungan = try pocket("Bank Tabungan", "Livin' by Mandiri")
            let isi = "Transfer Rp20.000 dari Kantong Jajan ke Bank Tabungan berhasil"
            let p = try popup(isi)
            #expect(p.jenis == .transfer && p.pocket == nil && p.pocketTujuan === tabungan)
            let id = p.id
            try Pencatat.tidakAdaDiRenzo(p, context)
            #expect(p.jenis == .pemasukan && p.pocket === tabungan && p.pocketTujuan == nil && tercatat == 0)

            try #require(Urungan.terakhir).kembalikan(context)
            #expect(p.id == id && p.jenis == .transfer && p.pocket == nil && p.pocketTujuan === tabungan)
            try Pencatat.tidakAdaDiRenzo(p, context)
            context.delete(p)

            let lagi = try popup(isi, menit: 60)
            #expect(lagi.jenis == .pemasukan && lagi.pocket === tabungan)
            #expect(Hitung.saldo(utama) == 1_000_000 && Hitung.saldo(tabungan) == 1_000_000)
        }
    }

    @Test func pasanganDenganSisiDilewatiTidakDipasangkan() throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            let tabungan = try pocket("Bank Tabungan", "Livin' by Mandiri")
            try Pencatat.tidakAdaDiRenzo(try popup(bayar("Kantong Jajan", "9.000")), context)
            #expect(try kirim(bayar("Kantong Jajan"), menit: 60).isEmpty)
            let p = try popup("Rp20.000 masuk ke rekening kamu", app: "Livin' by Mandiri", menit: 61)
            #expect(p.jenis == .pemasukan && p.pocket === tabungan && p.gantikan == nil)
        }
    }

    /// "Jangan Dicatat" di popup = `lewati`: hanya yang ini, tidak ada yang diingat.
    @Test func janganDicatatHanyaYangIni() throws {
        try PengenalPocket.$suite.withValue(suite) {
            let utama = try pocket("Jago Utama", "Jago")
            try Pencatat.lewati(try popup(bayar("Kantong Jajan") + " biaya admin Rp2.500"), context)
            #expect(menunggu == 0 && tercatat == 0 && Hitung.saldo(utama) == 1_000_000)
            #expect(try popup(bayar("Kantong Jajan", "30.000"), menit: 60).pocket == nil)
        }
    }

    @Test func janganDicatatPadaPasanganMemunculkanKartuSatunya() throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            _ = try pocket("Bank Tabungan", "Livin' by Mandiri")
            _ = try popup("Transfer Rp20.000 ke PENGUJI UJI berhasil")
            _ = try kirim("Transfer masuk Rp20.000 dari PENGUJI UJI berhasil", app: "Livin' by Mandiri", menit: 1)
            let semua = { try context.fetch(FetchDescriptor<PerluDicek>()) }
            let satu = Pencatat.tampil(try semua())
            #expect(try semua().count == 2 && satu.count == 1 && satu.first?.jenis == .transfer)
            try Pencatat.lewati(satu[0], context)
            #expect(Pencatat.tampil(try semua()).count == 1 && tercatat == 0)
        }
    }

    @Test func dilewatiTidakIkutCadanganDanHilangSaatDipulihkan() throws {
        try PengenalPocket.$suite.withValue(suite) {
            PengenalPocket.lewatkan("•••• 4321", app: "Jago")
            let data = try Cadangan.ekspor(context)
            #expect(!String(decoding: data, as: UTF8.self).contains("•••• 4321"))
            try Cadangan.impor(data, context)
            #expect(!PengenalPocket.dilewatkan("•••• 4321", app: "Jago"))
        }
    }

    @Test func halamanPocketMenyisakanTempatBarisAksi() {
        let halaman = (0..<2).map { DaftarPilihan.halaman(Array(1...5), ke: $0, muat: 4).isi }
        #expect(halaman == [[1, 2, 3], [4, 5]])
        #expect(!DaftarPilihan.halaman(Array(1...4), ke: 0, muat: 4).adaLain)
    }

    @Test func tanpaPengenalTidakDitawarkan() throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            let p = try popup("Bayar Rp20.000 ke Toko Uji berhasil")
            #expect(!Pencatat.bolehTidakAda(untuk: p, tujuan: false))
            #expect(try Pencatat.tidakAdaDiRenzo(p, context) == nil && menunggu == 1)
        }
    }
}
