import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// No 260, PRD §4.11 Kapan dan Arah dari layar: notifikasi bernominal tanpa nama toko atau penerima dipotret, juga
/// yang arahnya belum jelas. Arahnya menjadi Pengeluaran hanya bila halaman hasil cocok dan jelas menyebut uang keluar.
@MainActor @Suite struct NamaLayarArahTests {
    let container: ModelContainer
    let context: ModelContext
    let mandiri = Pocket(nama: "Mandiri", jenis: .bank)
    let jam: String

    init() throws {
        container = try wadahUji()
        context = container.mainContext
        try RenzoStore.isiAwal(context)
        context.insert(mandiri)
        context.insert(AplikasiNotifikasi(namaApp: "Livin' by Mandiri", pocket: mandiri))
        try context.save()
        let k = Calendar.renzo.dateComponents([.day, .month, .year, .hour, .minute], from: .now)
        jam = "\(k.day!)/\(k.month!)/\(k.year!) " + String(format: "%02d:%02d", k.hour!, k.minute!)
    }

    private func catat(_ isi: String) throws -> [Pencatat.HasilCatat] {
        let app = "Livin' by Mandiri"
        let hasil = try #require(Pembaca.baca(judul: "", isi: isi, app: app, diterima: .now.addingTimeInterval(-120)))
        return try Pencatat.catatOtomatis(hasil, judul: "", isi: isi, app: app, context)
    }

    private func halaman(_ judul: String) -> [String] {
        ["Mandiri", judul, "Nominal Rp 45.000", "Penerima", "WARUNG CONTOH", jam]
    }

    private func jumlah() throws -> Int {
        try context.fetchCount(FetchDescriptor<PerluDicek>()) + context.fetchCount(FetchDescriptor<Transaksi>())
    }

    @Test(arguments: [
        ("Pembayaran Rp45.000 berhasil.", true),
        // Tidak menyebut bayar atau transfer ke siapa: arahnya belum jelas.
        ("Transaksi Rp45.000 berhasil.", true),
        ("Transaksi sebesar Rp45.000 telah berhasil diproses.", true),
        ("Pembayaran Rp45.000 ke Kedai Uji berhasil.", false),
        ("Dana masuk Rp45.000.", false),
        ("Biaya admin Rp2.500.", false),
        ("Pembayaran QRIS Rp100.000 berhasil", true),
        ("Transaksi Rp100.000 berhasil", true),
    ])
    func dipotret(isi: String, dipotret: Bool) throws {
        let catatan = try catat(isi)
        let ringkas = catatan.map { satu -> String in
            switch satu {
            case .butuhKartu(let p): "kartu \(p.jenis) pasti=\(!p.belumPasti) nama=\(p.namaTerbaca ?? "-") \(p.judul)"
            case .perluDicek(let p): "dicek \(p.jenis) pasti=\(!p.belumPasti) nama=\(p.namaTerbaca ?? "-") \(p.judul)"
            }
        }
        #expect((try Pencatat.perluLayar(catatan, context) != nil) == dipotret, "\(ringkas)")
    }

    @Test func belumJelasJadiPengeluaranBilaLayarMenyebutBayar() throws {
        let p = try #require(try Pencatat.perluLayar(catat("Transaksi Rp45.000 berhasil."), context))
        #expect(p.belumPasti && !Pencatat.kartuSesudahLayar(p))
        #expect(try Pencatat.lengkapiDariLayar(p, baris: halaman("Pembayaran Berhasil"), context))
        #expect(!p.belumPasti && p.jenis == .pengeluaran && Pencatat.kartuSesudahLayar(p))
        #expect(p.judul == "Bayar Warung Contoh" && p.namaTerbaca == "Warung Contoh")
        #expect(try jumlah() == 1)
    }

    @Test func belumJelasTetapDicekTetapiNamanyaDiisi() throws {
        let p = try #require(try Pencatat.perluLayar(catat("Transaksi Rp45.000 berhasil."), context))
        // Kabar cadangan ditulis sebelum layar dibaca.
        Kabar.perluDicek(p, context)
        // "Transaksi Berhasil" tidak menyebut uang keluar.
        #expect(try Pencatat.lengkapiDariLayar(p, baris: halaman("Transaksi Berhasil"), context))
        #expect(p.belumPasti && !Pencatat.kartuSesudahLayar(p))
        #expect(p.judul == "Warung Contoh" && p.namaTerbaca == "Warung Contoh")
        #expect(Kabar.perluDicek(p, context) == "Warung Contoh · \(Rupiah.teks(45_000))")
        let baris = try context.fetch(FetchDescriptor<Pemberitahuan>()).filter { $0.sasaran == p.id }
        #expect(baris.map(\.isi) == ["Warung Contoh · \(Rupiah.teks(45_000))"])
        #expect(try jumlah() == 1)
    }

    @Test func gagalDipotretTetapDicek() throws {
        let p = try #require(try Pencatat.perluLayar(catat("Transaksi Rp45.000 berhasil."), context))
        #expect(try !Pencatat.lengkapiDariLayar(p, baris: [], context))
        #expect(p.belumPasti && p.namaTerbaca == nil && !Pencatat.kartuSesudahLayar(p))
        #expect(try jumlah() == 1)
    }

    @Test(arguments: [
        (["Pembayaran Berhasil"], true),
        (["Transfer berhasil"], true),
        (["Berhasil dikirim"], true),
        (["Transaksi Berhasil"], false),
        (["Transfer Berhasil", "Dana masuk ke rekeningmu"], false),
        (["Top Up Berhasil"], false),
    ])
    func uangKeluarDiLayar(baris: [String], keluar: Bool) {
        #expect(Pembaca.uangKeluarDiLayar(baris) == keluar)
    }

    /// Bukti iPhone No 260 (data palsu): halaman hasil QR Bayar Livin', nama penerima dua baris dengan kota.
    private var qrisLivin: [(teks: String, kotak: CGRect)] {
        func k(_ y: CGFloat, _ x: CGFloat = 0.05, _ w: CGFloat = 0.4) -> CGRect {
            CGRect(x: x, y: y, width: w, height: 0.02)
        }
        return [
            ("20.37", k(0.97, 0.05, 0.1)), ("QR Bayar", k(0.92)), ("Pembayaran Berhasil!", k(0.80)),
            ("29 Des 2026 • 20:37:07 WIB • No. Ref. 2612290000000000000", k(0.77, 0.05, 0.9)),
            ("Penerima", k(0.72)), ("Warong Contoh Rasa, BKS SL", k(0.69)), ("BEKASI, ID", k(0.665)),
            ("Detail Transaksi", k(0.60)), ("Total Transaksi", k(0.56)), ("Rp 100.000", k(0.56, 0.7, 0.25)),
            ("Sumber Dana", k(0.52)), ("NAMA PEMILIK PALSU", k(0.49)), ("Bank Mandiri - ••••••••••1234", k(0.465, 0.05, 0.6)),
            ("No. Referensi QRIS", k(0.42)), ("612600000000", k(0.42, 0.7, 0.25)),
            ("Pengakuisisi", k(0.39)), ("GoPay", k(0.39, 0.7, 0.25)),
            ("Merchant PAN", k(0.36)), ("9360000000000000000", k(0.36, 0.6, 0.35)),
            ("Customer PAN", k(0.33)), ("9360000000000000000", k(0.33, 0.6, 0.35)),
            ("Terminal ID", k(0.30)), ("A02", k(0.30, 0.8, 0.1)),
            ("Bagikan Resi", k(0.1)), ("Download", k(0.1, 0.6, 0.3)),
        ]
    }

    @Test(arguments: ["Pembayaran QRIS Rp100.000 berhasil", "Transaksi Rp100.000 berhasil"])
    func qrisLivinNamaPenerimaTanpaKota(isi: String) throws {
        let letak = PembacaGambar.susunBerletak(qrisLivin)
        let baris = letak.map(\.teks)
        let tertutup = PembacaGambar.tertutup(letak, ukuran: .biasa)
        #expect(
            Pembaca.namaDariLayar(baris: baris, nominal: 100_000, tertutup: tertutup) == "Warong Contoh Rasa, BKS SL",
            "\(baris)")
        // Notifikasi Livin' tanpa nama toko: tetap dipotret dan dilengkapi.
        let catatan = try catat(isi)
        let p = try #require(try Pencatat.perluLayar(catatan, context), "\(catatan.count) hasil")
        if !p.belumPasti {
            // Bentuk di popup bukti iPhone: "Bayar Lainnya", Kategori kosong.
            p.kategori = nil
            p.judul = "Bayar Lainnya"
            #expect(try Pencatat.perluLayar([.butuhKartu(p)], context) === p)
        }
        #expect(try Pencatat.lengkapiDariLayar(p, baris: baris, tertutup: tertutup, context))
        #expect(p.namaTerbaca == "Warong Contoh Rasa, BKS SL")
        // "Pembayaran Berhasil!" di halaman hasil: popup biasa.
        #expect(!p.belumPasti && p.jenis == .pengeluaran && Pencatat.kartuSesudahLayar(p))
        #expect(try jumlah() == 1)
    }
}
