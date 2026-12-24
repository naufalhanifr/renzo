import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// SE No 38–42.
@MainActor struct TemuanSE38Tests {
    let suite = "uji-se38-\(UUID().uuidString)"
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }

    init() throws { try RenzoStore.isiAwal(context) }

    private func pocket(_ nama: String, _ app: String) throws -> Pocket {
        try KelolaPocket.buat(nama: nama, jenis: .bank, saldoAwal: 1_000_000, aplikasi: [app], context)
    }

    private func kirim(_ isi: String, app: String = "Jago", menit: Double = 0) throws -> [Pencatat.HasilCatat] {
        let waktu = tgl(2026, 12, 19) + menit * 60
        guard let hasil = Pembaca.baca(judul: "", isi: isi, app: app, diterima: waktu) else { return [] }
        return try Pencatat.catatOtomatis(hasil, judul: "", isi: isi, app: app, context)
    }

    private func popup(_ isi: String, app: String = "Jago", menit: Double = 0) throws -> PerluDicek {
        guard case .butuhKartu(let p) = try kirim(isi, app: app, menit: menit).first else {
            Issue.record("bukan popup: \(isi)")
            throw GalatCatat.nominalKosong
        }
        return p
    }

    private let pindah = "Transfer Rp50.000 dari Kantong Utama ke Kantong Jajan berhasil"

    @Test func no38DaftarDilewatiDanCatatLagi() throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            let p = try popup("Bayar Rp20.000 ke Toko Uji dari Kantong Jajan berhasil")
            #expect(Pencatat.pengenalSisi(untuk: p, tujuan: false) == "Kantong Jajan")
            try Pencatat.tidakAdaDiRenzo(p, context)
            #expect(PengenalPocket.daftarDilewati().map { "\($0.app) \($0.pengenal)" } == ["Jago Kantong Jajan"])
            PengenalPocket.catatLagi("Kantong Jajan", app: "Jago")
            #expect(PengenalPocket.daftarDilewati().isEmpty)
            #expect(try popup("Bayar Rp30.000 ke Toko Uji dari Kantong Jajan berhasil", menit: 60).pocket == nil)
        }
    }

    @Test func no39DuaKantongTerdaftar() throws {
        try PengenalPocket.$suite.withValue(suite) {
            let utama = try pocket("Jago Utama", "Jago")
            let jajan = try pocket("Jago Jajan", "Jago")
            let p = try popup(pindah)
            #expect(p.jenis == .transfer && p.pocket === utama && p.pocketTujuan === jajan)
        }
    }

    @Test(arguments: [false, true])
    func no39SatuTerdaftar(dilewati: Bool) throws {
        try PengenalPocket.$suite.withValue(suite) {
            let utama = try pocket("Jago Utama", "Jago")
            if dilewati { PengenalPocket.lewatkan("Kantong Liburan", app: "Jago") }
            let keluar = try popup("Transfer Rp50.000 dari Kantong Utama ke Kantong Liburan berhasil")
            #expect(keluar.jenis == .pengeluaran && keluar.pocket === utama && keluar.pocketTujuan == nil)
            let masuk = try popup("Rp60.000 masuk ke Kantong Utama dari Kantong Liburan", menit: 60)
            #expect(masuk.jenis == .pemasukan && masuk.pocket === utama && masuk.pocketTujuan == nil)
        }
    }

    @Test func no39DuaDilewatiDanDuaTidakDikenal() throws {
        try PengenalPocket.$suite.withValue(suite) {
            let tabung = try pocket("Simpanan A", "Jago")
            let belanja = try pocket("Simpanan B", "Jago")
            let p = try popup(pindah)
            #expect(p.jenis == .transfer && p.pocket == nil && p.pocketTujuan == nil)
            // Dipilih sekali: dua nama kantongnya diingat.
            (p.pocket, p.pocketTujuan) = (tabung, belanja)
            try Pencatat.konfirmasi(p, context)
            let lagi = try popup("Transfer Rp70.000 dari Kantong Utama ke Kantong Jajan berhasil", menit: 60)
            #expect(lagi.jenis == .transfer && lagi.pocket === tabung && lagi.pocketTujuan === belanja)

            PengenalPocket.lewatkan("Kantong Darurat", app: "Jago")
            PengenalPocket.lewatkan("Kantong Liburan", app: "Jago")
            #expect(try kirim("Transfer Rp50.000 dari Kantong Darurat ke Kantong Liburan berhasil", menit: 120).isEmpty)
        }
    }

    @Test(arguments: [
        "Pembayaran VA ****9876 Rp20.000 berhasil", "Pembayaran virtual account BCA ****9876 Rp20.000 berhasil",
        "Pembayaran PLN ****9876 Rp20.000 berhasil", "Bayar Rp20.000 nomor pelanggan ****9876 berhasil",
        "Token Rp20.000 untuk nomor meter ****9876 berhasil dibayar",
        "Transfer Rp20.000 \"ke Kantong Liburan\" - ANI UJI berhasil",
        "Transfer masuk Rp20.000 “dari rekening ****9876” berhasil",
    ])
    func no40BukanPengenal(isi: String) throws {
        let hasil = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(hasil.pengenal == nil && hasil.pengenalLawan == nil)
    }

    @Test func no40RekeningSendiriTetapDikenal() throws {
        let isi = "Bayar PLN Rp20.000 dari rekening ****1234 berhasil"
        #expect(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now)?.pengenal == "•••• 1234")
    }

    @Test(arguments: [("ANI CONTOH", false), ("BUD UJI", true)])
    func no41NamaBerbedaTidakDipasangkan(pengirim: String, dipasangkan: Bool) throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            _ = try pocket("Mandiri Gaji", "Livin' by Mandiri")
            _ = try popup("Transfer Rp100.000 ke BUDI UJI berhasil")
            let p = try popup("Transfer masuk Rp100.000 dari \(pengirim) berhasil", app: "Livin' by Mandiri", menit: 4)
            #expect((p.jenis == .transfer) == dipasangkan)
        }
    }

    /// Nama yang menyebut bank atau Pocket seberang: tetap satu Transfer.
    @Test func no41NamaBankSeberangTetapDipasangkan() throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            _ = try pocket("Mandiri Uji", "Livin' by Mandiri")
            _ = try popup("Transfer Rp100.000 ke Mandiri Uji berhasil")
            let p = try popup("Transfer masuk Rp100.000 dari Jago Utama berhasil", app: "Livin' by Mandiri", menit: 4)
            #expect(Pencatat.tampil(try context.fetch(FetchDescriptor<PerluDicek>())).map(\.id) == [p.id])
        }
    }

    @Test func no39JudulBukanNamaKantong() throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            let p = try popup("Kamu memindahkan Rp50.000 dari Kantong Liburan ke Kantong Utama")
            #expect(p.jenis == .pemasukan && p.judul == "Pemasukan")
        }
    }

    @Test func no42KabarTanpaNamaDanAngka() {
        #expect(
            PengenalPocket.isiKabarDilewati
                == "Transaksi berikutnya dari sumber ini dilewati. Batalkan di More, Aplikasi Notifikasi.")
    }
}
