import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct BillsSatuTests {
    let context: ModelContext
    let bank: Pocket
    let kategori: Kategori
    let jam = Date.now - 20 * 86_400
    let hari: TimeInterval = 86_400

    init() throws {
        context = try wadahUji().mainContext
        try RenzoStore.isiAwal(context, penanda: UserDefaults(suiteName: "uji-bills-\(UUID().uuidString)")!)
        bank = Pocket(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000)
        context.insert(bank)
        kategori = try #require(
            try context.fetch(FetchDescriptor<Kategori>()).first { $0.jenis == .pengeluaran && $0.bisaDipilih })
    }

    private func bills(
        _ nama: String = "Musik Uji", _ nominal: Int = 50_000, kali: Int? = nil, sudah: Int = 0
    ) throws -> Bills {
        return try KelolaBills.simpan(
            IsianBills(
                jenis: .bills, nama: nama, nominal: nominal, jatuhTempoPertama: jam, pocket: bank, kategori: kategori,
                berakhirSetelah: kali, sudahDibayarAwal: sudah), context)
    }

    private func kartu(_ nominal: Int, _ nama: String? = nil, selang: Double = 0, app: String = "Bank Uji") throws -> PerluDicek {
        let p = PerluDicek(
            sumber: .notifikasi, nominal: nominal, jenis: .pengeluaran, judul: "Bayar", tanggal: jam + selang * hari,
            pocket: bank)
        context.insert(p)
        p.namaTerbaca = nama
        p.namaApp = app
        p.kategori = kategori
        try context.save()
        return p
    }

    private func jumlah() throws -> Int { try context.fetchCount(FetchDescriptor<Transaksi>()) }

    @Test func billsBaruBayarSendiri() throws {
        #expect(try bills().otomatis == false)
    }

    @Test func nominalBedaNamaSamaMelunasiDanMengubahNominalBills() throws {
        let b = try bills()
        let t = try Pencatat.konfirmasi(try kartu(55_000, "Musik Uji"), context)
        #expect(t.bills?.id == b.id && b.nominal == 55_000 && t.nominalBillsSebelum == 50_000)
        try KelolaBills.lepas(t, context)
        #expect(t.bills == nil && t.jatuhTempoDibayar == nil && b.nominal == 50_000)
        #expect(Hitung.statusBills(b, jatuhTempo: jam, hariIni: jam) != .lunas)
    }

    // Lebih dari 7 hari sesudah jatuh tempo masih dikenali selama tampil Terlewat (No 254, BillsTerlewatTests).
    @Test(arguments: [(60_001, 0.0), (50_000, -4.0)])
    func diLuarBatasPopupBiasa(nominal: Int, selang: Double) throws {
        _ = try bills()
        #expect(try Pencatat.konfirmasi(try kartu(nominal, "Musik Uji", selang: selang), context).bills == nil)
    }

    @Test func namaDiingatDipakaiDanDilupakanSaatLepas() throws {
        let b = try bills()
        // Nama lain tidak mengisi dari Bills (No 256): diingat saat pemilik menautkannya sendiri.
        let t = try Pencatat.konfirmasi(try kartu(50_000, "TOKO.KARANGAN"), context)
        #expect(t.bills == nil && b.namaDiingat == nil)
        #expect(try KelolaBills.hubungkanPembayaran(t, ke: b, jatuhTempo: jam, context))
        #expect(b.namaDiingat == "TOKO.KARANGAN")
        #expect(KelolaBills.cocokIsi(b, 55_000, nama: "toko.karangan", chat: false))
        #expect(!KelolaBills.cocokIsi(b, 55_000, nama: "toko.karangan", chat: true))
        try KelolaBills.lepas(t, context)
        #expect(b.namaDiingat == nil)
        KelolaBills.ingat("REK 12345", b)
        #expect(b.namaDiingat == nil)
    }

    @Test func gantiKategoriBerartiBukanBillsItu() throws {
        let b = try bills()
        let p = try kartu(50_000)
        try Pencatat.isiDariBills(p, context)
        #expect(p.judul == "Bayar Musik Uji")
        let lain = try #require(
            try context.fetch(FetchDescriptor<Kategori>()).first {
                $0.jenis == .pengeluaran && $0.bisaDipilih && $0 !== b.kategori && $0.subAktif.isEmpty
            })
        try Pencatat.pilihKategori(lain, untuk: p, context)
        #expect(try Pencatat.billsCocok(p, context) == nil && p.judul != "Bayar Musik Uji")
        // Dipilih lagi ke Kategori Bills: tersambung lagi.
        try Pencatat.pilihKategori(try #require(b.kategori), untuk: p, context)
        #expect(try Pencatat.billsCocok(p, context)?.id == b.id && p.judul == "Bayar Musik Uji")
        try Pencatat.pilihKategori(lain, untuk: p, context)
        let t = try Pencatat.konfirmasi(p, context)
        #expect(t.bills == nil && b.namaDiingat == nil && b.nominal == 50_000)
        #expect(Hitung.statusBills(b, jatuhTempo: jam, hariIni: jam) != .lunas)
    }

    /// "Sudah"/"Tandai lunas" lalu notifikasinya: nominal sama ("Sama, lewati" biasa) atau beda ("Sama, ganti").
    @Test func sesudahTandaiLunasSamaGantiNominal() throws {
        let b = try bills()
        let lunas = try #require(try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, context))
        #expect(try Pencatat.nominalDiganti(try kartu(50_000, selang: 1), context) == nil)
        let p = try kartu(55_000, "Musik Uji", selang: 1)
        #expect(try Pencatat.mirip(p, context)?.id == lunas.id)
        #expect(try Pencatat.nominalDiganti(p, context)?.id == lunas.id)
        #expect(try Pencatat.gantiNominal(p, context)?.id == lunas.id)
        #expect(try jumlah() == 1 && lunas.nominal == 55_000 && b.nominal == 55_000)
    }

    @Test func sesudahTandaiLunasBedaSimpanTanpaKaitan() throws {
        let b = try bills()
        try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, context)
        let p = try kartu(55_000, "Musik Uji", selang: 1)
        _ = try Pencatat.mirip(p, context)
        let t = try Pencatat.konfirmasi(p, context)
        #expect(t.bills == nil && b.nominal == 50_000)
        #expect(try jumlah() == 2)
    }

    /// "Sudah" ditekan selagi popup menunggu: tidak dicatat diam-diam.
    @Test func dilunasiSelagiPopupMenunggu() throws {
        let b = try bills()
        let p = try kartu(50_000)
        #expect(try Pencatat.billsCocok(p, context)?.id == b.id)
        try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, context)
        #expect(throws: GalatCatat.miripBills) { try Pencatat.konfirmasi(p, context) }
        #expect(try jumlah() == 1)
    }

    /// QA 149: yang pertama belum dipilih Pocket-nya, yang kedua tetap Mirip.
    @Test func menungguTanpaPocketTetapMirip() throws {
        let pertama = try kartu(33_000, "Warung Uji")
        pertama.pocket = nil
        pertama.dibuat = .now - 60
        let kedua = try kartu(33_000, "Warung Uji")
        #expect(try Pencatat.miripMenunggu(kedua, context)?.id == pertama.id)
        // Sebaliknya juga: yang kedua belum ber-Pocket.
        pertama.pocket = bank
        kedua.pocket = nil
        #expect(try Pencatat.miripMenunggu(kedua, context)?.id == pertama.id)
        pertama.namaApp = "App Lain"
        #expect(try Pencatat.miripMenunggu(kedua, context) == nil)
    }

    @Test func gojekTidakMenggantiNominal() throws {
        let b = try bills()
        try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, context)
        #expect(try Pencatat.nominalDiganti(try kartu(55_000, "Musik Uji", app: "Gojek"), context) == nil)
    }

    @Test func sudahTermasukDiSaldo() throws {
        let b = try bills()
        try KelolaPocket.sesuaikanSaldo(bank, menjadi: 900_000, tanggal: jam, context)
        #expect(try KelolaBills.perluTanyaSaldo(b, jatuhTempo: jam, context))
        let t = try #require(
            try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, termasukDiSaldo: true, context))
        #expect(Hitung.saldo(bank) == 900_000)
        let penyeimbang = try #require(KelolaBills.penyeimbang(t))
        #expect(KelolaBills.pembayaran(penyeimbang: penyeimbang, context)?.id == t.id)
        #expect(throws: GalatCatat.penyeimbang) { try Pencatat.hapusTransaksi(penyeimbang, context) }
        #expect(throws: GalatCatat.penyeimbang) { try Pencatat.periksaUbah(penyeimbang, jenis: .penyesuaian, nominal: 1) }
        t.nominal = 60_000
        Pencatat.samakanPenyeimbang(t)
        #expect(Hitung.saldo(bank) == 900_000)
        #expect(try Pencatat.hapusTransaksi(t, context).count == 2)
        #expect(Hitung.saldo(bank) == 900_000)
    }

    @Test func dariDuaBelasKeSelesai() throws {
        let b = try bills(kali: 13, sudah: 12)
        #expect(Hitung.jumlahDibayar(b) == 12 && !Hitung.selesai(b))
        let t = try #require(try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, context))
        #expect(Hitung.jumlahDibayar(b) == 13 && Hitung.selesai(b))
        let periode = Periode(tanggalMulai: 1, memuat: .now)
        #expect(Hitung.billsBelumLunas([b], di: periode) == 0 && Hitung.ringkasBills(b, di: periode).isEmpty)
        #expect(Kabar.jadwal([b]).isEmpty)
        #expect(Hitung.statusBills(b, jatuhTempo: jam + 40 * hari, hariIni: .now) == .lunas)
        _ = Hitung.jatuhTempoBerikutnya(b, sejak: .now)
        _ = try Pencatat.hapusTransaksi(t, context)
        #expect(Hitung.jumlahDibayar(b) == 12 && !Hitung.selesai(b))
    }

    @Test func jumlahBayarDanSudahDibayar() throws {
        #expect(throws: GalatBills.sudahDibayarTidakSah) { _ = try bills(kali: 12, sudah: 12) }
        let b = try bills(kali: 13, sudah: 12)
        let isian = { (kali: Int) in
            IsianBills(
                jenis: .bills, nama: b.nama, nominal: b.nominal, jatuhTempoPertama: jam, pocket: bank,
                kategori: b.kategori, berakhirSetelah: kali, sudahDibayarAwal: 12)
        }
        #expect(throws: GalatBills.jumlahBayarTidakSah) { _ = try KelolaBills.simpan(isian(11), ke: b, context) }
        #expect(Hitung.selesai(try KelolaBills.simpan(isian(12), ke: b, context)))
    }

    @Test(arguments: ["bukan penyesuaian", "ganda", "nomor"])
    func cadanganDitolak(kasus: String) throws {
        let b = try bills()
        let t = try #require(
            try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, termasukDiSaldo: true, context))
        switch kasus {
        case "bukan penyesuaian": t.kompensasi = t.id
        case "ganda":
            let lain = Transaksi(jenis: .pengeluaran, nominal: 1_000, judul: "Lain", tanggal: jam, pocket: bank)
            context.insert(lain)
            lain.kompensasi = t.kompensasi
        default: b.namaDiingat = "REK 1234567"
        }
        try context.save()
        let data = try Cadangan.ekspor(context, otomatis: false)
        #expect(throws: GalatCadangan.rusak) { try Cadangan.impor(data, try wadahUji().mainContext) }
    }
}
