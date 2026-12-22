import Foundation
import RenzoCore
import SwiftData
import Testing

@MainActor struct PencatatTests {
    let context: ModelContext
    let gopay: Pocket
    let mandiri: Pocket
    let jam = tgl(2026, 12, 19, 12, 30)

    init() throws {
        context = ModelContext(try RenzoStore.container(inMemory: true))
        try RenzoStore.isiAwal(context)
        gopay = Pocket(nama: "GoPay", jenis: .ewallet, saldoAwal: 500_000)
        mandiri = Pocket(nama: "Mandiri", jenis: .bank, saldoAwal: 1_000_000, urutan: 1)
        let tunai = Pocket(nama: "Tunai", jenis: .tunai, urutan: 2)
        for p in [gopay, mandiri, tunai] { context.insert(p) }
        for (app, p) in [("GoPay", gopay), ("Gojek", gopay), ("Livin' by Mandiri", mandiri)] {
            context.insert(AplikasiNotifikasi(namaApp: app, pocket: p))
        }
        try context.save()
    }

    func terima(_ isi: String, judul: String = "Transaksi berhasil", app: String = "GoPay", menit: Double = 0) throws
        -> PerluDicek?
    {
        let hasil = try #require(Pembaca.baca(judul: judul, isi: isi, app: app, diterima: jam + menit * 60))
        return try Pencatat.simpanKePerluDicek(hasil, app: app, context)
    }
    func semua<T: PersistentModel>(_ tipe: T.Type) throws -> [T] { try context.fetch(FetchDescriptor<T>()) }

    @Test func notifikasiSampaiTransaksi() throws {
        let p = try #require(try terima("Rp1.000 udah dikirim ke BNI RATNA KARANGAN.", judul: "Transfer berhasil"))
        #expect(try semua(Transaksi.self).isEmpty)
        #expect(Hitung.saldo(gopay) == 500_000)
        #expect(p.kategori?.nama == "Lainnya")
        let id = p.id

        let t = try Pencatat.konfirmasi(p, context)
        #expect(t.id == id)
        #expect(t.judul == "Transfer ke Ratna Karangan")
        #expect(t.jenis == .pengeluaran && t.nominal == 1_000 && t.pocket === gopay && t.tanggal == jam)
        #expect(t.sumber == .notifikasi)
        #expect(try semua(PerluDicek.self).isEmpty)
        #expect(Hitung.saldo(gopay) == 499_000)
    }

    @Test func appTidakDicentangDiabaikan() throws {
        #expect(try terima("Rp45.000 ke Warung Sederhana.", app: "OVO") == nil)
        #expect(try terima("Rp45.000 ke Warung Sederhana.", app: "") == nil)
        #expect(try semua(PerluDicek.self).isEmpty)
    }

    @Test(arguments: ["gopay", "Livin'", "Livin\u{2019} by Mandiri"])
    func namaAppDicocokkanLonggar(app: String) throws {
        #expect(try terima("Rp45.000 ke Warung Sederhana.", app: app) != nil)
    }

    /// `isiAwal` saja, seperti Intent yang jalan sebelum pembukaan selesai.
    @Test func belumAdaPocketDiabaikan() throws {
        let kosong = ModelContext(try RenzoStore.container(inMemory: true))
        try RenzoStore.isiAwal(kosong)
        let hasil = try #require(
            Pembaca.baca(judul: "Transfer berhasil", isi: "Rp1.000 udah dikirim ke BNI RATNA KARANGAN.", app: "GoPay", diterima: jam))
        #expect(try Pencatat.simpanKePerluDicek(hasil, app: "GoPay", kosong) == nil)
        #expect(try kosong.fetchCount(FetchDescriptor<PerluDicek>()) == 0)
    }

    @Test func shopeeBukanShopeePay() throws {
        context.insert(AplikasiNotifikasi(namaApp: "ShopeePay", pocket: gopay))
        #expect(try terima("Bayar Rp45.000 ke Warung Sederhana.", app: "Shopee") == nil)
    }

    @Test func kategoriDisarankanDariTransaksiTerakhir() throws {
        let p = try #require(try terima("Rp45.000 ke Warung Sederhana."))
        #expect(p.kategori?.nama == "Makan")
        p.kategori = try semua(Kategori.self).first { $0.nama == "Belanja" }
        try Pencatat.konfirmasi(p, context)
        #expect(try terima("Rp60.000 ke WARUNG SEDERHANA.", menit: 60)?.kategori?.nama == "Belanja")
    }

    @Test func judulTanpaNamaMemakaiKategori() throws {
        #expect(try terima("Pembayaran Rp45.000 berhasil.")?.judul == "Bayar lainnya")
    }

    @Test(arguments: [(10.0, true), (10.1, false), (-10.0, true)])
    func miripDalamSepuluhMenit(menit: Double, mirip: Bool) throws {
        let a = try Pencatat.konfirmasi(#require(try terima("Rp45.000 ke Warung Sederhana.")), context)
        let b = try #require(try terima("Rp45.000 ke Toko Karangan.", app: "Gojek", menit: menit))
        #expect(try Pencatat.mirip(b, context)?.id == (mirip ? a.id : nil))
        // Tidak pernah dibuang otomatis.
        #expect(try semua(PerluDicek.self).count == 1)
    }

    @Test func tidakMiripBilaNominalAtauPocketBeda() throws {
        try Pencatat.konfirmasi(#require(try terima("Rp45.000 ke Warung Sederhana.")), context)
        #expect(try Pencatat.mirip(#require(try terima("Rp45.001 ke Warung Sederhana.")), context) == nil)
        let bank = try #require(try terima("Rp45.000 ke Warung Sederhana.", app: "Livin' by Mandiri"))
        #expect(try Pencatat.mirip(bank, context) == nil)
    }

    @Test func samaLewatiMenghapusPerluDicek() throws {
        try Pencatat.konfirmasi(#require(try terima("Rp45.000 ke Warung Sederhana.")), context)
        try Pencatat.lewati(#require(try terima("Rp45.000 ke Warung Sederhana.")), context)
        #expect(try semua(Transaksi.self).count == 1)
        #expect(try semua(PerluDicek.self).isEmpty)
    }

    @Test func topUpJadiTransferDanPasangannyaDibuangSekali() throws {
        let p = try #require(try terima("Top up GoPay sebesar Rp100.000 berhasil.", app: "Livin' by Mandiri"))
        #expect(p.jenis == .transfer && p.pocket === mandiri && p.pocketTujuan === gopay && p.kategori == nil)
        #expect(p.judul == "Mandiri ke GoPay")
        let t = try Pencatat.konfirmasi(p, context)
        #expect(Hitung.saldo(mandiri) == 900_000)
        #expect(Hitung.saldo(gopay) == 600_000)

        #expect(try terima("Top up Rp100.000 dari Mandiri udah masuk.", menit: 1) == nil)
        #expect(t.notifikasiDibuang)
        // Satu Transfer hanya membuang satu notifikasi.
        #expect(try terima("Top up Rp100.000 dari Mandiri udah masuk.", menit: 2) != nil)
    }

    @Test func pasanganTransferDipilihDariYangPalingLama() throws {
        var transfer: [Transaksi] = []
        for menit in [3.0, 1.0] {
            let t = Transaksi(
                jenis: .transfer, nominal: 100_000, judul: "Mandiri ke GoPay", tanggal: jam + menit * 60,
                pocket: mandiri, pocketTujuan: gopay)
            context.insert(t)
            transfer.append(t)
        }
        #expect(try terima("Rp100.000 diterima dari Ratna Karangan.", menit: 4) == nil)
        #expect(!transfer[0].notifikasiDibuang)
        #expect(transfer[1].notifikasiDibuang)
    }

    @Test func pasanganYangSudahMenungguIkutDibuang() throws {
        let keluar = try #require(try terima("Top up GoPay sebesar Rp100.000 berhasil.", app: "Livin' by Mandiri"))
        _ = try #require(try terima("Top up Rp100.000 dari Mandiri udah masuk."))
        let lain = try #require(try terima("Rp45.000 ke Warung Sederhana."))
        let t = try Pencatat.konfirmasi(keluar, context)
        #expect(t.notifikasiDibuang)
        #expect(try semua(PerluDicek.self).map(\.id) == [lain.id])
    }

    @Test func arahLawanDanTransferLamaTidakDibuang() throws {
        context.insert(
            Transaksi(
                jenis: .transfer, nominal: 100_000, judul: "Mandiri ke GoPay", tanggal: jam, pocket: mandiri,
                pocketTujuan: gopay))
        #expect(try terima("Rp100.000 udah dikirim ke BNI RATNA KARANGAN.") != nil)
        #expect(try terima("Rp100.000 diterima dari Ratna Karangan.", menit: 60) != nil)
    }

    @Test func tarikTunaiDanTopUpKeLuarPocket() throws {
        let tarik = try #require(try terima("Tarik tunai Rp500.000 berhasil.", app: "Livin' by Mandiri"))
        #expect(tarik.jenis == .transfer && tarik.pocket === mandiri && tarik.pocketTujuan?.nama == "Tunai")
        let dana = try #require(try terima("Top up DANA sebesar Rp50.000 berhasil.", app: "Livin' by Mandiri"))
        #expect(dana.jenis == .pengeluaran && dana.pocket === mandiri && dana.pocketTujuan == nil)
    }

    @Test func setorTunaiDariTunai() throws {
        let p = try #require(try terima("Setor tunai Rp500.000 berhasil.", app: "Livin' by Mandiri"))
        #expect(p.jenis == .transfer && p.pocket?.nama == "Tunai" && p.pocketTujuan === mandiri)
        #expect(p.judul == "Tunai ke Mandiri")
    }

    @Test func refundDipasangkanHanyaBilaPersisDanSatuCalon() throws {
        let refund = "Refund Rp127.000 dari Minimarket Harapan udah masuk."
        let kosong = try #require(try terima(refund))
        #expect(kosong.refundDari == nil)
        #expect(throws: GalatCatat.pengeluaranAsalKosong) { try Pencatat.konfirmasi(kosong, context) }
        try Pencatat.lewati(kosong, context)

        let asal = try Pencatat.konfirmasi(
            #require(try terima("Bayar Rp127.000 ke Minimarket Harapan.", menit: -120)), context)
        #expect(try terima("Refund Rp27.000 dari Minimarket Harapan udah masuk.")?.refundDari == nil)
        let cocok = try #require(try terima(refund))
        #expect(cocok.refundDari === asal)
        try Pencatat.konfirmasi(cocok, context)
        let des = Periode(tanggalMulai: 1, memuat: jam)
        #expect(Hitung.total(try semua(Transaksi.self), di: des).pengeluaran == 0)
        #expect(Hitung.saldo(gopay) == 500_000)

        // Yang sudah direfund penuh bukan calon lagi.
        #expect(try terima(refund, menit: 30)?.refundDari == nil)
    }

    @Test func refundDenganDuaCalonDibiarkanKosong() throws {
        for menit in [-240.0, -120] {
            try Pencatat.konfirmasi(#require(try terima("Bayar Rp127.000 ke Minimarket Harapan.", menit: menit)), context)
        }
        #expect(try terima("Refund Rp127.000 dari Minimarket Harapan udah masuk.")?.refundDari == nil)
    }

    @Test func isianKosongTidakBisaDikonfirmasi() throws {
        let p = try #require(try terima("Pembayaran ke Warung Sederhana berhasil."))
        #expect(throws: GalatCatat.nominalKosong) { try Pencatat.konfirmasi(p, context) }
        p.nominal = 45_000
        p.pocket = nil
        #expect(throws: GalatCatat.pocketKosong) { try Pencatat.konfirmasi(p, context) }
        p.pocket = gopay
        p.jenis = .transfer
        p.pocketTujuan = gopay
        #expect(throws: GalatCatat.pocketTujuanKosong) { try Pencatat.konfirmasi(p, context) }
        #expect(try semua(PerluDicek.self).count == 1)
        #expect(try semua(Transaksi.self).isEmpty)
    }
}
