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

    private func kirim(_ isi: String? = nil, app: String? = nil, selang: TimeInterval = 0) throws -> [Pencatat.HasilCatat] {
        let (isi, app) = (isi ?? teks, app ?? self.app)
        let hasil = try #require(Pembaca.baca(judul: "Info", isi: isi, app: app, diterima: jam + selang))
        return try Pencatat.catatOtomatis(hasil, judul: "Info", isi: isi, app: app, context)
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

    @Test(arguments: [
        "Tagihan ke Listrik Uji Rp150.000 siap dibayar.",
        "Pembayaran ke Listrik Uji Rp150.000 harus segera dibayar.",
        "Pembayaran ke Listrik Uji Rp150.000 belum berhasil.",
        "Pembayaran ke Listrik Uji Rp150.000 akan didebet besok.",
        "Pembayaran ke Listrik Uji Rp150.000 berhasil dibuat, mohon dibayar.",
        "Pembayaran ke Listrik Uji Rp150.000 berhasil dijadwalkan.",
        "Pembayaran ke Listrik Uji Rp150.000 berhasil dibuat.",
    ])
    func pengingatTagihanTidakMelunasi(isi: String) throws {
        try bills()
        guard let hasil = Pembaca.baca(judul: "Info", isi: isi, app: app, diterima: jam) else { return }
        _ = try Pencatat.catatOtomatis(hasil, judul: "Info", isi: isi, app: app, context)
        #expect(try transaksi().isEmpty)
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
}
