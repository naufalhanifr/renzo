import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct GabungSepihakTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank = Pocket(nama: "Mandiri Harian", jenis: .bank, saldoAwal: 1_000_000)
    let tabungan = Pocket(nama: "Mandiri Tabungan", jenis: .bank, saldoAwal: 1_000_000, urutan: 1)
    let ojek = Pocket(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, urutan: 2)
    let jam = Calendar.renzo.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 12))!
    let debit = "Rekening kamu telah didebet Rp150.000."
    let isiSaldo = "Isi saldo GoPay Rp150.000 berhasil."

    init() throws {
        try RenzoStore.isiAwal(context)
        for p in [bank, tabungan, ojek] { context.insert(p) }
        for (app, p) in [("Livin' by Mandiri", bank), ("GoPay", ojek)] {
            context.insert(AplikasiNotifikasi(namaApp: app, pocket: p))
        }
        try context.save()
    }

    @discardableResult private func kirim(_ isi: String, app: String = "Livin' by Mandiri", menit: Double = 0) throws
        -> [HasilUji]
    {
        let hasil = try #require(Pembaca.baca(judul: "Info", isi: isi, app: app, diterima: jam + menit * 60))
        return try catatLaluSetujui(hasil, judul: "Info", isi: isi, app: app, context)
    }
    private func transaksi() throws -> [Transaksi] {
        try context.fetch(FetchDescriptor<Transaksi>(sortBy: [SortDescriptor(\.tanggal)]))
    }
    private func kartu() throws -> PerluDicek {
        try #require(try context.fetch(FetchDescriptor<PerluDicek>()).first { $0.jenis == .transfer })
    }
    private func konfirmasiDariBank() throws -> UUID? {
        let p = try kartu()
        p.pocket = bank
        #expect(try Pencatat.mirip(p, context) == nil)
        return try pilihLaluKonfirmasiGabung(p, context).menggantikan
    }
    private func satuTransfer() throws {
        #expect(try transaksi().map(\.jenis) == [.transfer])
        #expect(Hitung.saldo(bank) == 850_000 && Hitung.saldo(ojek) == 150_000 && Hitung.saldo(tabungan) == 1_000_000)
    }

    @Test(arguments: [true, false])
    func debitTanpaNamaDigabungSaatTransferDikonfirmasi(debitDulu: Bool) throws {
        if debitDulu { try kirim(debit) }
        try kirim(isiSaldo, app: "GoPay", menit: 1)
        if !debitDulu { try kirim(debit, menit: 2) }
        let lama = try #require(try transaksi().first).id
        #expect(try konfirmasiDariBank() == lama)
        try satuTransfer()
    }

    @Test(arguments: [true, false])
    func topUpDariMandiriDuaPocket(debitDulu: Bool) throws {
        let topUp = "Top up Rp150.000 dari Mandiri berhasil masuk ke GoPay kamu."
        if debitDulu { try kirim(debit) }
        try kirim(topUp, app: "GoPay", menit: 1)
        if !debitDulu { try kirim(debit, menit: 2) }
        // Dua Pocket berawalan "Mandiri": pemilik yang memilih asalnya.
        #expect(try kartu().pocket == nil)
        _ = try konfirmasiDariBank()
        try satuTransfer()
    }

    @Test func yangBernamaTidakHilang() throws {
        try kirim("Pembayaran Rp150.000 ke Toko Uji berhasil.")
        try kirim(isiSaldo, app: "GoPay", menit: 1)
        let p = try kartu()
        p.pocket = bank
        #expect(try Pencatat.mirip(p, context) != nil)
        try pilihLaluKonfirmasi(p, context)
        #expect(try transaksi().count == 2)
    }

    @Test func yangSudahDieditTidakDigabung() throws {
        try kirim(debit)
        try #require(try transaksi().first).judul = "Sewa Uji"
        try kirim(isiSaldo, app: "GoPay", menit: 1)
        let p = try kartu()
        p.pocket = bank
        try pilihLaluKonfirmasi(p, context)
        #expect(try transaksi().count == 2)
    }

    @Test func duaCalonTidakDigabung() throws {
        try kirim(debit)
        let p = try #require(try context.fetch(FetchDescriptor<Transaksi>()).first)
        let kedua = Transaksi(
            jenis: .pengeluaran, nominal: p.nominal, judul: p.judul, tanggal: p.tanggal, pocket: bank,
            kategori: p.kategori, sumber: .notifikasi)
        context.insert(kedua)
        kedua.jejakOtomatis = p.jejakOtomatis
        try kirim(isiSaldo, app: "GoPay", menit: 1)
        let k = try kartu()
        k.pocket = bank
        try pilihLaluKonfirmasi(k, context)
        #expect(try transaksi().count == 3)
    }

    @Test func biayaAdminTetapAda() throws {
        try kirim("Rekening kamu telah didebet Rp150.000. Biaya admin Rp1.000")
        try kirim(isiSaldo, app: "GoPay", menit: 1)
        _ = try konfirmasiDariBank()
        #expect(try transaksi().map(\.jenis).filter { $0 == .pengeluaran }.count == 1)
        #expect(Hitung.saldo(bank) == 849_000)
    }

    @Test func merekHanyaCocokKePocketYangTersambung() throws {
        context.insert(Pocket(nama: "Dana Darurat", jenis: .bank, urutan: 3))
        let hasil = try kirim("Top up DANA Rp90.000 berhasil.")
        guard case .butuhKartu(let p) = hasil.first else { return #expect(Bool(false)) }
        #expect(p.jenis == .transfer && p.pocket === bank && p.pocketTujuan == nil)
        #expect(try transaksi().isEmpty)
    }
}

extension GabungSepihakTests {
    @Test(arguments: [
        "Top up e-wallet Rp150.000 berhasil.", "Top up dompet digital Rp150.000 berhasil.",
        "Top up dompet elektronik Rp150.000 berhasil.",
    ])
    func kataUmumBukanNama(isi: String) throws {
        let h = try #require(Pembaca.baca(judul: "Info", isi: isi, app: "Livin' by Mandiri", diterima: jam))
        #expect(h.jenis == .transfer && h.namaTerbaca == nil && !h.masuk && h.pasti)
    }

    @Test(arguments: [true, false], [isiSaldoGoPay, "Top up Rp150.000 dari Mandiri berhasil masuk ke GoPay kamu."])
    func topUpEwalletDariBankJadiSatuTransfer(bankDulu: Bool, kabar: String) throws {
        let dariBank = "Top up e-wallet Rp150.000 berhasil."
        if bankDulu { try kirim(dariBank) }
        try kirim(kabar, app: "GoPay", menit: 1)
        if !bankDulu { try kirim(dariBank, menit: 2) }
        let p = try #require(
            try context.fetch(FetchDescriptor<PerluDicek>(sortBy: [SortDescriptor(\.tanggal)])).last {
                $0.pengirim == ojek.id
            } ?? context.fetch(FetchDescriptor<PerluDicek>()).first)
        p.pocket = bank
        p.pocketTujuan = ojek
        try pilihLaluKonfirmasi(p, context)
        try satuTransfer()
        #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 0)
    }

    @Test(arguments: [true, false])
    func topUpEwalletOtomatisSatuPocketMandiri(bankDulu: Bool) throws {
        context.delete(tabungan)
        if bankDulu { try kirim("Top up e-wallet Rp150.000 berhasil.") }
        try kirim("Top up Rp150.000 dari Mandiri berhasil masuk ke GoPay kamu.", app: "GoPay", menit: 1)
        try setujuiTransfer(context)
        if !bankDulu { try kirim("Top up e-wallet Rp150.000 berhasil.", menit: 2) }
        #expect(try transaksi().map(\.jenis) == [.transfer])
        #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 0)
    }

    @Test(arguments: ["Pembayaran Rp45.000 di www.tokouji.com berhasil.", "Pembayaran Rp45.000 di tokouji.co.id berhasil.",
        "Pembayaran Rp45.000 berhasil di https://tokouji.com/s1", "Pembayaran Rp45.000 berhasil di http://www.tokouji.co.id"])
    func alamatWebBukanNamaToko(isi: String) throws {
        let h = try #require(Pembaca.baca(judul: "Info", isi: isi, app: "Livin' by Mandiri", diterima: jam))
        #expect(h.namaTerbaca == nil)
    }
}

extension GabungSepihakTests {
    @Test(arguments: ["Pembayaran Rp150.000 berhasil.", "Transfer Rp150.000 ke TOKO UJI berhasil"])
    func yangSudahDieditTidakDihapusNotifikasiLain(asli: String) throws {
        context.delete(tabungan)
        try kirim(asli)
        let t = try #require(try transaksi().first)
        t.judul = "Sewa Uji"
        let lawan = asli.contains("TOKO UJI")
            ? "Transfer masuk Rp150.000 dari TOKO UJI berhasil" : "Top up Rp150.000 dari Mandiri berhasil."
        try kirim(lawan, app: "GoPay", menit: 1)
        #expect(try transaksi().contains { $0.judul == "Sewa Uji" })
    }
}

extension GabungSepihakTests {
    private func gojek() throws {
        context.delete(tabungan)
        context.insert(AplikasiNotifikasi(namaApp: "Gojek", pocket: ojek))
        try context.save()
    }

    @Test func gojekYangMenggantikanCatatanLewatKartu() throws {
        try gojek()
        try kirim("Pembayaran Rp150.000 berhasil.")
        let hasil = try kirim("Top up Rp150.000 dari Mandiri berhasil.", app: "Gojek", menit: 1)
        guard case .butuhKartu(let p) = hasil.first else { return #expect(Bool(false)) }
        #expect(p.jenis == .transfer && p.pocket === bank && p.pocketTujuan === ojek)
        #expect(try transaksi().map(\.jenis) == [.pengeluaran])
        #expect(try Pencatat.mirip(p, context) == nil)
        try pilihLaluKonfirmasi(p, context)
        try satuTransfer()
    }

    @Test func gojekSesudahTransferBankDigabungTanpaKartu() throws {
        try gojek()
        try kirim("Transfer Rp150.000 ke GoPay berhasil.")
        #expect(try transaksi().isEmpty)
        try setujuiTransfer(context)
        #expect(try kirim("Top up Rp150.000 dari Mandiri berhasil.", app: "Gojek", menit: 1).isEmpty)
        try satuTransfer()
    }

    /// Kartunya menyebut catatan yang digantikan; dikonfirmasi, uangnya berpindah tepat sekali.
    @Test(arguments: ["GoPay", "Gojek"])
    func yangDieditDigantikanLewatKartu(app: String) throws {
        try gojek()
        try kirim("Pembayaran Rp150.000 berhasil.")
        try #require(try transaksi().first).judul = "Sewa Uji"
        let hasil = try kirim("Top up Rp150.000 dari Mandiri berhasil.", app: app, menit: 1)
        guard case .butuhKartu(let p) = hasil.first else { return #expect(Bool(false)) }
        #expect(try Pencatat.akanDiganti(p, context)?.judul == "Sewa Uji")
        #expect(try Pencatat.mirip(p, context) == nil)
        #expect(try transaksi().count == 1)
        try pilihLaluKonfirmasi(p, context)
        #expect(try transaksi().map(\.jenis) == [.transfer])
    }
}

/// Transfer antar rekening sendiri: kedua app menyebut nama pemilik yang sama.
extension GabungSepihakTests {
    private func sisi(_ app: String, masuk: Bool, menit: Double) throws -> [HasilUji] {
        try kirim(
            masuk ? "Transfer masuk Rp150.000 dari PENGUJI UJI berhasil" : "Transfer Rp150.000 ke PENGUJI UJI berhasil",
            app: app, menit: menit)
    }
    /// Sisi kedua: Gojek, atau bank kedua.
    private func siapkan(_ app: String) throws -> Pocket {
        guard app == "Gojek" else {
            context.insert(AplikasiNotifikasi(namaApp: app, pocket: tabungan))
            return tabungan
        }
        context.insert(AplikasiNotifikasi(namaApp: app, pocket: ojek))
        return ojek
    }

    @Test(arguments: [("Gojek", true), ("Gojek", false), ("BCA mobile", true), ("BCA mobile", false)])
    func antarRekening(app: String, bankDulu: Bool) throws {
        let tujuan = try siapkan(app)
        if bankDulu { _ = try sisi("Livin' by Mandiri", masuk: false, menit: 0) }
        _ = try sisi(app, masuk: true, menit: 1)
        if !bankDulu { _ = try sisi("Livin' by Mandiri", masuk: false, menit: 2) }
        // Pasangan dari dua notifikasi selalu menunggu konfirmasi.
        #expect(try transaksi().count == 1 && transaksi().first?.jenis != .transfer)
        let p = try kartu()
        #expect(p.pocket === bank && p.pocketTujuan === tujuan)
        try pilihLaluKonfirmasi(p, context)
        #expect(try transaksi().map(\.jenis) == [.transfer])
        #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 0)
    }

    @Test(arguments: [("Gojek", true), ("Gojek", false), ("BCA mobile", true), ("BCA mobile", false)])
    func antarRekeningSesudahDiedit(app: String, bankDulu: Bool) throws {
        _ = try siapkan(app)
        _ = try bankDulu ? sisi("Livin' by Mandiri", masuk: false, menit: 0) : sisi(app, masuk: true, menit: 0)
        try #require(try transaksi().first).judul = "Sewa Uji"
        let hasil = try bankDulu ? sisi(app, masuk: true, menit: 1) : sisi("Livin' by Mandiri", masuk: false, menit: 1)
        guard case .butuhKartu(let p) = hasil.first else { return #expect(Bool(false)) }
        #expect(try Pencatat.akanDiganti(p, context)?.judul == "Sewa Uji")
        #expect(try Pencatat.mirip(p, context) == nil)
        #expect(try transaksi().map(\.judul) == ["Sewa Uji"])
        try pilihLaluKonfirmasi(p, context)
        #expect(try transaksi().map(\.jenis) == [.transfer])
    }
}

extension GabungSepihakTests {
    /// Kartu yang belum dikonfirmasi tidak ikut digabung otomatis, dari app mana pun.
    @Test(arguments: [("Gojek", "kak, transfer masuk"), ("WhatsApp", "Transfer masuk")])
    func kartuMenungguTidakDigabungOtomatis(app: String, awal: String) throws {
        context.insert(AplikasiNotifikasi(namaApp: app, pocket: ojek))
        _ = try kirim("\(awal) Rp150.000 dari TOKO UJI berhasil", app: app)
        #expect(try transaksi().isEmpty)
        let hasil = try kirim("Transfer Rp150.000 ke TOKO UJI berhasil", menit: 1)
        guard case .butuhKartu(let p) = hasil.first else { return #expect(Bool(false)) }
        #expect(p.jenis == .transfer && p.pocket === bank && p.pocketTujuan === ojek)
        #expect(try transaksi().isEmpty)
        try pilihLaluKonfirmasi(p, context)
        #expect(try transaksi().map(\.jenis) == [.transfer])
        #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 0)
    }
}

extension GabungSepihakTests {
    private func kartuDari(_ hasil: [HasilUji]) throws -> PerluDicek {
        guard case .butuhKartu(let p) = hasil.first else { throw GalatCatat.pocketKosong }
        return p
    }
    /// Yang dikatakan `akanDiganti` harus sama dengan yang benar-benar hilang.
    private func konfirmasiSesuaiJanji(_ p: PerluDicek, menghapus: Int) throws {
        let janji = try Pencatat.akanDiganti(p, context)?.id
        let sebelum = Set(try transaksi().map(\.id))
        let hasil = try pilihLaluKonfirmasiGabung(p, context)
        let hilang = sebelum.subtracting(try transaksi().map(\.id))
        #expect(hilang == Set([janji].compactMap { $0 }) && hilang.count == menghapus)
        #expect(hasil.menggantikan.map { hilang.contains($0) } != false || menghapus == 0)
    }

    @Test(arguments: ["GoPay", "Gojek"])
    func akanDigantiSamaDenganYangDihapus(app: String) throws {
        context.delete(tabungan)
        context.insert(AplikasiNotifikasi(namaApp: "Gojek", pocket: ojek))
        try kirim(debit)
        let hasil = try kirim("kak, top up Rp150.000 dari Mandiri berhasil.", app: app, menit: 1)
        try konfirmasiSesuaiJanji(try kartuDari(hasil), menghapus: 1)
        try satuTransfer()
    }

    @Test func akanDigantiCatatanSepihakDanKartuMenunggu() throws {
        try kirim(debit)
        try kirim(isiSaldo, app: "GoPay", menit: 1)
        let p = try kartu()
        #expect(try Pencatat.akanDiganti(p, context) == nil, "Pocket asal belum dipilih")
        p.pocket = bank
        try konfirmasiSesuaiJanji(p, menghapus: 1)

        // Kartu pasangan yang menunggu bukan catatan.
        try kirim("Top up e-wallet Rp90.000 berhasil.", menit: 30)
        try kirim("Isi saldo GoPay Rp90.000 berhasil.", app: "GoPay", menit: 31)
        let q = try #require(
            try context.fetch(FetchDescriptor<PerluDicek>()).first { $0.pengirim == ojek.id })
        q.pocket = bank
        try konfirmasiSesuaiJanji(q, menghapus: 0)
    }

    /// Disimpan lewat kartu lalu diedit: tidak digabung otomatis.
    @Test(arguments: [true, false])
    func yangDisimpanLewatKartuLaluDiedit(diedit: Bool) throws {
        context.delete(tabungan)
        let p = try kartuDari(try kirim("Pembayaran Rp150.000 berhasil.", app: "Dompet Karangan"))
        p.pocket = bank
        let t = try pilihLaluKonfirmasi(p, context)
        if diedit { t.judul = "Sewa Uji" }
        let hasil = try kirim("Top up Rp150.000 dari Mandiri berhasil.", app: "GoPay", menit: 1)
        // Tidak pernah otomatis: yang akan diganti pernah dikonfirmasi pemilik. Diedit atau tidak, kartunya
        // menggantikan, supaya uang yang sama tidak tercatat dua kali.
        let k = try kartuDari(hasil)
        #expect(try Pencatat.mirip(k, context) == nil)
        try konfirmasiSesuaiJanji(k, menghapus: 1)
        try satuTransfer()
    }
}

extension GabungSepihakTests {
    private func kartuTransfer() throws -> PerluDicek {
        let p = try kartuDari(try kirim("Pembayaran Rp90.000 berhasil.", app: "Dompet Karangan"))
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        p.pocket = bank
        p.pocketTujuan = ojek
        p.judul = "\(bank.nama) ke \(ojek.nama)"
        return p
    }

    @Test(arguments: [true, false])
    func judulTersimpanMengikutiPocketAkhir(gantiDari: Bool) throws {
        let p = try kartuTransfer()
        if gantiDari { p.pocket = tabungan } else { p.pocketTujuan = tabungan }
        let harus = gantiDari ? "\(tabungan.nama) ke \(ojek.nama)" : "\(bank.nama) ke \(tabungan.nama)"
        #expect(try pilihLaluKonfirmasi(p, context).judul == harus)
    }

    @Test(arguments: [JenisTransaksi.pengeluaran, .pemasukan])
    func judulMengikutiJenisBolakBalik(jenis: JenisTransaksi) throws {
        let p = try kartuTransfer()
        p.pocket = tabungan
        try Pencatat.ubahJenis(p, menjadi: jenis, context)
        #expect(p.judul == (jenis == .pemasukan ? "Pemasukan" : "Bayar \(p.kategori?.nama ?? "Lainnya")"))
        // Kategori diganti sesudah judul dibuat.
        p.kategori = try context.fetch(FetchDescriptor<Kategori>()).first {
            $0.jenis == p.kategori?.jenis && $0 !== p.kategori
        }
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        p.pocketTujuan = bank
        #expect(try pilihLaluKonfirmasi(p, context).judul == "\(tabungan.nama) ke \(bank.nama)")
    }

    @Test func judulKetikanPemilikTidakDiubah() throws {
        let p = try kartuTransfer()
        p.judul = "Jatah Uji"
        try Pencatat.ubahJenis(p, menjadi: .pengeluaran, context)
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        p.pocketTujuan = tabungan
        #expect(try pilihLaluKonfirmasi(p, context).judul == "Jatah Uji")
    }
}

extension GabungSepihakTests {
    private func hanyaTersambung(_ app: String) throws {
        ojek.nama = "Uang Ojek"
        for a in try context.fetch(FetchDescriptor<AplikasiNotifikasi>()) where a.pocket === ojek { context.delete(a) }
        context.insert(AplikasiNotifikasi(namaApp: app, pocket: ojek))
        try context.save()
    }

    @Test(arguments: [("Gojek", "GoPay"), ("Shopee", "ShopeePay")], [true, false])
    func merekDompetLewatAppInduk(pasangan: (app: String, merek: String), bankDulu: Bool) throws {
        context.delete(tabungan)
        try hanyaTersambung(pasangan.app)
        let dariBank = "Top up \(pasangan.merek) Rp150.000 berhasil."
        let dariApp = "Isi saldo \(pasangan.merek) Rp150.000 berhasil."
        if bankDulu {
            try kirim(dariBank)
            try kirim(dariApp, app: pasangan.app, menit: 1)
        } else {
            try kirim(dariApp, app: pasangan.app)
            try kirim(dariBank, menit: 1)
        }
        // Urutan sebaliknya boleh berakhir sebagai kartu; setelah dikonfirmasi tetap satu Transfer.
        // Diambil ulang tiap kali: Konfirmasi membuang kartu kembarannya.
        while let p = try context.fetch(FetchDescriptor<PerluDicek>()).first(where: { $0.jenis == .transfer }) {
            _ = try pilihLaluKonfirmasiGabung(p, context)
        }
        try satuTransfer()
    }

    @Test func appMerekMenangAtasAppInduk() throws {
        try hanyaTersambung("Gojek")
        context.insert(AplikasiNotifikasi(namaApp: "GoPay", pocket: tabungan))
        tabungan.jenis = .ewallet
        try kirim("Top up GoPay Rp150.000 berhasil.")
        #expect(try transaksi().isEmpty)
        #expect(try kartu().pocketTujuan === tabungan)
    }

    @Test(arguments: [("Gojek", "Pembayaran ke Gojek Rp150.000 berhasil."), ("Shopee", "Bayar Shopee Rp150.000 berhasil.")])
    func belanjaDiAppIndukBukanTransfer(app: String, isi: String) throws {
        try hanyaTersambung(app)
        let hasil = try kirim(isi)
        #expect(try transaksi().allSatisfy { $0.jenis == .pengeluaran })
        #expect(try context.fetch(FetchDescriptor<PerluDicek>()).allSatisfy { $0.jenis == .pengeluaran })
        #expect(!hasil.isEmpty)
    }
}

extension GabungSepihakTests {
    /// App-nya tersambung ke dua rekening, jadi selalu lewat kartu.
    private func tiapKali(_ app: String = "Livin' by Mandiri") throws {
        for p in [bank, tabungan] {
            try KelolaPocket.aturAplikasi(Set(p.aplikasi.map(\.app)).union([app]), untuk: p, context)
        }
    }

    @Test func selaluKartuDanSambunganTidakBerubah() throws {
        try tiapKali()
        for menit in [0.0, 30] {
            let p = try kartuDari(try kirim("Pembayaran Rp150.000 berhasil.", menit: menit))
            #expect(p.pocket == nil && p.pocketTujuan == nil)
            let boleh = try Pencatat.pocketBoleh(untuk: p, tujuan: false, context)
            #expect(boleh?.map(\.id) == [bank.id, tabungan.id])
            #expect(try Pencatat.pocketBoleh(untuk: p, tujuan: true, context) == nil)
            #expect(throws: GalatCatat.pocketKosong) { try Pencatat.konfirmasi(p, context) }
            p.pocket = tabungan
            try pilihLaluKonfirmasi(p, context)
        }
        let baris = try context.fetch(FetchDescriptor<AplikasiNotifikasi>()).filter { $0.app == "Livin' by Mandiri" }
        #expect(Set(baris.compactMap { $0.pocket?.id }) == [bank.id, tabungan.id] && baris.count == 2)
    }

    /// Top up dari app dengan dua Pocket dan kabar Gojek, dua urutan, kartu mana pun dikonfirmasi dulu.
    @Test(arguments: [true, false], [true, false])
    func topUpTiapKaliSatuTransfer(bankDulu: Bool, konfirmasiBank: Bool) throws {
        try tiapKali()
        try KelolaPocket.aturAplikasi(["Gojek", "GoPay"], untuk: ojek, context)
        let dariBank = "Top up GoPay Rp150.000 berhasil."
        let dariApp = "Isi saldo GoPay Rp150.000 berhasil."
        if bankDulu {
            try kirim(dariBank)
            try kirim(dariApp, app: "Gojek", menit: 1)
        } else {
            try kirim(dariApp, app: "Gojek")
            try kirim(dariBank, menit: 1)
        }
        var menunggu = try context.fetch(FetchDescriptor<PerluDicek>())
        if !konfirmasiBank { menunggu.reverse() }
        menunggu.sort { a, _ in (a.namaApp != "Gojek") == konfirmasiBank }
        let p = try #require(menunggu.first)
        if p.jenis != .transfer { try Pencatat.ubahJenis(p, menjadi: .transfer, context) }
        p.pocket = bank
        p.pocketTujuan = ojek
        try konfirmasiSesuaiJanji(p, menghapus: try Pencatat.akanDiganti(p, context) == nil ? 0 : 1)
        // Sisa kartu, bila ada, harus memperingatkan sebagai Mirip.
        for sisa in try context.fetch(FetchDescriptor<PerluDicek>()) {
            sisa.pocket = sisa.pocket ?? bank
            #expect(try Pencatat.mirip(sisa, context) != nil)
            try Pencatat.lewati(sisa, context)
        }
        try satuTransfer()
    }

    @Test func duaRekeningDiSatuAppSatuTransfer() throws {
        tabungan.nama = "Celengan"
        try tiapKali()
        let p = try kartuDari(try kirim("Transfer ke Celengan Rp150.000 berhasil."))
        #expect(p.jenis == .transfer && p.pocketTujuan === tabungan && p.pocket == nil)
        p.pocket = bank
        try pilihLaluKonfirmasi(p, context)
        let q = try kartuDari(try kirim("Dana masuk Rp150.000.", menit: 1))
        q.pocket = tabungan
        #expect(try Pencatat.mirip(q, context) != nil)
        try Pencatat.lewati(q, context)
        #expect(try transaksi().map(\.jenis) == [.transfer])
        #expect(Hitung.saldo(bank) == 850_000 && Hitung.saldo(tabungan) == 1_150_000)
    }

    @Test func satuKeDuaKeSatuDanCadangan() throws {
        func pockets() throws -> [UUID] {
            try context.fetch(FetchDescriptor<AplikasiNotifikasi>()).filter { $0.app == "Livin' by Mandiri" }
                .compactMap { $0.pocket?.id }
        }
        func versi(_ data: Data) throws -> Int {
            try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])["versi"] as? Int ?? 0
        }
        let satu = try Cadangan.ekspor(context)
        #expect(try versi(satu) == 4)
        try tiapKali()
        #expect(try Set(pockets()) == [bank.id, tabungan.id])
        let dua = try Cadangan.ekspor(context)
        #expect(try versi(dua) == 4)
        try Cadangan.impor(satu, context)
        #expect(try pockets() == [bank.id])
        try Cadangan.impor(dua, context)
        #expect(try Set(pockets()) == [bank.id, tabungan.id])

        // Disembunyikan melepas sambungannya; tersisa satu, kembali otomatis.
        let simpanan = try #require(
            try context.fetch(FetchDescriptor<Pocket>()).first { $0.nama == "Mandiri Tabungan" })
        try KelolaPocket.sembunyikan(simpanan, context)
        #expect(try pockets() == [bank.id])
        let hasil = try kirim("Pembayaran ke Warung Uji Rp150.000 berhasil.")
        guard case .tercatat(let t, _) = hasil.first else { return #expect(Bool(false), "harus otomatis") }
        #expect(t.pocket?.id == bank.id)
    }

    @Test func pasanganKembarDitolak() throws {
        let data = try Cadangan.ekspor(context)
        var isi = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var aplikasi = try #require(isi["aplikasi"] as? [[String: Any]])
        aplikasi.append(aplikasi[0])
        isi["aplikasi"] = aplikasi
        isi["versi"] = 3
        let rusak = try JSONSerialization.data(withJSONObject: isi)
        #expect(throws: GalatCadangan.rusak) { try Cadangan.impor(rusak, context) }
    }

    /// Nama bank yang cocok ke dua Pocket tidak ditebak.
    @Test func namaBankCocokDuaPocketTidakDitebak() throws {
        try tiapKali()
        let p = try kartuDari(try kirim("Top up Rp150.000 dari Mandiri berhasil.", app: "GoPay"))
        #expect(p.pocket == nil && p.pocketTujuan === ojek)
    }

}

extension GabungSepihakTests {
    /// Arah sebaliknya: kartu uang keluar dikonfirmasi dulu, Transfernya datang dari sisi penerima.
    @Test func kartuUangKeluarDikonfirmasiDulu() throws {
        tabungan.nama = "Celengan"
        try tiapKali()
        let keluar = try kartuDari(try kirim("Pembayaran Rp150.000 berhasil."))
        keluar.pocket = tabungan
        try pilihLaluKonfirmasi(keluar, context)
        let t = try kartuDari(try kirim("Dana masuk Rp150.000 dari Celengan.", menit: 1))
        #expect(t.jenis == .transfer && t.pocket === tabungan && t.pocketTujuan == nil)
        t.pocketTujuan = bank
        #expect(try Pencatat.mirip(t, context) == nil)
        try konfirmasiSesuaiJanji(t, menghapus: 1)
        #expect(Hitung.saldo(tabungan) == 850_000 && Hitung.saldo(bank) == 1_150_000)
    }

    /// Kartu Pemasukan dikonfirmasi lebih dulu daripada kartu Transfernya.
    @Test(arguments: [true, false], [true, false])
    func duaRekeningPemasukanDikonfirmasiDulu(masukDulu: Bool, diedit: Bool) throws {
        tabungan.nama = "Celengan"
        try tiapKali()
        let masuk = "Dana masuk Rp150.000."
        let pindah = "Transfer ke Celengan Rp150.000 berhasil."
        let pertama = try kartuDari(try kirim(masukDulu ? masuk : pindah))
        let kedua = try kartuDari(try kirim(masukDulu ? pindah : masuk, menit: 1))
        let (p, t) = masukDulu ? (pertama, kedua) : (kedua, pertama)
        p.pocket = tabungan
        let pemasukan = try pilihLaluKonfirmasi(p, context)
        if diedit { pemasukan.judul = "Hadiah Uji" }
        t.pocket = bank
        // Kartu Pemasukan yang datang belakangan tampil "Mirip": menyimpannya berarti "Beda, simpan" (No 231).
        let tetapDua = diedit || !masukDulu
        #expect((try Pencatat.mirip(t, context) != nil) == tetapDua)
        try konfirmasiSesuaiJanji(t, menghapus: tetapDua ? 0 : 1)
        guard !tetapDua else { return #expect(try transaksi().count == 2) }
        #expect(try transaksi().map(\.jenis) == [.transfer])
        #expect(Hitung.saldo(bank) == 850_000 && Hitung.saldo(tabungan) == 1_150_000)
    }
}

extension GabungSepihakTests {
    @Test(arguments: [
        ("GoPay", "Isi saldo GoPay Rp45.000 berhasil."), ("GoPay", "Top up Rp46.000 berhasil."),
        ("OVO", "Top Up OVO Cash Rp55.000 berhasil."), ("Gojek", "Isi saldo GoPay Rp48.000 berhasil."),
    ])
    func topUpDiEwalletDuaPocketTetapUangMasuk(app: String, isi: String) throws {
        // Jenis Pocket kedua tidak menentukan: app-nya yang e-wallet.
        let kedua = Pocket(nama: "Dompet Uji", jenis: .bank, saldoAwal: 0, urutan: 3)
        context.insert(kedua)
        for p in [ojek, kedua] {
            try KelolaPocket.aturAplikasi(Set(p.aplikasi.map(\.app)).union([app]), untuk: p, context)
        }
        try kirim(isi, app: app)
        let p = try #require(try context.fetch(FetchDescriptor<PerluDicek>()).first)
        #expect(p.jenis == .transfer && p.pocket == nil && p.pocketTujuan == nil)
        #expect(try Pencatat.pocketBoleh(untuk: p, tujuan: true, context)?.map(\.id) == [ojek.id, kedua.id])
        #expect(try Pencatat.pocketBoleh(untuk: p, tujuan: false, context) == nil)
    }

    @Test func biayaAdminAppDuaPocketDibatasi() throws {
        try tiapKali()
        let hasil = try kirim("Transfer ke Pihak Uji Rp27.000 berhasil. Biaya admin Rp2.500.")
        // Biayanya menempel: satu kartu, dan Pocket yang dipilih berlaku untuk keduanya.
        let p = try kartuDari(hasil)
        #expect(try Pencatat.pocketBoleh(untuk: p, tujuan: false, context)?.count == 2)
        #expect(try Pencatat.biaya(p, context)?.nominal == 2_500)
    }
}

extension GabungSepihakTests {
    /// Otomatis, diedit, atau lewat kartu: sesudah dipulihkan tidak pernah diganti otomatis.
    @Test(arguments: ["otomatis", "diedit", "kartu"])
    func sesudahDipulihkanSelaluLewatKartu(asal: String) throws {
        context.delete(tabungan)
        if asal == "kartu" {
            let p = try kartuDari(try kirim("Pembayaran Rp150.000 berhasil.", app: "Dompet Karangan"))
            p.pocket = bank
            try pilihLaluKonfirmasi(p, context)
        } else {
            try kirim(debit)
            if asal == "diedit" { try transaksi()[0].judul = "Sewa Uji" }
        }
        try context.save()
        try Cadangan.impor(try Cadangan.ekspor(context), context)
        let hasil = try kirim("Top up Rp150.000 dari Mandiri Harian berhasil.", app: "GoPay", menit: 1)
        _ = try kartuDari(hasil)
        #expect(try transaksi().map(\.jenis) == [.pengeluaran])
    }

    private func imporDengan(_ aplikasi: [[String: Any]]) throws {
        var isi = try #require(
            try JSONSerialization.jsonObject(with: try Cadangan.ekspor(context)) as? [String: Any])
        isi["aplikasi"] = aplikasi
        try Cadangan.impor(try JSONSerialization.data(withJSONObject: isi), context)
    }
    private func app(_ nama: String, _ p: Pocket) -> [String: Any] { ["namaApp": nama, "pocket": p.id.uuidString] }
    private func sambunganSekarang() throws -> [String] {
        try context.fetch(FetchDescriptor<AplikasiNotifikasi>()).map(\.app).sorted()
    }

    @Test func duaEjaanDisamakan() throws {
        #expect(throws: GalatCadangan.rusak) {
            try imporDengan([app("Livin' by Mandiri", bank), app("LIVIN' BY MANDIRI", bank)])
        }
        #expect(try sambunganSekarang() == ["GoPay", "Livin' by Mandiri"])
        // Ke Pocket berbeda: satu app dengan dua Pocket.
        try imporDengan([
            app("Dompet Karangan", bank), app("DOMPET KARANGAN", tabungan), app("🦊", bank), app("🐼", bank),
        ])
        #expect(try sambunganSekarang() == ["Dompet Karangan", "Dompet Karangan", "🐼", "🦊"])
    }

    @Test func barisAppSangatBanyakDitolak() throws {
        #expect(throws: GalatCadangan.rusak) {
            try imporDengan((0...1_000).map { app("App Uji \($0)", bank) })
        }
        #expect(try sambunganSekarang() == ["GoPay", "Livin' by Mandiri"])
    }
}

private let isiSaldoGoPay = "Isi saldo GoPay Rp150.000 berhasil."
