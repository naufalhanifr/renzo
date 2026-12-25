import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@Test(arguments: [
    (["Pembayaran Berhasil", "Rp 45.000", "Penerima", "WARUNG CONTOH"], "Warung Contoh"),
    (["Transaksi berhasil", "Total Rp45.000", "Merchant: Kedai Uji", "Merchant PAN 936000000000"], "Kedai Uji"),
    // Banner bank atau popup Renzo di atas layar lain: bukan bukti cocok, dan teksnya bukan nama.
    (["Bank Uji", "Pembayaran Rp45.000 berhasil", "Ani", "besok jadi ke rumah?"], nil),
    (["Bayar Makan", "Rp45.000", "Konfirmasi", "Nanti"], nil),
    (["Pembayaran Rp45.000 berhasil", "Penerima", "WARUNG CONTOH"], nil),
    // Nominal lain, gagal, atau dua nama.
    (["Rp 46.000", "Penerima", "Warung Contoh"], nil),
    (["Pembayaran gagal", "Rp 45.000", "Penerima", "Warung Contoh"], nil),
    (["Rp 45.000", "Penerima Warung Contoh", "Merchant Kedai Uji"], nil),
] as [([String], String?)])
func namaDariLayar(baris: [String], nama: String?) {
    #expect(Pembaca.namaDariLayar(baris: baris, nominal: 45_000) == nama)
}

@MainActor @Suite struct NamaLayarTests {
    let container: ModelContainer
    let context: ModelContext
    let mandiri = Pocket(nama: "Mandiri", jenis: .bank)
    let halaman = ["Mandiri", "Pembayaran Berhasil", "Nominal Rp 45.000", "Penerima", "WARUNG CONTOH", "Biaya admin Rp 2.500"]

    init() throws {
        container = try wadahUji()
        context = container.mainContext
        try RenzoStore.isiAwal(context)
        context.insert(mandiri)
        context.insert(AplikasiNotifikasi(namaApp: "Livin' by Mandiri", pocket: mandiri))
        try context.save()
    }

    private func catat(_ isi: String = "Pembayaran Rp45.000 berhasil.", menit: Double = 0) throws -> [Pencatat.HasilCatat] {
        let app = "Livin' by Mandiri"
        let hasil = try #require(
            Pembaca.baca(judul: "", isi: isi, app: app, diterima: .now.addingTimeInterval(menit * 60 - 120)))
        return try Pencatat.catatOtomatis(hasil, judul: "", isi: isi, app: app, context)
    }

    private func jumlah() throws -> Int {
        try context.fetchCount(FetchDescriptor<PerluDicek>()) + context.fetchCount(FetchDescriptor<Transaksi>())
    }

    @Test func dipotretHanyaPengeluaranTanpaNama() throws {
        #expect(try Pencatat.perluLayar(catat(), context) != nil)
        #expect(try Pencatat.perluLayar(catat("Pembayaran Rp45.000 ke Kedai Uji berhasil.", menit: 10), context) == nil)
        #expect(try Pencatat.perluLayar(catat("Dana masuk Rp45.000.", menit: 20), context) == nil)
        #expect(try Pencatat.perluLayar(catat("Biaya admin Rp2.500.", menit: 30), context) == nil)
    }

    @Test func hanyaNamaYangDipakai() throws {
        let p = try #require(try Pencatat.perluLayar(catat(), context))
        let (tanggal, pocket) = (p.tanggal, p.pocket)
        #expect(try Pencatat.lengkapiDariLayar(p, baris: halaman, context))
        #expect(p.judul == "Bayar Warung Contoh" && p.namaTerbaca == "Warung Contoh")
        #expect(p.nominal == 45_000 && p.jenis == .pengeluaran && p.tanggal == tanggal && p.pocket === pocket)
        #expect(try jumlah() == 1)
    }

    @Test func duaNominalSamaTidakDitebak() throws {
        let a = try #require(try Pencatat.perluLayar(catat(), context))
        _ = try catat("Pembayaran Rp45.000 sukses.", menit: 1)
        #expect(try !Pencatat.lengkapiDariLayar(a, baris: halaman, context))
        #expect(a.namaTerbaca == nil)
    }

    @Test(arguments: [false, true])
    func screenshotManualMelengkapi(sudahTercatat: Bool) throws {
        try NamaLayarTerpakai.$suite.withValue(UUID().uuidString) {
            let p = try #require(try Pencatat.perluLayar(catat(), context))
            p.kategori = try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context)
            if sudahTercatat { try Pencatat.konfirmasi(p, context) }
            let hasil = try #require(Pembaca.baca(baris: halaman, diterima: .now))
            let pertama = try Pencatat.lengkapiDariGambar(hasil, baris: halaman, context)
            switch pertama {
            case .menunggu(let q): #expect(!sudahTercatat && q.judul == "Bayar Warung Contoh")
            case .tercatat(let t): #expect(sudahTercatat && t.judul == "Bayar Warung Contoh")
            default: Issue.record("tidak dilengkapi")
            }
            #expect(try Pencatat.lengkapiDariGambar(hasil, baris: halaman, context) != nil)
            #expect(try jumlah() == 1)
        }
    }

    /// Satu app dengan dua Pocket: gambar menyebut app-nya, bukan nama Pocket.
    @Test(arguments: [false, true])
    func appDuaPocketTetapDilengkapi(sudahTercatat: Bool) throws {
        try NamaLayarTerpakai.$suite.withValue(UUID().uuidString) {
            mandiri.nama = "Mandiri Harian"
            let jajan = Pocket(nama: "Mandiri Jajan", jenis: .bank)
            context.insert(jajan)
            context.insert(AplikasiNotifikasi(namaApp: "Livin' by Mandiri\u{1F}\(jajan.id)", pocket: jajan))
            try context.save()
            _ = try catat("Dana Rp 45.000,00 didebit dari rek. ****1234.")
            let p = try #require(try context.fetch(FetchDescriptor<PerluDicek>()).first)
            if sudahTercatat {
                p.pocket = mandiri
                p.kategori = try Pencatat.kategoriDisarankan(
                    nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context)
                try Pencatat.konfirmasi(p, context)
            }
            let hasil = try #require(Pembaca.baca(baris: halaman, diterima: .now))
            #expect(try Pencatat.lengkapiDariGambar(hasil, baris: halaman, context) != nil)
            #expect(try jumlah() == 1)
        }
    }

    private let qris = ["Pembayaran QRIS Berhasil", "Nominal Rp 45.000", "Sumber Dana", "Penerima", "WARUNG CONTOH"]

    private func bagikan(_ baris: [String]) throws -> Pencatat.NamaLengkap? {
        let hasil = try #require(Pembaca.baca(baris: baris, diterima: .now))
        return try NamaLayarTerpakai.$suite.withValue(UUID().uuidString) {
            try Pencatat.lengkapiDariGambar(hasil, baris: baris, context)
        }
    }

    @Test func halamanTanpaNamaBankSatuCalon() throws {
        _ = try catat()
        #expect(try bagikan(qris + ["12 Jan 2001 10:00"]) == nil)
        #expect(try bagikan(qris + ["Jago"]) == nil)
        context.insert(AplikasiNotifikasi(namaApp: "Jago", pocket: Pocket(nama: "Kantong", jenis: .bank)))
        #expect(try bagikan(qris + ["Jago"]) == nil)
        #expect(try bagikan(qris) != nil)
    }

    @Test func halamanTanpaNamaBankDuaCalon() throws {
        _ = try catat()
        _ = try catat("Pembayaran Rp45.000 sukses.", menit: 1)
        #expect(try bagikan(qris) == nil)
    }

    @Test func kirimanKeOrangJadiTransferKe() throws {
        let p = try #require(try Pencatat.perluLayar(catat(), context))
        let transfer = ["Transfer Berhasil", "Nominal Rp 45.000", "Penerima", "BUDI CONTOH", "Biaya transfer Rp 2.500"]
        #expect(try Pencatat.lengkapiDariLayar(p, baris: transfer, context))
        #expect(p.judul == "Transfer ke Budi Contoh" && p.jenis == .pengeluaran)
    }

    @Test func judulYangDieditTidakDiganti() throws {
        let p = try #require(try Pencatat.perluLayar(catat(), context))
        p.kategori = try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context)
        let t = try Pencatat.konfirmasi(p, context)
        t.judul = "Makan siang tim"
        try context.save()
        let hasil = try #require(Pembaca.baca(baris: halaman, diterima: .now))
        #expect(try Pencatat.lengkapiDariGambar(hasil, baris: halaman, context) == nil)
        #expect(t.judul == "Makan siang tim")
    }
}

extension NamaLayarTests {
    @Test func namaDiketikTidakDitimpa() throws {
        try NamaDiketik.$suite.withValue(UUID().uuidString) {
            let p = try #require(try Pencatat.perluLayar(catat(), context))
            #expect(try !Pencatat.ketikNama("   ", untuk: p, context))
            #expect(try !Pencatat.ketikNama(p.judul, untuk: p, context))
            #expect(try Pencatat.ketikNama("  kopi tim  ", untuk: p, context))
            #expect(p.judul == "Kopi Tim" && p.namaTerbaca == nil)
            #expect(try !Pencatat.lengkapiDariLayar(p, baris: halaman, context))
            let kategori = try #require(
                try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context))
            try Pencatat.pilihKategori(kategori, untuk: p, context)
            try Pencatat.ubahJenis(p, menjadi: .pemasukan, context)
            try Pencatat.ubahJenis(p, menjadi: .pengeluaran, context)
            p.kategori = kategori
            #expect(try Pencatat.konfirmasi(p, context).judul == "Kopi Tim")
        }
    }

    @Test func namaDiketikDibatasi() throws {
        try NamaDiketik.$suite.withValue(UUID().uuidString) {
            let p = try #require(try Pencatat.perluLayar(catat(), context))
            try Pencatat.ketikNama(String(repeating: "a", count: 300), untuk: p, context)
            #expect(p.judul.count == 100)
        }
    }

    @Test func namaDiketikDiMirip() throws {
        try NamaDiketik.$suite.withValue(UUID().uuidString) {
            let pertama = try #require(try Pencatat.perluLayar(catat(), context))
            let kategori = try #require(
                try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context))
            pertama.kategori = kategori
            try Pencatat.konfirmasi(pertama, context)
            let p = try #require(try Pencatat.perluLayar(catat(menit: 1), context))
            p.kategori = kategori
            #expect(try Pencatat.mirip(p, context) != nil)
            let sebelum = try jumlah()
            #expect(try Pencatat.ketikNama("kopi tim", untuk: p, context))
            // Tetap Mirip dan belum mencatat apa pun; "Beda, simpan" memakai nama yang diketik.
            #expect(try Pencatat.mirip(p, context) != nil)
            #expect(try jumlah() == sebelum)
            #expect(try Pencatat.konfirmasiGabung(p, context).0.judul == "Kopi Tim")
        }
    }
}
