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
        context = ModelContext(try wadahUji())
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
        #expect(p.kategori == nil)
        let id = p.id

        let t = try pilihLaluKonfirmasi(p, context)
        #expect(t.id == id)
        #expect(t.judul == "Transfer ke Ratna Karangan")
        #expect(t.jenis == .pengeluaran && t.nominal == 1_000 && t.pocket === gopay && t.tanggal == jam)
        #expect(t.sumber == .notifikasi)
        #expect(try semua(PerluDicek.self).isEmpty)
        #expect(Hitung.saldo(gopay) == 499_000)
    }

    @Test func appBelumTersambungDisimpanTanpaPocketDanTanpaNamaAppDiabaikan() throws {
        #expect(try terima("Rp45.000 ke Warung Sederhana.", app: "") == nil)
        let p = try #require(try terima("Rp45.000 ke Warung Sederhana.", app: "OVO"))
        #expect(p.pocket == nil)
        p.pocket = mandiri
        try pilihLaluKonfirmasi(p, context)
        #expect(try terima("Rp50.000 ke Warung Sederhana.", app: "OVO", menit: 60)?.pocket === mandiri)
    }

    @Test(arguments: ["gopay", "Livin'", "Livin\u{2019} by Mandiri"])
    func namaAppDicocokkanLonggar(app: String) throws {
        #expect(try terima("Rp45.000 ke Warung Sederhana.", app: app) != nil)
    }

    /// `isiAwal` saja, seperti Intent yang jalan sebelum pembukaan selesai.
    @Test func belumAdaPocketMenungguTanpaPocket() throws {
        let kosong = ModelContext(try wadahUji())
        try RenzoStore.isiAwal(kosong)
        let hasil = try #require(
            Pembaca.baca(judul: "Transfer berhasil", isi: "Rp1.000 udah dikirim ke BNI RATNA KARANGAN.", app: "GoPay", diterima: jam))
        #expect(try Pencatat.simpanKePerluDicek(hasil, app: "GoPay", kosong)?.pocket == nil)
    }

    @Test func shopeeBukanShopeePay() throws {
        context.insert(AplikasiNotifikasi(namaApp: "ShopeePay", pocket: gopay))
        #expect(try terima("Bayar Rp45.000 ke Warung Sederhana.", app: "Shopee")?.pocket == nil)
    }

    @Test func kategoriDisarankanDariTransaksiTerakhir() throws {
        let p = try #require(try terima("Rp45.000 ke Warung Sederhana."))
        #expect(p.kategori?.nama == "Makan")
        p.kategori = try semua(Kategori.self).first { $0.nama == "Supermarket" }
        try pilihLaluKonfirmasi(p, context)
        #expect(try terima("Rp60.000 ke WARUNG SEDERHANA.", menit: 60)?.kategori?.nama == "Supermarket")
    }

    @Test func judulTanpaNamaMemakaiKategori() throws {
        #expect(try terima("Pembayaran Rp45.000 berhasil.")?.judul == "Bayar Lainnya")
    }

    @Test(arguments: [(5.0, true), (5.1, false), (-5.0, true)])
    func miripDalamLimaMenit(menit: Double, mirip: Bool) throws {
        let a = try pilihLaluKonfirmasi(#require(try terima("Rp45.000 ke Warung Sederhana.")), context)
        let b = try #require(try terima("Rp45.000 ke Toko Karangan.", app: "Gojek", menit: menit))
        #expect(try Pencatat.mirip(b, context)?.id == (mirip ? a.id : nil))
        // Tidak pernah dibuang otomatis.
        #expect(try semua(PerluDicek.self).count == 1)
    }

    @Test func dobelBelumDikonfirmasiJadiMiripSetelahSatuDicatat() throws {
        let a = try #require(try terima("Bayar Rp45.000 ke Warung Karangan berhasil"))
        let b = try #require(try terima("Bayar Rp45.000 ke Warung Karangan berhasil", app: "Gojek"))
        try pilihLaluKonfirmasi(a, context)
        #expect(try Pencatat.mirip(b, context)?.id == a.id)
    }

    @Test func refundTidakBolehMelebihiAsal() throws {
        let asal = try pilihLaluKonfirmasi(#require(try terima("Rp45.000 ke Warung Karangan.")), context)
        let refund = try #require(try terima("Refund Rp900.000 dari Warung Karangan udah masuk.", menit: 30))
        refund.refundDari = asal
        #expect(throws: GalatCatat.self) { try Pencatat.konfirmasi(refund, context) }
    }

    @Test func tidakMiripBilaNominalAtauPocketBeda() throws {
        try pilihLaluKonfirmasi(#require(try terima("Rp45.000 ke Warung Sederhana.")), context)
        #expect(try Pencatat.mirip(#require(try terima("Rp45.001 ke Warung Sederhana.")), context) == nil)
        let bank = try #require(try terima("Rp45.000 ke Warung Sederhana.", app: "Livin' by Mandiri"))
        #expect(try Pencatat.mirip(bank, context) == nil)
    }

    @Test func samaLewatiMenghapusPerluDicek() throws {
        try pilihLaluKonfirmasi(#require(try terima("Rp45.000 ke Warung Sederhana.")), context)
        try Pencatat.lewati(#require(try terima("Rp45.000 ke Warung Sederhana.")), context)
        #expect(try semua(Transaksi.self).count == 1)
        #expect(try semua(PerluDicek.self).isEmpty)
    }

    @Test func topUpJadiTransferDanPasangannyaDibuangSekali() throws {
        let p = try #require(try terima("Top up GoPay sebesar Rp100.000 berhasil.", app: "Livin' by Mandiri"))
        #expect(p.jenis == .transfer && p.pocket === mandiri && p.pocketTujuan === gopay && p.kategori == nil)
        #expect(p.judul == "Mandiri ke GoPay")
        let t = try pilihLaluKonfirmasi(p, context)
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
        #expect(try terima("Top up Rp100.000 berhasil.", menit: 4) == nil)
        #expect(!transfer[0].notifikasiDibuang)
        #expect(transfer[1].notifikasiDibuang)
    }

    @Test func pasanganYangSudahMenungguIkutDibuang() throws {
        let keluar = try #require(try terima("Top up GoPay sebesar Rp100.000 berhasil.", app: "Livin' by Mandiri"))
        _ = try #require(try terima("Top up Rp100.000 dari Mandiri udah masuk."))
        let lain = try #require(try terima("Rp45.000 ke Warung Sederhana."))
        let t = try pilihLaluKonfirmasi(keluar, context)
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

        let asal = try pilihLaluKonfirmasi(
            #require(try terima("Bayar Rp127.000 ke Minimarket Harapan.", menit: -120)), context)
        #expect(try terima("Refund Rp27.000 dari Minimarket Harapan udah masuk.")?.refundDari == nil)
        let cocok = try #require(try terima(refund))
        #expect(cocok.refundDari === asal)
        try pilihLaluKonfirmasi(cocok, context)
        let des = Periode(tanggalMulai: 1, memuat: jam)
        #expect(Hitung.total(try semua(Transaksi.self), di: des).pengeluaran == 0)
        #expect(Hitung.saldo(gopay) == 500_000)

        // Yang sudah direfund penuh bukan calon lagi.
        #expect(try terima(refund, menit: 30)?.refundDari == nil)
    }

    @Test func refundDenganDuaCalonDibiarkanKosong() throws {
        for menit in [-240.0, -120] {
            try pilihLaluKonfirmasi(#require(try terima("Bayar Rp127.000 ke Minimarket Harapan.", menit: menit)), context)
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

// MARK: Laporan QA

extension PencatatTests {
    private func topUp(_ isi: String = "Top up GoPay Rp100.000 berhasil.") throws -> Transaksi {
        let p = try #require(try terima(isi, app: "Livin' by Mandiri"))
        return try pilihLaluKonfirmasi(p, context)
    }

    @Test(arguments: [
        ("Livin' by Mandiri", "Top up OVO Rp100.000 berhasil."),
        ("Livin' by Mandiri", "Pembayaran Rp100.000 ke Warung Karangan berhasil"),
        ("GoPay", "Kamu menerima Rp100.000 dari Andi Karangan"),
    ])
    func nominalSamaSesudahTopUpTidakDibuang(app: String, isi: String) throws {
        _ = try topUp()
        #expect(try terima(isi, app: app, menit: 2) != nil)
    }

    @Test func tarikTunaiKeduaTidakDibuang() throws {
        _ = try topUp("Tarik tunai Rp300.000 berhasil.")
        #expect(try terima("Tarik tunai Rp300.000 berhasil.", app: "Livin' by Mandiri", menit: 3) != nil)
    }

    @Test func yangMenungguTidakTerhapusOlehTopUp() throws {
        let bayar = try #require(
            try terima("Pembayaran Rp100.000 ke Warung Karangan berhasil", app: "Livin' by Mandiri"))
        _ = try topUp()
        #expect(try semua(PerluDicek.self).map(\.id) == [bayar.id])
    }

    @Test func pasanganDariPocketLainDibuang() throws {
        _ = try topUp()
        #expect(try terima("Top up Rp100.000 berhasil.", menit: 1) == nil)
    }

    @Test func tunaiDikenaliDariJenisnya() throws {
        let tunai = try #require(try semua(Pocket.self).first { $0.jenis == .tunai })
        tunai.nama = "Uang di dompet"
        let p = try #require(try terima("Tarik tunai Rp300.000 berhasil", app: "Livin' by Mandiri"))
        #expect(p.jenis == .transfer && p.pocketTujuan === tunai)
    }

    @Test func topUpMenyebutDiriSendiriBukanPengeluaran() throws {
        let p = try #require(try terima("Top Up GoPay Saldo sebesar Rp100.000 berhasil"))
        #expect(p.jenis == .transfer && p.pocketTujuan === gopay && p.pocket == nil)
    }

    @Test func transferKeBankDiikutiNamaTetapPengeluaran() throws {
        context.insert(Pocket(nama: "BCA", jenis: .bank, urutan: 3))
        let p = try #require(
            try terima("Transfer ke BCA - DODI KARANGAN sebesar Rp 1.500.000 telah berhasil.", app: "Livin' by Mandiri"))
        #expect(p.jenis == .pengeluaran && p.pocketTujuan == nil && p.namaTerbaca == "Dodi Karangan")
    }

    @Test func biayaAdminJadiPengeluaranSendiri() throws {
        let p = try #require(
            try terima("Transfer Rp500.000 ke DODI KARANGAN berhasil. Biaya admin Rp6.500", app: "Livin' by Mandiri"))
        let admin = try #require(try semua(PerluDicek.self).first { $0.id != p.id })
        #expect(p.nominal == 500_000 && p.kategori?.nama != "Admin")
        #expect(admin.nominal == 6_500 && admin.jenis == .pengeluaran && admin.kategori?.nama == "Admin")
    }

    @Test func appDiLuarDaftarDisimpanTanpaPocketLaluDiingat() throws {
        let p = try #require(try terima("Bayar Rp20.000 ke Warung Karangan berhasil", app: "Dompet Karangan"))
        #expect(p.pocket == nil)
        p.pocket = gopay
        try pilihLaluKonfirmasi(p, context)
        let lagi = try #require(try terima("Bayar Rp30.000 ke Warung Karangan berhasil", app: "Dompet Karangan"))
        #expect(lagi.pocket === gopay)
    }

    @Test func konfirmasiDuaKaliTidakDobelDanTidakMiripDiriSendiri() throws {
        let p = try #require(try terima("Bayar Rp45.000 ke Warung Sederhana berhasil"))
        let t = try pilihLaluKonfirmasi(p, context)
        #expect(try Pencatat.mirip(p, context) == nil)
        #expect(try pilihLaluKonfirmasi(p, context).id == t.id)
        #expect(try semua(Transaksi.self).count == 1)
    }

    @Test func isiKosongMemberiSatuKabarPerLimaMenit() throws {
        for menit in [0.0, 4, 20] {
            try Pencatat.tandaiTidakTerbaca(app: "GoPay", tanggal: jam + menit * 60, context)
        }
        try Pencatat.tandaiTidakTerbaca(app: "App Karangan", tanggal: jam, context)
        #expect(try semua(Pemberitahuan.self).count == 2)
    }

    @Test(arguments: ["", "  \n "])
    func semuaKosongMemberiKabarUmumPerLimaMenit(kosong: String) throws {
        #expect(Pencatat.kosong(kosong) && Pencatat.kosong(nil) && !Pencatat.kosong(" a "))
        let kabar = try [0.0, 4, 6].map {
            try Pencatat.tandaiTidakTerbaca(app: kosong, idApp: kosong, tanggal: jam + 60 * $0, context)
        }
        #expect(kabar.map { $0 != nil } == [true, false, true])
        #expect(kabar[0]?.judul == "Notifikasi Tidak Terbaca")
        #expect(kabar[0]?.isi == "Ada notifikasi yang tidak terbaca. Cek app bank atau e-wallet-mu, lalu catat manual bila perlu.")
        #expect(try semua(Pemberitahuan.self).count == 2)
    }

    @Test func isiKosongDariAppBernamaHanyaUntukYangTersambung() throws {
        #expect(try Pencatat.tandaiTidakTerbaca(app: "GoPay", tanggal: jam, context)?.isi.contains("GoPay") == true)
        #expect(try Pencatat.tandaiTidakTerbaca(app: "DANA", tanggal: jam, context) == nil)
        #expect(try Pencatat.tandaiTidakTerbaca(app: "", idApp: "com.contoh.lain", tanggal: jam, context) == nil)
        #expect(try semua(Pemberitahuan.self).count == 1)
    }
}

extension PencatatTests {
    @Test(arguments: [
        "Rp25.000 udah dikirim ke BCA 0000123456 BUDI CONTOH.", "Rp25.000 udah dikirim ke BCA BUDI CONTOH.",
    ])
    func namaSesudahBankTerbaca(isi: String) throws {
        let p = try #require(try terima(isi, judul: "Transfer berhasil"))
        #expect(p.judul == "Transfer ke Budi Contoh" && p.jenis == .pengeluaran)
    }

    private func jago() throws -> Pocket {
        let p = Pocket(nama: "Jago", jenis: .bank, urutan: 4)
        context.insert(p)
        context.insert(AplikasiNotifikasi(namaApp: "Jago", pocket: p))
        try context.save()
        return p
    }

    private var keluar: String { "Transfer Rp200.000 ke BUDI CONTOH berhasil." }
    private var masuk: String { "Kamu menerima Rp200.000 dari Budi Contoh." }

    @Test(arguments: [true, false], [true, false])
    func transferAntarRekeningSendiriJadiSatu(keluarDulu: Bool, pertamaDikonfirmasi: Bool) throws {
        let jago = try jago()
        let urutan = [("Livin' by Mandiri", keluar), ("Jago", masuk)]
        let (a, b) = keluarDulu ? (urutan[0], urutan[1]) : (urutan[1], urutan[0])
        let pertama = try #require(try terima(a.1, app: a.0))
        if pertamaDikonfirmasi { try pilihLaluKonfirmasi(pertama, context) }
        let kedua = try #require(try terima(b.1, app: b.0, menit: 2))
        #expect(kedua.jenis == .transfer && kedua.pocket === mandiri && kedua.pocketTujuan === jago)
        #expect(try Pencatat.mirip(kedua, context) == nil)
        try pilihLaluKonfirmasi(kedua, context)
        #expect(try semua(Transaksi.self).map(\.jenis) == [.transfer])
        #expect(try semua(PerluDicek.self).isEmpty)
    }

    @Test func namaBedaDitanyakan() throws {
        _ = try jago()
        _ = try terima(keluar, app: "Livin' by Mandiri")
        let p = try #require(try terima("Kamu menerima Rp200.000 dari Andi Karangan.", app: "Jago", menit: 1))
        // Nama tujuan dan pengirim tidak berbagi satu kata pun: dua orang (SE No 41).
        #expect(p.jenis == .pemasukan)
    }
}

extension PencatatTests {
    @Test func transferKeRekeningSendiriFormatBankSesudahNama() throws {
        let bca = Pocket(nama: "BCA", jenis: .bank, urutan: 4)
        context.insert(bca)
        context.insert(AplikasiNotifikasi(namaApp: "BCA mobile", pocket: bca))
        try context.save()
        _ = try terima("Transfer Rp200.000 ke BUDI CONTOH - BCA 0000123456 berhasil.", app: "Livin' by Mandiri")
        let p = try #require(
            try terima("Transfer masuk Rp200.000 dari BUDI CONTOH berhasil.", app: "BCA mobile", menit: 1))
        #expect(p.jenis == .transfer && p.pocket === mandiri && p.pocketTujuan === bca)
    }

    @Test func jenisBelumPastiHarusDipilihDulu() throws {
        let p = try #require(try terima("Transfer Rp200.000 berhasil."))
        #expect(p.belumPasti && p.judul == "")
        #expect(throws: GalatCatat.jenisBelumPasti) { try Pencatat.konfirmasi(p, context) }
        try Pencatat.ubahJenis(p, menjadi: .pemasukan, context)
        #expect(!p.belumPasti && p.kategori == nil && p.judul == "Pemasukan")
        #expect(try pilihLaluKonfirmasi(p, context).jenis == .pemasukan)
    }
}

extension PencatatTests {
    @Test func screenshotMemilihPocketDariTeks() throws {
        let baris = ["Livin' by Mandiri", "Transfer Berhasil", "Penerima Budi Contoh", "Bank Tujuan BCA", "Nominal Rp50.000"]
        let hasil = try #require(Pembaca.baca(baris: baris, diterima: .now))
        let p = try #require(try Pencatat.simpanDariGambar(hasil, baris: baris, sumber: .screenshot, context))
        #expect(p.pocket?.nama == "Mandiri")
        #expect(p.sumber == .screenshot)
    }

    @Test func strukMemakaiPocketTerakhir() throws {
        let gopay = try #require(try semua(Pocket.self).first { $0.nama == "GoPay" })
        try RenzoStore.pengaturan(context).pocketTerakhir = gopay.id
        let baris = ["TOKO KARANGAN", "Kasir 1", "TOTAL 25.000", "TUNAI 30.000"]
        let hasil = try #require(Pembaca.baca(baris: baris, diterima: .now))
        #expect(try Pencatat.simpanDariGambar(hasil, baris: baris, sumber: .struk, context)?.pocket === gopay)
    }
}

extension PencatatTests {
    @Test func pilihanJenisDiingatPerBentukKalimatDanApp() throws {
        func baca(_ isi: String, _ app: String) throws -> HasilBaca {
            try #require(
                Pembaca.baca(judul: "", isi: isi, app: app, diterima: .now, ingat: { Pencatat.ingatan($0, context) }))
        }
        let pertama = try baca("Transaksi transfer Rp100.000 rekening kamu dengan Budi Contoh berhasil", "GoPay")
        #expect(!pertama.pasti)
        let p = try #require(try Pencatat.simpanKePerluDicek(pertama, app: "GoPay", context))
        try Pencatat.ubahJenis(p, menjadi: .pemasukan, context)
        // "Nanti": pilihan tersimpan di barisnya, tetapi belum dipelajari.
        #expect(try semua(IngatanJenis.self).isEmpty)
        try pilihLaluKonfirmasi(p, context)

        let lagi = try baca("Transaksi transfer Rp7.500 rekening kamu dengan Andi Karangan berhasil", "GoPay")
        #expect(lagi.pasti && lagi.jenis == .pemasukan && lagi.masuk)
        #expect(!(try baca("Transaksi transfer Rp7.500 rekening kamu dengan Andi Karangan berhasil", "Gojek")).pasti)

        let simpan = try #require(try semua(IngatanJenis.self).first)
        #expect(simpan.sidik.count == 64 && simpan.sidik.allSatisfy(\.isHexDigit))
    }
}

extension PencatatTests {
    @Test func ingatanKalimatRaguTidakMenimpaKalimatYangJelas() throws {
        func baca(_ isi: String) throws -> HasilBaca {
            try #require(
                Pembaca.baca(judul: "", isi: isi, app: "GoPay", diterima: .now, ingat: { Pencatat.ingatan($0, context) }))
        }
        let ragu = try baca("Transaksi Rp40.000 dengan Tono Uji berhasil")
        #expect(!ragu.pasti)
        let p = try #require(try Pencatat.simpanKePerluDicek(ragu, app: "GoPay", context))
        try Pencatat.ubahJenis(p, menjadi: .pemasukan, context)
        try pilihLaluKonfirmasi(p, context)
        #expect(try baca("Transaksi Rp15.000 dengan Kantin Uji berhasil").jenis == .pemasukan)
        let jelas = try baca("Transaksi Rp25.000 dengan Kantin Uji berhasil dipotong")
        #expect(jelas.jenis == .pengeluaran && !jelas.masuk)
    }

    /// Ingatan lama di HP dan di cadangan bisa berisi koreksi untuk kalimat yang arahnya jelas.
    @Test(arguments: [
        ("Kamu menerima transfer Rp50.000 dari %@", JenisTransaksi.pengeluaran),
        ("Transfer dari %@ Rp50.000", JenisTransaksi.transfer),
        ("Kamu menerima transfer Rp50.000 dari %@", JenisTransaksi.refund),
    ])
    func ingatanTidakMembalikKalimatYangJelas(pola: String, koreksi: JenisTransaksi) throws {
        func baca(_ nama: String, ingat: JenisTransaksi?) throws -> HasilBaca {
            try #require(
                Pembaca.baca(
                    judul: "", isi: pola.replacingOccurrences(of: "%@", with: nama), app: "GoPay", diterima: .now,
                    ingat: { _ in ingat }))
        }
        let asli = try baca("ANI CONTOH", ingat: nil)
        let diingat = try baca("ANI CONTOH", ingat: koreksi)
        #expect(asli.pasti && asli.masuk && asli.jenis == .pemasukan)
        #expect(
            diingat.jenis == asli.jenis && diingat.masuk == asli.masuk && diingat.pasti == asli.pasti
                && diingat.judul == asli.judul)
    }
}
