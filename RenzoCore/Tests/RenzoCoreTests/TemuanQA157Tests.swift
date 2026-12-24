import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// QA No 157, transfer keluar tanpa tujuan, dan pasangan yang diawali uang masuk.
@MainActor struct TemuanQA157Tests {
    let suite = "uji-qa157-\(UUID().uuidString)"
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }

    init() throws { try RenzoStore.isiAwal(context) }

    private func pocket(_ nama: String, _ app: String) throws -> Pocket {
        try KelolaPocket.buat(nama: nama, jenis: .bank, saldoAwal: 1_000_000, aplikasi: [app], context)
    }

    private func popup(_ isi: String, app: String, menit: Double = 0) throws -> PerluDicek {
        let waktu = tgl(2026, 12, 19) + menit * 60
        let hasil = try #require(Pembaca.baca(judul: "", isi: isi, app: app, diterima: waktu))
        guard case .butuhKartu(let p) = try Pencatat.catatOtomatis(hasil, judul: "", isi: isi, app: app, context).first
        else {
            Issue.record("bukan popup: \(isi)")
            throw GalatCatat.nominalKosong
        }
        return p
    }

    private let keluar = "Transfer Rp110.000 ke ANI UJI berhasil"
    private let masuk = "Dana Rp110.000 masuk ke rekening ****1234"

    @Test(arguments: [false, true])
    func no157YangDigantikanBukanMirip(adaYangLain: Bool) throws {
        try PengenalPocket.$suite.withValue(suite) {
            let jago = try pocket("Jago Utama", "Jago")
            let mandiri = try pocket("Mandiri Gaji", "Livin' by Mandiri")
            let lama = try popup(keluar, app: "Jago")
            lama.kategori = try KelolaKategori.penampung(.pengeluaran, context)
            try Pencatat.konfirmasi(lama, context)
            if adaYangLain {
                context.insert(Transaksi(jenis: .pengeluaran, nominal: 110_000, judul: "Lain", tanggal: lama.tanggal, pocket: jago))
                try context.save()
            }
            let p = try popup(masuk, app: "Livin' by Mandiri", menit: 1)
            #expect(p.jenis == .transfer && p.pocket === jago && p.pocketTujuan == nil)
            #expect((try Pencatat.mirip(p, context)?.judul) == (adaYangLain ? "Lain" : nil))
            p.pocketTujuan = mandiri
            #expect((try Pencatat.mirip(p, context)?.judul) == (adaYangLain ? "Lain" : nil))
            try Pencatat.konfirmasi(p, context)
            #expect(try context.fetchCount(FetchDescriptor<Transaksi>()) == (adaYangLain ? 2 : 1))
        }
    }

    @Test func no157UrutanSebaliknya() throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            let mandiri = try pocket("Mandiri Gaji", "Livin' by Mandiri")
            let lama = try popup(masuk, app: "Livin' by Mandiri")
            lama.pocket = mandiri
            lama.kategori = try KelolaKategori.penampung(.pemasukan, context)
            try Pencatat.konfirmasi(lama, context)
            let p = try popup(keluar, app: "Jago", menit: 1)
            #expect(try Pencatat.mirip(p, context) == nil)
            p.pocketTujuan = mandiri
            try Pencatat.konfirmasi(p, context)
            #expect(try context.fetchCount(FetchDescriptor<Transaksi>()) == 1)
        }
    }

    @Test(arguments: [
        "Transfer Rp110.000 dari Kantong Utama berhasil.",
        "Transfer Rp110.000 dari rek. ****1234 ke ANI CONTOH berhasil.", "Rekening ****1234 telah didebet Rp110.000.",
    ])
    func transferKeluarTanpaTujuan(isi: String) throws {
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(h.pasti && h.jenis == .pengeluaran && !h.masuk)
    }

    @Test(arguments: [
        "Transfer Rp110.000 berhasil.", "Transaksi Rp110.000 berhasil.", "Transfer Rp110.000 dari rek. ****1234 berhasil.",
        "Transfer Rp110.000 dari rekening ****1234 berhasil.", "Transfer berhasil Rp110.000 dari rek. ****1234.",
    ])
    func tanpaArahTetapRagu(isi: String) throws {
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(!h.pasti)
    }

    @Test(arguments: [
        "Transfer dari ANI UJI Rp110.000 masuk ke Kantong Utama", "Transfer Rp110.000 dari ANI UJI berhasil",
        "Kamu menerima transfer Rp110.000 dari rek. ****1234", "Kamu menerima transfer Rp110.000 dari Kantong Jajan",
        "Transfer masuk Rp110.000 dari rek. ****1234 berhasil",
    ])
    func uangMasukBukanPengeluaran(isi: String) {
        let h = Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now)
        #expect(!(h?.pasti == true && h?.jenis == .pengeluaran))
    }

    @Test(arguments: [
        "Transfer dari rek. ****9999 sebesar Rp110.000 telah diterima.",
        "Transfer Rp110.000 dari rek. ****9999 (ANI CONTOH).",
        "Ada transfer Rp110.000 dari rek. ****9999 ANI CONTOH ke rekeningmu.",
        "Transfer dari ANI CONTOH Rp110.000 berhasil masuk ke Kantong Utama.",
        "Transfer Rp110.000 dari rek. ****9999 ke rekening Anda berhasil.",
        "Transfer of Rp110.000 from ****9999 received.", "Transfer Rp110.000 from ****9999 to your account.",
    ])
    func uangMasuk(isi: String) throws {
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(h.pasti && h.jenis == .pemasukan && h.masuk)
    }

    @Test(arguments: [
        "Transfer Rp110.000 dari ANI CONTOH ke rekeningmu berhasil.", "ANI CONTOH mentransfer Rp110.000 ke rekeningmu.",
        "ANI CONTOH transferred Rp110.000 to your account.", "Rp110.000 transfer from ANI CONTOH to your account.",
        "Transfer Rp110.000 dari ANI CONTOH ke rekening Anda.", "Ada uang Rp110.000 dari ANI CONTOH ke rekening kamu.",
        "Transfer Rp110.000 ke rekening Anda ****1234 dari ANI CONTOH.",
    ])
    func keRekeningPemilikDariOrangLain(isi: String) throws {
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(h.pasti && h.jenis == .pemasukan && h.masuk)
    }

    @Test(arguments: [
        "You transferred Rp110.000 from your account to BUDI CONTOH.",
        "Transfer Rp110.000 dari rekening Anda ke rekening kamu berhasil.",
    ])
    func dariRekeningPemilik(isi: String) throws {
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(h.pasti && h.jenis == .pengeluaran && !h.masuk)
    }

    @Test(arguments: [
        "Transfer Rp110.000 ke rekeningmu.", "Transfer Rp110.000 to your account.",
        "Transfer Rp110.000 ke rekening Anda berhasil.",
    ])
    func keRekeningPemilikTanpaPengirim(isi: String) throws {
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(!(h.pasti && h.jenis == .pengeluaran))
    }

    @Test func pasanganDiawaliUangMasuk() throws {
        try PengenalPocket.$suite.withValue(suite) {
            let jago = try pocket("Jago Utama", "Jago")
            _ = try pocket("Mandiri Gaji", "Livin' by Mandiri")
            _ = try popup(masuk, app: "Livin' by Mandiri")
            let p = try popup(keluar, app: "Jago", menit: 1)
            #expect(p.jenis == .transfer && p.pocket === jago && p.pocketTujuan == nil)
            #expect(Pencatat.pengenalSisi(untuk: p, tujuan: true) == "•••• 1234")
            #expect(Pencatat.pengenalSisi(untuk: p, tujuan: false) == nil)
            #expect(!Pencatat.bolehTidakAda(untuk: p, tujuan: true))
        }
    }
}
