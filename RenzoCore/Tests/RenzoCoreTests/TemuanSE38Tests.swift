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

    nonisolated private static let ragu = [
        ("Pembayaran Rp20.000 kartu ****9876 berhasil", "•••• 9876"),
        ("Transfer Rp20.000 BCA ****9876 ANI UJI berhasil", "•••• 9876"),
        ("Bayar Rp75.000 di Kantong Ajaib berhasil", "Kantong Ajaib"),
    ]

    /// Yang bisa milik pihak lain: selalu popup, walau ada di daftar "Tidak Ada di Renzo"; tidak diingat.
    @Test(arguments: ragu)
    func no40KalimatRaguSelaluPopup(isi: String, pengenal: String) throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            PengenalPocket.lewatkan(pengenal, app: "Jago")
            // Popup atau Perlu Dicek, tidak pernah dibuang.
            _ = try kirim(isi)
            let p = try #require(try context.fetch(FetchDescriptor<PerluDicek>()).first)
            #expect(Pencatat.pengenalSisi(untuk: p, tujuan: false) == nil)
            #expect(PengenalPocket.daftarDilewati().map(\.pengenal) == [pengenal])
        }
    }

    @Test func no40PengenalRaguYangTersambungDipakai() throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            let jajan = try pocket("Jago Jajan", "Jago")
            PengenalPocket.ingat("•••• 9876", app: "Jago", jajan)
            #expect(try popup("Pembayaran Rp20.000 kartu ****9876 berhasil").pocket === jajan)
        }
    }

    @Test(arguments: [
        "Bayar Rp20.000 dari Kantong Ajaib berhasil", "Bayar Rp20.000 dari rekening BCA ****9876 berhasil",
    ])
    func no40KalimatJelasTetapDilewati(isi: String) throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            PengenalPocket.lewatkan("Kantong Ajaib", app: "Jago")
            PengenalPocket.lewatkan("•••• 9876", app: "Jago")
            #expect(try kirim(isi).isEmpty)
        }
    }

    /// Satu kata yang sama ("UJI") tidak membuat dua orang jadi satu; sapaan dan singkatan bukan pembeda.
    @Test(arguments: [
        ("BUDI UJI", "ANI UJI", false), ("MUHAMMAD CONTOH", "MUHAMMAD KARANGAN", false),
        ("BUDI UJI", "BPK BUDI UJI", true), ("BUDI SANTOSO UJI", "BUDI S UJI", true),
    ])
    func no41SatuKataSama(ke: String, dari: String, dipasangkan: Bool) throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            _ = try pocket("Mandiri Gaji", "Livin' by Mandiri")
            _ = try popup("Transfer Rp100.000 ke \(ke) berhasil")
            let p = try popup("Transfer masuk Rp100.000 dari \(dari) berhasil", app: "Livin' by Mandiri", menit: 4)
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
            #expect(p.jenis == .pemasukan && p.judul == "Pindah dari Kantong Liburan")
        }
    }

    /// Tiga kalimat, dua arah: Kantong Utama dikenal dari nama Pocket, Jajan belum, dan app masih punya Pocket lain.
    @Test(arguments: [
        ("Transfer Rp50.000 dari Kantong Utama ke Kantong Jajan berhasil", true),
        ("Transfer Rp50.000 dari Kantong Jajan ke Kantong Utama berhasil", false),
        ("Rp50.000 masuk ke Kantong Jajan dari Kantong Utama", true),
        ("Rp50.000 masuk ke Kantong Utama dari Kantong Jajan", false),
        ("Kamu memindahkan Rp50.000 dari Kantong Utama ke Kantong Jajan", true),
        ("Kamu memindahkan Rp50.000 dari Kantong Jajan ke Kantong Utama", false),
    ])
    func no39SisiKosong(isi: String, kosongDiKe: Bool) throws {
        try PengenalPocket.$suite.withValue(suite) {
            let utama = try pocket("Jago Utama", "Jago")
            let tabungan = try pocket("Jago Tabungan", "Jago")
            let p = try popup(isi)
            #expect(p.jenis == .transfer)
            #expect((kosongDiKe ? p.pocket : p.pocketTujuan) === utama)
            #expect((kosongDiKe ? p.pocketTujuan : p.pocket) == nil)
            #expect(Pencatat.pengenalSisi(untuk: p, tujuan: kosongDiKe) == "Kantong Jajan")
            #expect(Pencatat.pengenalSisi(untuk: p, tujuan: !kosongDiKe) == nil)
            if kosongDiKe { p.pocketTujuan = tabungan } else { p.pocket = tabungan }
            try Pencatat.konfirmasi(p, context)
            let lagi = try popup(isi.replacingOccurrences(of: "50.000", with: "70.000"), menit: 60)
            #expect(lagi.jenis == .transfer)
            #expect((kosongDiKe ? lagi.pocket : lagi.pocketTujuan) === utama)
            #expect((kosongDiKe ? lagi.pocketTujuan : lagi.pocket) === tabungan)
        }
    }

    @Test(arguments: [false, true])
    func no39SisiKosongTidakAda(kosongDiKe: Bool) throws {
        try PengenalPocket.$suite.withValue(suite) {
            let utama = try pocket("Jago Utama", "Jago")
            _ = try pocket("Jago Tabungan", "Jago")
            let isi =
                kosongDiKe
                ? "Transfer Rp50.000 dari Kantong Utama ke Kantong Jajan berhasil"
                : "Transfer Rp50.000 dari Kantong Jajan ke Kantong Utama berhasil"
            let judul = kosongDiKe ? "Pindah ke Kantong Jajan" : "Pindah dari Kantong Jajan"
            let jenis: JenisTransaksi = kosongDiKe ? .pengeluaran : .pemasukan
            let p = try popup(isi)
            try Pencatat.tidakAdaDiRenzo(p, context)
            #expect(p.jenis == jenis && p.pocket === utama && p.pocketTujuan == nil && p.judul == judul)
            p.kategori = try KelolaKategori.penampung(kosongDiKe ? .pengeluaran : .pemasukan, context)
            try Pencatat.konfirmasi(p, context)
            let lagi = try popup(isi.replacingOccurrences(of: "50.000", with: "70.000"), menit: 60)
            #expect(lagi.jenis == jenis && lagi.pocket === utama && lagi.judul == judul)
        }
    }

    @Test(arguments: [false, true])
    func no43KantongAsalBukanMilikTujuan(kosongDiKe: Bool) throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            _ = try pocket("Jago Dua", "Jago")
            let tunai = try KelolaPocket.buat(nama: "Tunai Uji", jenis: .tunai, saldoAwal: 0, context)
            let p = try popup(
                kosongDiKe
                    ? "Transfer Rp50.000 dari Kantong Utama ke Kantong Jajan berhasil"
                    : "Transfer Rp50.000 dari Kantong Jajan ke Kantong Utama berhasil")
            try Pencatat.tidakAdaDiRenzo(p, context)
            (p.jenis, p.pocketTujuan, p.kategori) = (.transfer, tunai, nil)
            try Pencatat.konfirmasi(p, context)
            #expect(PengenalPocket.daftar(tunai).isEmpty)
        }
    }

    @Test func no42KabarTanpaNamaDanAngka() {
        #expect(
            PengenalPocket.isiKabarDilewati
                == "Transaksi berikutnya dari sumber ini dilewati. Batalkan di More, Aplikasi Notifikasi.")
    }
}
