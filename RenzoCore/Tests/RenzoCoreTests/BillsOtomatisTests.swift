import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Pembayaran yang pasti milik satu Bills tercatat tanpa popup; selain itu tetap popup.
@MainActor struct BillsOtomatisTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank = Pocket(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000)
    let jam = Calendar.renzo.date(from: DateComponents(year: 2026, month: 10, day: 10, hour: 12))!
    let hari: TimeInterval = 86_400
    let app = "Livin' by Mandiri"
    let teks = "Pembayaran ke Listrik Uji Rp150.000 berhasil."

    init() throws {
        try RenzoStore.isiAwal(context)
        context.insert(bank)
        context.insert(AplikasiNotifikasi(namaApp: app, pocket: bank))
        try context.save()
    }

    @discardableResult private func bills(
        _ nama: String = "Listrik Uji", nominal: Int = 150_000, ulang: Ulang = .bulanan, kali: Int? = nil
    ) throws -> Bills {
        let kategori = try context.fetch(FetchDescriptor<Kategori>()).first { $0.jenis == .pengeluaran && $0.bisaDipilih }
        var isian = IsianBills(
            jenis: .bills, nama: nama, nominal: nominal, jatuhTempoPertama: jam, pocket: bank, kategori: kategori)
        isian.ulang = ulang
        isian.berakhirSetelah = kali
        return try KelolaBills.simpan(isian, context)
    }

    private func kirim(
        _ isi: String? = nil, app: String? = nil, judul: String = "Info", izin: Bool = true, selang: TimeInterval = 0
    ) throws -> [Pencatat.HasilCatat] {
        let (isi, app) = (isi ?? teks, app ?? self.app)
        let hasil = try #require(Pembaca.baca(judul: judul, isi: isi, app: app, diterima: jam + selang))
        return try Pencatat.catatOtomatis(hasil, judul: judul, isi: isi, app: app, izinKabar: izin, context)
    }

    private func transaksi() throws -> [Transaksi] {
        try context.fetch(FetchDescriptor<Transaksi>(sortBy: [SortDescriptor(\.tanggal)]))
    }

    private func popup(_ hasil: [Pencatat.HasilCatat]) -> PerluDicek? {
        if case .butuhKartu(let p) = hasil.first { p } else { nil }
    }

    @Test func pastiCocokLangsungLunas() throws {
        let b = try bills()
        guard case .tercatat(let t, _) = try kirim().first else { return #expect(Bool(false), "tidak tercatat") }
        #expect(t.bills === b && t.kategori === b.kategori && t.pocket === bank && t.judul == "Bayar Listrik Uji")
        #expect(Hitung.statusBills(b, jatuhTempo: jam, hariIni: jam) == .lunas)
        #expect(Hitung.saldo(bank) == 850_000 && Pencatat.lunasOtomatis(t))
        #expect(try Pencatat.ringkasanHasil(t, context) == "Rp 150.000 · Bank Uji")
        #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 0)
        // Notifikasi yang sama sekali lagi.
        #expect(try kirim().isEmpty)
        // Kabar kedua untuk pembayaran yang sama, waktunya beda: popup, bukan catatan kedua.
        #expect(popup(try kirim(selang: 60)) != nil)
        #expect(try transaksi().count == 1 && Hitung.saldo(bank) == 850_000)
    }

    @Test(arguments: [
        "duaBills", "nominal", "nama", "duaPocket", "bukanBukti", "gojek", "lunasLebihDulu", "kartuLama",
        "diketikSendiri", "uangMasuk", "tanpaNama",
    ])
    func satuSyaratKurangTetapPopup(kasus: String) throws {
        let b = try bills()
        var (isi, dari, selang): (String, String, TimeInterval) = (teks, app, 0)
        switch kasus {
        case "duaBills": try bills("Listrik Uji Dua")
        case "nominal": isi = "Pembayaran ke Listrik Uji Rp155.000 berhasil."
        case "nama": isi = "Pembayaran ke Provider Karangan Rp150.000 berhasil."
        case "duaPocket":
            let lain = Pocket(nama: "Bank Lain", jenis: .bank, saldoAwal: 0)
            context.insert(lain)
            context.insert(AplikasiNotifikasi(namaApp: app, pocket: lain))
        case "bukanBukti": isi = "Tagihan ke Listrik Uji Rp150.000 siap dibayar."
        case "gojek":
            dari = "Gojek"
            context.insert(AplikasiNotifikasi(namaApp: dari, pocket: bank))
        case "lunasLebihDulu":
            try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, context)
        case "kartuLama":
            context.insert(PerluDicek(sumber: .notifikasi, nominal: 150_000, jenis: .pengeluaran, judul: "Lama", tanggal: jam - hari, pocket: bank))
        case "diketikSendiri":
            context.insert(Transaksi(jenis: .pengeluaran, nominal: 150_000, judul: "Token", tanggal: jam - 2 * hari, pocket: bank))
        case "uangMasuk":
            let lain = Pocket(nama: "Bank Lain", jenis: .bank, saldoAwal: 0)
            context.insert(lain)
            context.insert(Transaksi(jenis: .pemasukan, nominal: 150_000, judul: "Masuk", tanggal: jam, pocket: lain))
        case "tanpaNama": isi = "Autodebet Rp150.000 telah didebet."
        default: break
        }
        try context.save()
        selang = 30
        let sebelum = try transaksi().count
        let hasil = try kirim(isi, app: dari, selang: selang)
        if case .tercatat = hasil.first { #expect(Bool(false), "tercatat otomatis: \(kasus)") }
        #expect(try transaksi().count == sebelum)
    }

    /// 65 kalimat pertama dari SE (No 33), sisanya tambahan: tidak satu pun bukti bayar pemilik.
    @Test(arguments: [
        "Sudah bayar ke Listrik Uji Rp150.000? Cek tagihanmu.",
        "Pembayaran ke Listrik Uji Rp150.000 sudah dibayar? Yuk cek.",
        "Pembayaran terakhir berhasil. Tagihan baru ke Listrik Uji Rp150.000.",
        "Pembayaran Rp150.000 ke Listrik Uji sudah dibayar pihak lain",
        "Payment of Rp150.000 to Listrik Uji was not successful.",
        "Payment of Rp150.000 to Listrik Uji is not yet successful",
        "Permintaan pembayaran Rp150.000 ke Listrik Uji sukses.",
        "Verifikasi berhasil untuk pembayaran Rp150.000 ke Listrik Uji.",
        "Login berhasil. Lanjutkan pembayaran Rp150.000 ke Listrik Uji.",
        "Jadwal pembayaran Rp150.000 ke Listrik Uji sukses.",
        "Pengaturan pembayaran Rp150.000 ke Listrik Uji berhasil.",
        "Pembayaran berkala Rp150.000 ke Listrik Uji berhasil aktif.",
        "Pembayaran rutin Rp150.000 ke Listrik Uji sukses mulai bulan depan.",
        "Reminder: payment of Rp150.000 to Listrik Uji. Last payment successful.",
        "Pengingat: pembayaran Rp150.000 ke Listrik Uji. Sudah bayar? Abaikan pesan ini.",
        "Pembayaran favorit ke Listrik Uji Rp150.000 berhasil tersimpan.",
        "Kode bayar Rp150.000 ke Listrik Uji sukses terbit.",
        "Promo! Pembayaran ke Listrik Uji Rp150.000 sukses dapat cashback Rp10.000.",
        "Tiap pembayaran Rp150.000 ke Listrik Uji berhasil, kamu dapat 1 kupon.",
        "ANI UJI sudah bayar Rp150.000 ke Listrik Uji.",
        "ANI UJI berhasil bayar Rp150.000 ke Listrik Uji pakai Jenius.",
        "ANI UJI minta kamu bayar Rp150.000 ke Listrik Uji. Permintaan sukses.",
        "Pengembalian pembayaran Rp150.000 ke Listrik Uji berhasil.",
        "Pembayaran Rp150.000 ke Listrik Uji berhasil. Dana sudah kami kembalikan.",
        "Pesan dari ANI UJI: Pembayaran ke Listrik Uji Rp150.000 berhasil",
        "Sudah bayar Listrik Uji Rp150.000? Bayar sekarang di Livin'.",
        "Udah bayar tagihan ke Listrik Uji Rp150.000 bulan ini?",
        "Tagihan Listrik Uji Rp150.000 sudah tersedia. Pembayaran berhasil bulan lalu.",
        "Tagihan ke Listrik Uji Rp150.000 bulan ini. Pembayaran bulan lalu berhasil.",
        "Pembayaran Rp150.000 ke Listrik Uji berhasil dibatalkan.",
        "Pembatalan pembayaran Rp150.000 ke Listrik Uji berhasil.",
        "Pembayaran Rp150.000 ke Listrik Uji dibatalkan. Saldo tidak terpotong.",
        "Pembayaran Rp150.000 ke Listrik Uji ditolak. Transaksi sebelumnya berhasil.",
        "Pembayaran Rp150.000 ke Listrik Uji kurang berhasil.",
        "Pembayaran Rp150.000 ke Listrik Uji unsuccessful.",
        "Pembayaran Rp150.000 ke Listrik Uji blm berhasil",
        "Pembayaran Rp150.000 ke Listrik Uji tak berhasil",
        "Pembayaran Rp150.000 ke Listrik Uji gak berhasil",
        "Pembayaran Rp150.000 ke Listrik Uji nggak berhasil, saldo ga terpotong",
        "Pembayaran Rp150.000 ke Listrik Uji belum dapat dinyatakan berhasil",
        "Pembayaran Rp150.000 ke Listrik Uji tidak bisa diproses. Pembayaran berhasil akan muncul di riwayat.",
        "Pembayaran Rp150.000 ke Listrik Uji sedang diproses. Dana telah dipotong.",
        "Pembayaran Rp150.000 ke Listrik Uji pending. Saldo terpotong.",
        "Permintaan pembayaran Rp150.000 ke Listrik Uji berhasil dikirim.",
        "Jadwal pembayaran Rp150.000 ke Listrik Uji berhasil disimpan.",
        "Autodebit Rp150.000 ke Listrik Uji berhasil.",
        "Your scheduled payment of Rp150.000 to Listrik Uji setup is successful.",
        "Pembayaran Rp150.000 ke Listrik Uji tanggal 10 besok. Pembayaran bulan lalu berhasil.",
        "Besok pembayaran Rp150.000 ke Listrik Uji. Kalau sudah dibayar, abaikan.",
        "Tagihan Listrik Uji Rp150.000 berhasil ditambahkan.",
        "Tagihan ke Listrik Uji Rp150.000 berhasil tersimpan.",
        "Nomor virtual account Listrik Uji Rp150.000 berhasil terbuat.",
        "Cashback Rp150.000 berhasil! Bayar ke Listrik Uji sekarang.",
        "Cicil pembayaran Rp150.000 ke Listrik Uji 0%. Sudah bayar 3x gratis 1x.",
        "Setiap pembayaran sukses Rp150.000 ke Listrik Uji dapat poin.",
        "Pembayaran Rp150.000 ke Listrik Uji oleh ANI UJI berhasil.",
        "Split bill: ANI UJI sudah bayar Rp150.000 ke Listrik Uji.",
        "Limit pembayaran Rp150.000 ke Listrik Uji berhasil naik.",
        "Pembayaran Rp150.000 ke Listrik Uji berhasil dikembalikan.",
        "Reversal pembayaran Rp150.000 ke Listrik Uji berhasil.",
        "Transfer masuk Rp1 dari ANI UJI. Berita: pembayaran Rp150.000 ke Listrik Uji berhasil.",
        "ANI UJI mengirim pesan: Pembayaran Rp150.000 ke Listrik Uji berhasil.",
        "Dana masuk dari Pembayaran Rp150.000 ke Listrik Uji berhasil",
        "Kamu terima Rp1 dari ANI UJI \"Pembayaran Rp150.000 ke Listrik Uji berhasil\"",
        "Permintaan transfer dari ANI UJI. Catatan: sudah bayar Rp150.000 ke Listrik Uji",
        "Tagihan ke Listrik Uji Rp150.000 siap dibayar.",
        "Pembayaran ke Listrik Uji Rp150.000 harus segera dibayar.",
        "Pembayaran ke Listrik Uji Rp150.000 berhasil dijadwalkan.",
        "Kamu bisa bayar Rp150.000 ke Listrik Uji, dijamin sukses.",
        "Pembayaran Rp150.000 ke Listrik Uji akan berhasil",
        "Pembayaran Rp150.000 ke Listrik Uji sudah dibayar sebagian",
        "Contoh: pembayaran Rp150.000 ke Listrik Uji berhasil",
        "Pembayaran Rp150.000 ke Listrik Uji will be successful",
        "Transaksi uji coba Rp150.000 ke Listrik Uji berhasil.",
        "Kamu punya tagihan Rp150.000 ke Listrik Uji yang sudah dibayar teman.",
    ])
    func pengingatTagihanTidakMelunasi(isi: String) throws {
        try bills()
        guard let hasil = Pembaca.baca(judul: "Info", isi: isi, app: app, diterima: jam) else { return }
        _ = try Pencatat.catatOtomatis(hasil, judul: "Info", isi: isi, app: app, izinKabar: true, context)
        #expect(try transaksi().isEmpty)
    }

    @Test(arguments: [
        "Pembayaran Rp150.000 ke Listrik Uji berhasil.",
        "Pembayaran Listrik Uji Rp150.000 berhasil",
        "Rekening kamu telah didebet Rp150.000 untuk Listrik Uji",
        "Payment of Rp150.000 to Listrik Uji was successful",
    ])
    func buktiBayarTetapOtomatis(isi: String) throws {
        try bills()
        guard case .tercatat = try kirim(isi).first else { return #expect(Bool(false), "masih popup") }
    }

    @Test func bulanPertamaPopupBulanKeduaOtomatis() throws {
        let b = try bills("Listrik Rumah")
        let p = try #require(popup(try kirim()))
        try Pencatat.konfirmasi(p, context)
        let pertama = try #require(try transaksi().first)
        #expect(pertama.bills === b && !Pencatat.lunasOtomatis(pertama))
        guard case .tercatat = try kirim(selang: 31 * hari).first else { return #expect(Bool(false), "masih popup") }
        #expect(try transaksi().count == 2 && Hitung.saldo(bank) == 700_000)
    }

    /// Juga bila yang cocok nama Bills sendiri, yang tidak bisa dilupakan.
    @Test func sesudahLepasPopupLagi() throws {
        try bills()
        _ = try kirim()
        try KelolaBills.lepas(try #require(try transaksi().first), context)
        #expect(try kirim().isEmpty)
        #expect(popup(try kirim(selang: 60)) != nil)
        for p in try context.fetch(FetchDescriptor<PerluDicek>()) { try Pencatat.lewati(p, context) }
        #expect(popup(try kirim(selang: 31 * hari)) != nil)
        #expect(try transaksi().count == 1)
    }

    @Test func biayaAdminIkutTercatat() throws {
        try bills()
        let isi = "Pembayaran ke Listrik Uji Rp150.000 berhasil. Biaya admin Rp2.500."
        guard case .tercatat(let t, _) = try kirim(isi).first else { return #expect(Bool(false), "tidak tercatat") }
        #expect(try Pencatat.ringkasanHasil(t, context) == "Rp 150.000 · Bank Uji · Biaya admin Rp 2.500")
        #expect(try transaksi().count == 2 && Hitung.saldo(bank) == 847_500)
    }

    @Test(arguments: ["Permintaan uang", "Pengingat", "Pesan baru"])
    func judulIkutDinilai(judul: String) throws {
        try bills()
        _ = try kirim(judul: judul)
        #expect(try transaksi().isEmpty)
    }

    /// E-wallet meneruskan teks orang lain (No 34).
    @Test(arguments: ["GoPay", "DANA", "OVO", "ShopeePay", "LinkAja"])
    func ewalletSelaluPopup(app: String) throws {
        try bills()
        context.insert(AplikasiNotifikasi(namaApp: app, pocket: bank))
        try context.save()
        _ = try kirim(app: app)
        #expect(try transaksi().isEmpty)
    }

    /// Tanpa izin notifikasi tidak ada kabar Lunas, jadi popup (No 37).
    @Test func tanpaIzinKabarPopup() throws {
        try bills()
        #expect(popup(try kirim(izin: false)) != nil)
        #expect(try transaksi().isEmpty)
    }

    /// No 35: dihapus atau dilepas, berikutnya bertanya; dikonfirmasi sekali, lalu otomatis lagi.
    @Test(arguments: ["hapus", "lepasLaluHapus", "dieditLaluHapus", "dipulihkanLaluHapus"])
    func sesudahDikoreksiBertanyaDulu(cara: String) throws {
        let b = try bills()
        _ = try kirim()
        var t = try #require(try transaksi().first)
        if cara == "dieditLaluHapus" { t.judul = "Judul Lain" }
        if cara == "dipulihkanLaluHapus" {
            try Cadangan.impor(try Cadangan.ekspor(context), context)
            t = try #require(try transaksi().first)
        }
        if cara == "lepasLaluHapus" { try KelolaBills.lepas(t, context) }
        _ = try Pencatat.hapusTransaksi(t, context)
        let p = try #require(popup(try kirim(selang: 31 * hari)))
        try Pencatat.konfirmasi(p, context)
        #expect(try transaksi().map { $0.bills?.id } == [b.id] || cara == "dipulihkanLaluHapus")
        guard case .tercatat = try kirim(selang: 61 * hari).first else { return #expect(Bool(false), "masih popup") }
    }

    /// Undo penghapusan lain tidak mencabut tanda dari koreksi sebelumnya.
    @Test func undoTidakMencabutTanda() throws {
        try bills()
        _ = try kirim()
        _ = try Pencatat.hapusTransaksi(try #require(try transaksi().first), context)
        try #require(Urungan.terakhir).kembalikan(context)
        #expect(popup(try kirim(selang: 31 * hari)) != nil)
    }

    @Test func tinggalSatuKali() throws {
        let b = try bills(kali: 1)
        _ = try kirim()
        #expect(try transaksi().first?.bills === b)
        #expect(popup(try kirim(selang: 31 * hari)) != nil)
        #expect(try transaksi().count == 1)
    }

    /// Tempo berikutnya sudah dekat: kabar yang menyusul tidak melunasinya.
    @Test func tempoHarianTidakDilunasiDuaKali() throws {
        try bills(ulang: .harian)
        _ = try kirim()
        #expect(popup(try kirim(selang: 3_600)) != nil)
        #expect(try transaksi().count == 1)
    }

    @Test func pengenalYangDipilihMembuatPocketPasti() throws {
        try PengenalPocket.$suite.withValue("uji-bills-otomatis-\(UUID().uuidString)") {
            try bills()
            let lain = Pocket(nama: "Bank Lain", jenis: .bank, saldoAwal: 0)
            context.insert(lain)
            context.insert(AplikasiNotifikasi(namaApp: app, pocket: lain))
            try context.save()
            let isi = "Pembayaran dari Kantong Uji ke Listrik Uji Rp150.000 berhasil."
            let hasil = try #require(Pembaca.baca(judul: "Info", isi: isi, app: app, diterima: jam))
            PengenalPocket.ingat(try #require(hasil.pengenal), app: app, bank)
            guard case .tercatat = try kirim(isi).first else { return #expect(Bool(false), "masih popup") }
        }
    }

    // MARK: Tanpa nama penerima

    private let debit = "Dana Rp 150.000,00 didebit dari rek. ****1234."
    private let ekor = " Login ke Livin' by Mandiri untuk cek Mutasi Transaksi."

    private func otomatis(_ hasil: [Pencatat.HasilCatat]) -> Bool { if case .tercatat = hasil.first { true } else { false } }

    @Test(arguments: [
        "Dana Rp 150.000,00 didebit dari rek. ****1234.",
        "Dana sebesar Rp150.000 didebet dari rekening ****1234.",
        "Dana Rp 150.000,00 didebit dari rek. ****1234. Login ke Livin' by Mandiri untuk cek Mutasi Transaksi.",
    ])
    func debitTanpaNamaLangsungLunas(isi: String) throws {
        let b = try bills()
        #expect(otomatis(try kirim(isi)))
        let t = try #require(try transaksi().first)
        #expect(t.bills === b && t.namaTerbaca == nil && Pencatat.lunasOtomatis(t) && Hitung.saldo(bank) == 850_000)
    }

    @Test(arguments: [-1, 3])
    func debitDiTepiJendela(selang: Int) throws {
        try bills()
        #expect(otomatis(try kirim(debit, selang: Double(selang) * hari)))
    }

    @Test(arguments: [
        "susunan", "tambahan", "judul", "nominal", "duaBills", "terlaluAwal", "terlaluLambat", "duaPocket", "ewallet",
        "tanpaIzin", "tanya", "diketikSendiri", "kartuLama", "uangMasuk", "lunasLebihDulu",
    ])
    func debitTanpaNamaSatuSyaratKurang(kasus: String) throws {
        let b = try bills()
        var (isi, dari, judul, izin, selang) = (debit, app, "Info", true, 30.0)
        switch kasus {
        case "susunan": isi = "Rekening kamu telah didebet Rp150.000."
        case "tambahan": isi = debit + " Transaksi lain menyusul."
        case "judul": judul = "Pengingat"
        case "nominal": isi = "Dana Rp 150.500,00 didebit dari rek. ****1234."
        case "duaBills": try bills("Air Uji")
        case "terlaluAwal": selang = -2 * hari
        case "terlaluLambat": selang = 4 * hari
        case "duaPocket":
            let lain = Pocket(nama: "Bank Lain", jenis: .bank, saldoAwal: 0)
            context.insert(lain)
            context.insert(AplikasiNotifikasi(namaApp: app, pocket: lain))
        case "ewallet":
            dari = "DANA"
            context.insert(AplikasiNotifikasi(namaApp: dari, pocket: bank))
        case "tanpaIzin": izin = false
        case "tanya":
            _ = try kirim(debit)
            _ = try Pencatat.hapusTransaksi(try #require(try transaksi().first), context)
            selang = 31 * hari
        case "diketikSendiri":
            context.insert(Transaksi(jenis: .pengeluaran, nominal: 150_000, judul: "Token", tanggal: jam - 2 * hari, pocket: bank))
        case "kartuLama":
            context.insert(PerluDicek(sumber: .notifikasi, nominal: 150_000, jenis: .pengeluaran, judul: "Lama", tanggal: jam - hari, pocket: bank))
        case "uangMasuk":
            let lain = Pocket(nama: "Bank Lain", jenis: .bank, saldoAwal: 0)
            context.insert(lain)
            context.insert(Transaksi(jenis: .pemasukan, nominal: 150_000, judul: "Masuk", tanggal: jam, pocket: lain))
        case "lunasLebihDulu": try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, context)
        default: break
        }
        try context.save()
        let sebelum = try transaksi().count
        #expect(!otomatis(try kirim(isi, app: dari, judul: judul, izin: izin, selang: selang)))
        #expect(try transaksi().count == sebelum)
    }

    /// Pindah uang yang nominalnya kebetulan sama: debit yang datang lebih dulu melunasi Bills, uang masuknya popup.
    @Test(arguments: [true, false])
    func pindahSenominalDenganBills(debitDulu: Bool) throws {
        try bills()
        let jago = Pocket(nama: "Jago Uji", jenis: .bank, saldoAwal: 0)
        context.insert(jago)
        context.insert(AplikasiNotifikasi(namaApp: "Jago", pocket: jago))
        try context.save()
        let masuk = "Kamu menerima transfer Rp150.000."
        if debitDulu {
            #expect(otomatis(try kirim(debit)))
            let p = try #require(popup(try kirim(masuk, app: "Jago", selang: 10)))
            #expect(p.jenis == .pemasukan)
        } else {
            _ = try kirim(masuk, app: "Jago")
            #expect(!otomatis(try kirim(debit, selang: 10)))
            #expect(try transaksi().isEmpty)
        }
    }

    // MARK: Kalimat Inggris Jago

    private func jagoBills(_ nama: String) throws {
        try bills(nama)
        context.insert(AplikasiNotifikasi(namaApp: "Jago", pocket: bank))
        try context.save()
    }

    @Test(arguments: ["Listrik Uji", "Toko Pengingat"], ["", " Need help? Contact Tanya Jago at 1500 746."])
    func jagoBernamaLangsungLunas(nama: String, ekor: String) throws {
        try jagoBills(nama)
        #expect(otomatis(try kirim("You've transferred Rp150.000 to \(nama)." + ekor, app: "Jago", judul: "Jago")))
    }

    @Test(arguments: [
        "You've transferred Rp150.000 to Listrik Uji failed.",
        "You've transferred Rp150.000 to Listrik Uji. It was reversed.",
        "Have you transferred Rp150.000 to Listrik Uji?",
        "You've requested Rp150.000 to Listrik Uji.",
        "Payment of Rp150.000 to Listrik Uji. Need help? Contact Tanya Jago at 1500 746.",
    ])
    func inggrisLainTetapPopup(isi: String) throws {
        try jagoBills("Listrik Uji")
        if Pembaca.baca(judul: "Jago", isi: isi, app: "Jago", diterima: jam) != nil {
            _ = try kirim(isi, app: "Jago", judul: "Jago")
        }
        #expect(try transaksi().isEmpty)
    }

    /// "Kembali" di nama penerima membuat arahnya ragu di pembaca: bertanya, bukan menebak.
    @Test func namaBerkataKembaliBertanya() throws {
        try jagoBills("Kos Kembali Jaya")
        _ = try kirim("You've transferred Rp150.000 to Kos Kembali Jaya.", app: "Jago", judul: "Jago")
        #expect(try transaksi().isEmpty)
    }

    @Test func susunanJagoDariAppLainPopup() throws {
        try bills()
        #expect(!otomatis(try kirim("You've transferred Rp150.000 to Listrik Uji.")))
    }

}
