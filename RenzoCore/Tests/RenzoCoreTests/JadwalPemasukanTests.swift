import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct JadwalPemasukanTests {
    let suite = "uji-pemasukan-\(UUID().uuidString)"
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank: Pocket
    let kategori: Kategori
    let hariIni = Calendar.renzo.siang(.now)

    init() throws {
        let context = wadah.mainContext
        try RenzoStore.isiAwal(context)
        bank = try KelolaPocket.buat(
            nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Jago"], context)
        kategori = try #require(try KelolaKategori.penampung(.pemasukan, context))
    }

    fileprivate func geser(_ hari: Int) -> Date { Calendar.renzo.date(byAdding: .day, value: hari, to: hariIni)! }

    fileprivate func jadwal(
        _ nama: String = "Gaji Uji", _ nominal: Int = 5_000_000, _ tanggal: Date? = nil,
        jenis: JenisBills = .pemasukan
    ) throws -> Bills {
        try KelolaBills.simpan(
            IsianBills(
                jenis: jenis, nama: nama, nominal: nominal, jatuhTempoPertama: tanggal ?? hariIni, pocket: bank,
                kategori: jenis == .pemasukan ? kategori : try KelolaKategori.penampung(.pengeluaran, context)),
            context)
    }

    private func kartu(_ nominal: Int, _ jenis: JenisTransaksi, nama: String? = nil) throws -> PerluDicek {
        let p = PerluDicek(
            sumber: .notifikasi, nominal: nominal, jenis: jenis, judul: "Uji", tanggal: hariIni, pocket: bank,
            kategori: try KelolaKategori.penampung(jenis == .pemasukan ? .pemasukan : .pengeluaran, context),
            namaTerbaca: nama)
        context.insert(p)
        try context.save()
        return p
    }

    @Test(arguments: [(Ulang.mingguan, 4), (.mingguan, 6), (.harian, 1)])
    func uangTerlambatDipindahKeTanggalLama(ulang: Ulang, terlambat: Int) throws {
        let b = try jadwal("Gaji Uji", 5_000_000, geser(-terlambat))
        b.ulang = ulang
        let p = try kartu(5_000_000, .pemasukan, nama: "Gaji Uji")
        let t = try #require(try Pencatat.konfirmasi(p, context))
        #expect(t.bills === b && t.jatuhTempoDibayar != geser(-terlambat))
        let saldo = Hitung.saldo(bank)
        let berikutnya = try #require(t.jatuhTempoDibayar)

        let calon = try KelolaBills.calonPembayaran(b, jatuhTempo: geser(-terlambat), context)
        #expect(calon.first === t)
        #expect(try KelolaBills.hubungkanPembayaran(t, ke: b, jatuhTempo: geser(-terlambat), context))
        #expect(t.jatuhTempoDibayar == geser(-terlambat))
        #expect(Hitung.statusBills(b, jatuhTempo: berikutnya, hariIni: .now) != .lunas)
        #expect(Hitung.saldo(bank) == saldo)
        #expect(try context.fetchCount(FetchDescriptor<Transaksi>()) == 1)
        // Sudah di tanggalnya: tidak bisa ditarik ke tanggal yang sama atau sesudahnya.
        #expect(try KelolaBills.calonPembayaran(b, jatuhTempo: geser(-terlambat), context).isEmpty)
    }

    @Test func gantiJenisMelepasDariJadwal() throws {
        for jenis in [JenisBills.pemasukan, .bills] {
            let b = try jadwal("Uji \(jenis)", 100_000, jenis: jenis)
            let t = try #require(try KelolaBills.tandaiLunas(b, jatuhTempo: hariIni, context))
            try Pencatat.periksaUbah(t, jenis: t.jenis, nominal: t.nominal)
            #expect(t.bills === b)
            try Pencatat.periksaUbah(t, jenis: .transfer, nominal: t.nominal)
            #expect(t.bills == nil && t.jatuhTempoDibayar == nil)
            #expect(Hitung.statusBills(b, jatuhTempo: hariIni, hariIni: .now) != .lunas)
        }
    }

    @Test(arguments: [JenisBills.pemasukan, .bills])
    func diubahJadiSekaliMemakaiTanggalDiForm(jenis: JenisBills) throws {
        let awal = geser(-70)
        let b = try jadwal("Uji", 100_000, awal, jenis: jenis)
        let kalender = Calendar.renzo
        let tampil = try #require(kalender.date(byAdding: .month, value: 2, to: awal))
        try KelolaBills.simpan(
            IsianBills(
                jenis: jenis, nama: "Uji", nominal: 100_000, jatuhTempoPertama: tampil, pocket: bank, kategori: b.kategori,
                berakhirSetelah: 1),
            ke: b, tempoDiedit: tampil, context)
        #expect(kalender.isDate(b.jatuhTempoPertama, inSameDayAs: tampil))
    }

    @Test func pilihKategoriUangMasukTidakMemakaiBayar() throws {
        _ = try jadwal()
        let p = try kartu(5_000_000, .pemasukan, nama: "Gaji Uji")
        try Pencatat.pilihKategori(kategori, untuk: p, context)
        #expect(p.judul == "Gaji Uji")
    }

    @Test func berulangYangSudahTercatatTidakBisaJadiSekali() throws {
        let b = try jadwal("Uji", 100_000, geser(-40))
        _ = try KelolaBills.tandaiLunas(b, jatuhTempo: geser(-40), context)
        #expect(throws: GalatBills.jumlahBayarTidakSah) {
            try KelolaBills.simpan(
                IsianBills(
                    jenis: .pemasukan, nama: "Uji", nominal: 100_000, jatuhTempoPertama: geser(0), pocket: bank,
                    kategori: kategori, berakhirSetelah: 1),
                ke: b, context)
        }
    }

    private func angka() throws -> [String] {
        let semua = try context.fetch(FetchDescriptor<Transaksi>())
        let bills = try context.fetch(FetchDescriptor<Bills>())
        let periode = Periode(tanggalMulai: 1, memuat: hariIni)
        let total = Hitung.total(semua, di: periode)
        return [
            "\(Hitung.saldo(bank))", "\(total)", "\(Hitung.billsBelumLunas(bills, di: periode))",
            "\(Hitung.perBulan(bills))", "\(Hitung.perKategori(semua, jenis: .pemasukan, di: periode).map(\.total))",
            "\(try context.fetchCount(FetchDescriptor<Budget>()))",
            String(decoding: try Cadangan.csv(context), as: UTF8.self),
        ]
    }

    @Test func jadwalYangBelumMasukTidakMengubahAngkaApaPun() throws {
        _ = try jadwal("Listrik Uji", 200_000, jenis: .bills)
        let sebelum = try angka()
        _ = try jadwal()
        _ = try jadwal("Bonus Uji", 1_000_000, geser(-3))
        #expect(try angka() == sebelum)
        let bills = try context.fetch(FetchDescriptor<Bills>())
        #expect(Hitung.belumMasuk(bills, di: Periode(tanggalMulai: 1, memuat: hariIni)) >= 5_000_000)
    }

    @Test func arahTidakPernahTertukar() throws {
        let gaji = try jadwal("Sama Uji", 300_000)
        let tagihan = try jadwal("Sama Uji", 300_000, jenis: .bills)
        let keluar = try Pencatat.konfirmasi(try kartu(300_000, .pengeluaran, nama: "Sama Uji"), context)
        #expect(keluar.bills === tagihan)
        let masuk = try Pencatat.konfirmasi(try kartu(300_000, .pemasukan, nama: "Sama Uji"), context)
        #expect(masuk.bills === gaji)
        context.delete(masuk)
        try context.save()
        #expect(try !KelolaBills.hubungkanPembayaran(keluar, ke: gaji, jatuhTempo: hariIni, context))
        #expect(try KelolaBills.calonPembayaran(gaji, jatuhTempo: hariIni, context).isEmpty)
    }

    @Test func kategoriHarusSearah() throws {
        #expect(throws: GalatBills.kategoriKosong) {
            try KelolaBills.simpan(
                IsianBills(
                    jenis: .pemasukan, nama: "Salah", nominal: 1, jatuhTempoPertama: hariIni, pocket: bank,
                    kategori: try KelolaKategori.penampung(.pengeluaran, context)), context)
        }
        let gaji = try jadwal()
        #expect(throws: GalatBills.kategoriKosong) {
            try KelolaBills.simpan(
                IsianBills(
                    jenis: .bills, nama: "Balik", nominal: 1, jatuhTempoPertama: hariIni, pocket: bank,
                    kategori: try KelolaKategori.penampung(.pengeluaran, context)), ke: gaji, context)
        }
    }

    @Test func notifikasiNominalLainMencatatAslinyaPerkiraanTetap() throws {
        let gaji = try jadwal()
        let p = try kartu(5_200_000, .pemasukan, nama: "Gaji Uji")
        try Pencatat.isiDariBills(p, context)
        #expect(p.judul == "Gaji Uji" && p.kategori === kategori)
        let t = try Pencatat.konfirmasi(p, context)
        #expect(t.bills === gaji && t.nominal == 5_200_000 && gaji.nominal == 5_000_000)
        #expect(Hitung.statusBills(gaji, jatuhTempo: hariIni, hariIni: hariIni) == .lunas)
        Kabar.tercatat(t, context)
        #expect(try context.fetch(FetchDescriptor<Pemberitahuan>()).map(\.jenis) == [.tercatat])
    }

    @Test func sudahLaluNotifikasiMenyusulDitandaiMirip() throws {
        let gaji = try jadwal()
        let catat = try #require(try KelolaBills.tandaiLunas(gaji, jatuhTempo: hariIni, context))
        #expect(catat.jenis == .pemasukan && catat.judul == "Gaji Uji" && Hitung.saldo(bank) == 6_000_000)
        // Nominal aslinya beda dan tanpa nama: tetap ditanyakan.
        let p = try kartu(5_200_000, .pemasukan)
        #expect(try Pencatat.mirip(p, context) === catat)
        #expect(try Pencatat.gantiNominal(p, context) === catat)
        #expect(catat.nominal == 5_200_000 && gaji.nominal == 5_000_000 && Hitung.saldo(bank) == 6_200_000)
    }

    @Test func termasukDiSaldoTidakDihitungDuaKali() throws {
        let gaji = try jadwal()
        let t = try #require(
            try KelolaBills.tandaiLunas(gaji, jatuhTempo: hariIni, termasukDiSaldo: true, context))
        #expect(Hitung.saldo(bank) == 1_000_000)
        let data = try Cadangan.ekspor(context)
        let tujuan = ModelContext(try wadahUji())
        try Cadangan.impor(data, tujuan)
        #expect(try tujuan.fetch(FetchDescriptor<Bills>()).map(\.jenis) == [.pemasukan])
        _ = try Pencatat.hapusTransaksi(t, context)
        #expect(Hitung.saldo(bank) == 1_000_000)
    }

    @Test func pertanyaanTanpaPengingatSehariSebelum() throws {
        try Kabar.$suite.withValue(suite) {
            let tanggal = tgl(2026, 12, 20)
            let gaji = try jadwal("Gaji Uji", 5_000_000, tanggal)
            let daftar = Kabar.jadwal([gaji], sekarang: tgl(2026, 12, 18))
            #expect(daftar.prefix(2).map(\.waktu) == [tgl(2026, 12, 21, 9, 0), tgl(2026, 12, 24, 9, 0)])
            #expect(daftar.allSatisfy { $0.bills == gaji.id && $0.judul == "Pemasukan" })
            #expect(daftar.first?.isi == "Gaji Uji udah masuk?")
            try Kabar.perbarui(context, hariIni: tgl(2026, 12, 19, 10, 0))
            #expect(try context.fetch(FetchDescriptor<Pemberitahuan>()).isEmpty)
            gaji.pengingat = false
            try context.save()
            #expect(Kabar.jadwal([gaji], sekarang: tgl(2026, 12, 18)).isEmpty)
        }
    }

    @Test func tanggalSudah() throws {
        try Kabar.$suite.withValue(suite) {
            let sekarang = tgl(2026, 12, 28, 10, 0)
            let gaji = try jadwal("Gaji Uji", 5_000_000, tgl(2026, 12, 20))
            #expect(Kabar.tanggalSudah(gaji, tempo: tgl(2026, 12, 20), sekarang: sekarang) == tgl(2026, 12, 20, 12, 0))
            // Ditandai sebelum tanggalnya: tidak pernah bertanggal masa depan.
            #expect(Kabar.tanggalSudah(gaji, tempo: tgl(2026, 12, 30), sekarang: sekarang) == sekarang)
            // Periode 25 Des – 24 Jan: jadwal 20 Des di Periode lalu, jadi hari ini supaya tampil di Daily.
            try RenzoStore.pengaturan(context).tanggalMulaiPeriode = 25
            #expect(Kabar.tanggalSudah(gaji, tempo: tgl(2026, 12, 20), sekarang: sekarang) == sekarang)
            #expect(Kabar.tanggalSudah(gaji, tempo: tgl(2026, 12, 26), sekarang: sekarang) == tgl(2026, 12, 26, 12, 0))
            Kabar.jawabBelum(gaji.id, tempo: tgl(2026, 12, 26), sekarang: sekarang)
            #expect(Kabar.tanggalSudah(gaji, tempo: tgl(2026, 12, 26), sekarang: sekarang) == sekarang)
            // Bills (Pengeluaran) tetap bertanggal jatuh temponya.
            let listrik = try jadwal("Listrik Uji", 300_000, tgl(2026, 12, 20), jenis: .bills)
            #expect(Kabar.tanggalSudah(listrik, tempo: tgl(2026, 12, 20), sekarang: sekarang) == tgl(2026, 12, 20, 12, 0))
        }
    }

    @Test func sudahPeriodeLaluNotifikasiMenyusulTidakDobel() throws {
        try Kabar.$suite.withValue(suite) {
            let tempo = geser(-40)
            let gaji = try jadwal("Gaji Uji", 5_000_000, tempo)
            let catat = try #require(
                try KelolaBills.tandaiLunas(
                    gaji, jatuhTempo: tempo, tanggal: Kabar.tanggalSudah(gaji, tempo: tempo), context))
            #expect(Calendar.renzo.isDateInToday(catat.tanggal) && catat.jatuhTempoDibayar == tempo)
            let p = try kartu(5_000_000, .pemasukan)
            #expect(try Pencatat.mirip(p, context) === catat)
        }
    }

    /// No 244: uang masuk bernominal persis jadwal yang belum masuk dikenali sebagai jadwal itu, bukan "Mirip"
    /// dengan catatan "Sudah" jadwal lain.
    @Test func jadwalBelumMasukPersisTidakDipasangkanKeSudahJadwalLain() throws {
        _ = try KelolaPocket.buat(nama: "Dompet Uji", jenis: .tunai, saldoAwal: 7_200_000, context)
        let semua = { try self.context.fetch(FetchDescriptor<Pocket>()) }
        #expect(try Hitung.saldoTotal(semua()) == 8_200_000)
        let sewa = try jadwal("Sewa Uji", 300_000, geser(-1))
        let sudah = try #require(try KelolaBills.tandaiLunas(sewa, jatuhTempo: geser(-1), context))
        let bonus = try jadwal("Bonus Uji", 2_000_000, geser(-2))
        let p = try kartu(2_000_000, .pemasukan, nama: "Pengirim Uji")
        #expect(try Pencatat.mirip(p, context) == nil)
        #expect(try Pencatat.nominalDiganti(p, context) == nil)
        #expect(try Pencatat.billsCocok(p, context) === bonus)
        let t = try Pencatat.konfirmasi(p, context)
        #expect(t.bills === bonus && sudah.nominal == 300_000)
        #expect(try Hitung.saldoTotal(semua()) == 10_500_000)
    }

    /// Dua catatan "Sudah" calon Mirip: yang nominalnya persis didahulukan; tanpa yang persis "Mirip" tanpa catatan.
    @Test func miripLebihDariSatuSudahNominalPersisDidahulukan() throws {
        let sewa = try jadwal("Sewa Uji", 300_000, geser(-1))
        _ = try #require(try KelolaBills.tandaiLunas(sewa, jatuhTempo: geser(-1), context))
        let bonus = try jadwal("Bonus Uji", 2_000_000, geser(-2))
        let catatBonus = try #require(try KelolaBills.tandaiLunas(bonus, jatuhTempo: geser(-2), context))
        let persis = try kartu(2_000_000, .pemasukan)
        #expect(try Pencatat.mirip(persis, context) === catatBonus)
        #expect(try !Pencatat.miripTanpaPilihan(persis, context))
        let ragu = try kartu(1_200_000, .pemasukan)
        #expect(try Pencatat.miripTanpaPilihan(ragu, context))
        #expect(try Pencatat.mirip(ragu, context) == nil)
    }

    /// No 84: "Sudah" Gaji dan Sewa, uang masuk sedikit beda dari Gaji: Mirip tanpa catatan, tanpa "Sama, ganti";
    /// "Beda, simpan" mencatat Pemasukan biasa sesudah diperingatkan.
    @Test func duaSudahTanpaYangPersisMiripTanpaCatatan() throws {
        let gaji = try jadwal("Gaji Uji", 5_000_000, geser(-1))
        let catatGaji = try #require(try KelolaBills.tandaiLunas(gaji, jatuhTempo: geser(-1), context))
        let sewa = try jadwal("Sewa Uji", 300_000, geser(-2))
        _ = try #require(try KelolaBills.tandaiLunas(sewa, jatuhTempo: geser(-2), context))
        let saldo = Hitung.saldo(bank)
        // Popup sistem: banner "Mirip: lebih dari satu catatan", tombol "Beda, simpan", tanpa "Sama, ganti".
        let popup = try kartu(4_800_000, .pemasukan)
        let tampil = try Pencatat.keadaanPopup(popup, context)
        #expect(tampil.mirip && tampil.lebihDariSatu && !tampil.ganti)
        #expect(try Pencatat.konfirmasi(popup, context).bills == nil)
        let p = try kartu(4_800_000, .pemasukan)
        #expect(try Pencatat.mirip(p, context) == nil)
        #expect(try Pencatat.nominalDiganti(p, context) == nil)
        #expect(try Pencatat.billsCocok(p, context) == nil)
        // Belum diperingatkan: Konfirmasi ditahan sekali.
        #expect(throws: GalatCatat.miripBills) { try Pencatat.konfirmasi(p, context) }
        #expect(try Pencatat.miripTanpaPilihan(p, context))
        let t = try Pencatat.konfirmasi(p, context)
        #expect(t.bills == nil && catatGaji.nominal == 5_000_000)
        #expect(Hitung.saldo(bank) == saldo + 2 * 4_800_000)
    }

    /// No 85: "Sudah" Sewa yang persis dan Bonus belum masuk yang juga persis: tidak ditebak, popup tidak diisi.
    @Test func sudahPersisDanJadwalPersisTidakDitebak() throws {
        let sewa = try jadwal("Sewa Uji", 2_000_000, geser(-1))
        let catatSewa = try #require(try KelolaBills.tandaiLunas(sewa, jatuhTempo: geser(-1), context))
        _ = try jadwal("Bonus Uji", 2_000_000, geser(-2))
        let p = try kartu(2_000_000, .pemasukan)
        #expect(try Pencatat.miripTanpaPilihan(p, context))
        #expect(try Pencatat.mirip(p, context) == nil)
        #expect(try Pencatat.billsCocok(p, context) == nil)
        try Pencatat.isiDariBills(p, context)
        #expect(p.judul == "Uji")
        let t = try Pencatat.konfirmasi(p, context)
        #expect(t.bills == nil && catatSewa.nominal == 2_000_000)
    }

    /// No 246: Pemasukan Terlambat lebih dari 7 hari tetap dikenali selama masih tampil; Bills Terlewat juga (No 254).
    @Test func pemasukanTerlambatLebihDariSemingguTetapDikenali() throws {
        let sewa = try jadwal("Sewa Uji", 300_000, geser(-1))
        _ = try #require(try KelolaBills.tandaiLunas(sewa, jatuhTempo: geser(-1), context))
        let bonus = try jadwal("Bonus Uji", 2_000_000, geser(-8))
        let p = try kartu(2_000_000, .pemasukan, nama: "Pengirim Uji")
        #expect(try !Pencatat.miripTanpaPilihan(p, context))
        #expect(try Pencatat.billsCocok(p, context) === bonus)
        let listrik = try jadwal("Listrik Uji", 400_000, geser(-8), jenis: .bills)
        #expect(try KelolaBills.cocok(400_000, bank, hariIni, nama: nil, chat: false, jenis: .pengeluaran, context)?.0 === listrik)
    }

    /// No 247: Mirip lebih dari satu catatan: Kategori dari ingatan nama pengirim tidak diisi.
    @Test func miripLebihDariSatuKategoriIngatanKosong() throws {
        let lain = try #require(
            try context.fetch(FetchDescriptor<Kategori>()).first {
                $0.jenis == .pemasukan && $0.bisaDipilih && $0 !== kategori
            })
        let dulu = try kartu(100_000, .pemasukan, nama: "Pengirim Uji")
        dulu.kategori = lain
        _ = try Pencatat.konfirmasi(dulu, context)
        let ingatan = try #require(
            try Pencatat.kategoriDisarankan(nama: "Pengirim Uji", jenis: .pemasukan, tebakan: nil, context))
        let sewa = try jadwal("Sewa Uji", 500_000, geser(-1))
        _ = try #require(try KelolaBills.tandaiLunas(sewa, jatuhTempo: geser(-1), context))
        _ = try jadwal("Bonus Uji", 500_000, geser(-2))
        let p = try kartu(500_000, .pemasukan, nama: "Pengirim Uji")
        p.kategori = ingatan
        try Pencatat.isiDariBills(p, context)
        #expect(try Pencatat.miripTanpaPilihan(p, context) && p.kategori == nil)
        // Dipilih pemilik: tetap.
        p.kategori = kategori
        try Pencatat.isiDariBills(p, context)
        #expect(p.kategori === kategori)
    }

    /// No 248: "Belum Masuk Periode Ini" tanpa tanggal Terlambat dari Periode lalu.
    @Test func belumMasukHanyaPeriodeBerjalan() throws {
        let hari = tgl(2026, 12, 28, 10, 0)
        let bonus = try jadwal("Bonus Uji", 2_000_000, tgl(2026, 12, 20))
        let periode = Periode(tanggalMulai: 25, memuat: hari)
        #expect(Hitung.jatuhTempoDitagih(bonus, di: periode, hariIni: hari).count == 2)
        #expect(Hitung.belumMasuk([bonus], di: periode, hariIni: hari) == 2_000_000)
    }

    /// No 249: "Sekali" yang Terlambat lebih dari satu Periode tetap dikenali selama masih tampil.
    @Test func sekaliTerlambatLamaTetapDikenali() throws {
        let lama = try jadwal("Lama Uji", 800_000, geser(-100))
        lama.berakhirSetelah = 1
        try context.save()
        #expect(try Pencatat.billsCocok(try kartu(800_000, .pemasukan, nama: "Pengirim Uji"), context) === lama)
    }

    /// Notifikasi hasil sesudah Konfirmasi popup untuk jadwal Pemasukan: nominal, Pocket, dan Kategori, sama dengan "Sudah".
    @Test func notifikasiHasilPemasukanJadwalMenyebutKategori() throws {
        let gaji = try jadwal()
        let p = try kartu(5_000_000, .pemasukan, nama: "Gaji Uji")
        try Pencatat.isiDariBills(p, context)
        let t = try Pencatat.konfirmasi(p, context)
        #expect(t.bills === gaji && Pencatat.lunasLewatKartu(t))
        let isi = try Pencatat.ringkasanHasil(t, context)
        let kategori = try #require(t.kategori).namaTampil
        #expect(isi == Pencatat.ringkasan(t) && isi.contains(kategori))
        let sudah = try #require(try KelolaBills.tandaiLunas(try jadwal("Bonus Uji", 1_000_000), jatuhTempo: hariIni, context))
        #expect(Kabar.tercatat(sudah, context).isi == Pencatat.ringkasan(sudah))
    }

    /// Susulan "Udah ada catatan yang mirip" dari "Sudah": app membuka "Sudah Tercatat?" dari `calonPembayaran`.
    @Test func sudahDenganCatatanMiripMenawarkanCalon() throws {
        try Kabar.$suite.withValue(suite) {
            let p = try kartu(5_000_000, .pemasukan, nama: "Pengirim Uji")
            let ada = try Pencatat.konfirmasi(p, context)
            let gaji = try jadwal("Gaji Uji", 5_000_000, geser(-1))
            guard case .adaMirip(let b) = try Kabar.jawabSudah(gaji.id, tempo: geser(-1), context) else {
                Issue.record("bukan adaMirip")
                return
            }
            #expect(b === gaji)
            #expect(try KelolaBills.calonPembayaran(gaji, jatuhTempo: geser(-1), context).first === ada)
        }
    }

    /// PRD §4.4: "mirip" yang hanya dari hasil baca di Perlu Dicek membuka kartu itu; yang tanggalnya paling dekat.
    @Test func sudahDenganHasilBacaMiripMembukaKartunya() throws {
        try Kabar.$suite.withValue(suite) {
            let jauh = try kartu(5_000_000, .pemasukan, nama: "Pengirim Uji")
            jauh.tanggal = geser(-5)
            let dekat = try kartu(5_000_000, .pemasukan, nama: "Pengirim Uji")
            _ = try kartu(5_000_000, .pengeluaran)
            let gaji = try jadwal("Gaji Uji", 5_000_000, geser(-1))
            guard case .adaMirip = try Kabar.jawabSudah(gaji.id, tempo: geser(-1), context) else {
                Issue.record("bukan adaMirip")
                return
            }
            #expect(try KelolaBills.calonPembayaran(gaji, jatuhTempo: geser(-1), context).isEmpty)
            #expect(try Kabar.perluDicekMirip(gaji, tempo: geser(-1), context) === dekat)
        }
    }

    /// No 255: hasil baca bernama jadwal lain bukan mirip; "Sudah" untuk jadwal ini langsung mencatat.
    @Test func hasilBacaMilikJadwalLainBukanMirip() throws {
        try Kabar.$suite.withValue(suite) {
            let f = try jadwal("Fee F Contoh", 1_200_000, geser(-1))
            let g = try jadwal("Fee G Contoh", 1_200_000, geser(-1))
            let kartuF = try kartu(1_200_000, .pemasukan, nama: "Fee F Contoh")
            #expect(try Kabar.perluDicekMirip(f, tempo: geser(-1), context) === kartuF)
            #expect(try Kabar.perluDicekMirip(g, tempo: geser(-1), context) == nil)
            guard case .tercatat(let t) = try Kabar.jawabSudah(g.id, tempo: geser(-1), context) else {
                Issue.record("bukan tercatat")
                return
            }
            #expect(t.bills === g)
        }
    }

    /// No 255: kartu yang dibuka dari susulan "Sudah" terisi dari jadwal yang dijawab dan tertaut ke sana.
    @Test func kartuDariSudahTertautKeJadwalYangDijawab() throws {
        try Kabar.$suite.withValue(suite) {
            _ = try jadwal("Fee F Contoh", 1_200_000, geser(-1))
            let g = try jadwal("Fee G Contoh", 1_200_000, geser(-1))
            let p = try kartu(1_200_000, .pemasukan)
            guard case .adaMirip = try Kabar.jawabSudah(g.id, tempo: geser(-1), context) else {
                Issue.record("bukan adaMirip")
                return
            }
            #expect(try Kabar.bukaDariSudah(g, tempo: geser(-1), context) === p)
            #expect(p.judul == "Fee G Contoh" && p.kategori === g.kategori)
            #expect(try Pencatat.billsCocok(p, context) === g)
            let t = try Pencatat.konfirmasi(p, context)
            #expect(t.bills === g)
            #expect(t.jatuhTempoDibayar.map { Calendar.renzo.isDate($0, inSameDayAs: geser(-1)) } == true)
            #expect(Hitung.statusBills(g, jatuhTempo: geser(-1), hariIni: hariIni) == .lunas)
        }
    }

    /// No 255: Kategori diganti sesudah dibuka dari "Sudah": "Salah cocok", tidak tertaut.
    @Test func kartuDariSudahKategoriDigantiTidakTertaut() throws {
        try Kabar.$suite.withValue(suite) {
            _ = try jadwal("Fee F Contoh", 1_200_000, geser(-1))
            let g = try jadwal("Fee G Contoh", 1_200_000, geser(-1))
            let p = try kartu(1_200_000, .pemasukan)
            _ = try #require(try Kabar.bukaDariSudah(g, tempo: geser(-1), context))
            p.kategori = try #require(
                try context.fetch(FetchDescriptor<Kategori>()).first {
                    $0.jenis == .pemasukan && $0.bisaDipilih && $0 !== kategori
                })
            #expect(try Pencatat.billsCocok(p, context) == nil)
            #expect(try Pencatat.konfirmasi(p, context).bills == nil)
        }
    }

    /// SE No 86: tautan kartu dari "Sudah" hilang sesudah cadangan dipulihkan, dilewati, atau dihapus.
    @Test(arguments: ["pulihkan", "lewati", "hapus"])
    func tautanKartuDariSudahDilupakan(cara: String) throws {
        try Kabar.$suite.withValue(suite) {
            _ = try jadwal("Fee F Contoh", 1_200_000, geser(-1))
            let g = try jadwal("Fee G Contoh", 1_200_000, geser(-1))
            let p = try kartu(1_200_000, .pemasukan)
            _ = try #require(try Kabar.bukaDariSudah(g, tempo: geser(-1), context))
            #expect(try Kabar.dariSudah(p, context)?.0 === g)
            let id = p.id
            switch cara {
            case "pulihkan": Kabar.lupakanBelum()
            case "lewati": try Pencatat.lewati(p, context)
            default: try Pencatat.lewati(p, dihapus: true, context)
            }
            // Kartu dengan id yang sama, seperti dari cadangan: tidak terisi atau tertaut ke Bills lama.
            let sama = cara == "pulihkan" ? p : try kartu(1_200_000, .pemasukan)
            sama.id = id
            try context.save()
            #expect(try Kabar.dariSudah(sama, context) == nil)
            #expect(try Pencatat.billsCocok(sama, context) == nil)
            #expect(try Pencatat.konfirmasi(sama, context).bills == nil)
        }
    }

    /// No 258: tanpa catatan bernominal persis, kartu Perlu Dicek yang persis dibuka, bukan "Sudah Tercatat?".
    @Test func kartuPersisDidahulukanAtasCatatanJauh() throws {
        try Kabar.$suite.withValue(suite) {
            let jauh = try Pencatat.konfirmasi(try kartu(3_500_000, .pemasukan), context)
            let gaji = try jadwal("Gaji Uji", 4_000_000, geser(-1))
            let p = try kartu(4_000_000, .pemasukan)
            guard case .adaMirip = try Kabar.jawabSudah(gaji.id, tempo: geser(-1), context) else {
                Issue.record("bukan adaMirip")
                return
            }
            // Batas 50% tetap: yang jauh masih calon, tetapi kartu persis yang dibuka.
            #expect(try KelolaBills.calonPembayaran(gaji, jatuhTempo: geser(-1), context).map(\.id) == [jauh.id])
            #expect(try Kabar.kartuDariSudah(gaji, tempo: geser(-1), context) === p)
            #expect(try Pencatat.konfirmasi(p, context).bills === gaji)
        }
    }

    /// No 258: catatan bernominal persis selalu pertama di "Sudah Tercatat?", dan kartunya tidak dibuka.
    @Test func catatanPersisSelaluPertama() throws {
        try Kabar.$suite.withValue(suite) {
            let jauh = try Pencatat.konfirmasi(try kartu(3_900_000, .pemasukan), context)
            jauh.tanggal = geser(-1)
            let ada = try Pencatat.konfirmasi(try kartu(4_000_000, .pemasukan), context)
            try context.save()
            let gaji = try jadwal("Gaji Uji", 4_000_000, geser(-1))
            _ = try kartu(4_000_000, .pemasukan)
            #expect(try KelolaBills.calonPembayaran(gaji, jatuhTempo: geser(-1), context).map(\.id) == [ada.id, jauh.id])
            #expect(try Kabar.kartuDariSudah(gaji, tempo: geser(-1), context) == nil)
        }
    }

    @Test func cashbackTidakPernahDicocokkan() throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try jadwal("Toko Uji", 50_000)
            let isi = "Bunga tabungan Rp50.000 sudah masuk ke rekening kamu"
            let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: hariIni))
            let hasil = try Pencatat.catatOtomatis(h, judul: "", isi: isi, app: "Jago", context)
            let p = try #require(try context.fetch(FetchDescriptor<PerluDicek>()).first)
            #expect(!hasil.isEmpty )
            p.pocket = bank
            let t = try pilihLaluKonfirmasi(p, context)
            #expect(t.bills == nil)
        }
    }

    @Test func miripSesudahSudahNamaAtauMinimalSetengah() throws {
        let gaji = try jadwal()
        let catat = try #require(try KelolaBills.tandaiLunas(gaji, jatuhTempo: hariIni, context))
        for (nominal, nama, kena) in [
            (20_000_000, "Gaji Uji", true), (2_500_000, nil, true), (10_000_000, nil, true),
            (2_400_000, nil, false), (30_000_000, nil, true), (50_000, "Teman Uji", false),
        ] as [(Int, String?, Bool)] {
            let p = try kartu(nominal, .pemasukan, nama: nama)
            #expect((try Pencatat.mirip(p, context) === catat) == kena, "\(nominal)")
            context.delete(p)
        }
    }

    @Test func sekaliTerlambatTetapTampilSampaiTercatat() throws {
        for jenis in [JenisBills.bills, .pemasukan] {
            let b = try jadwal("Sekali \(jenis)", 100_000, geser(-100), jenis: jenis)
            b.berakhirSetelah = 1
            try context.save()
            let periode = Periode(tanggalMulai: 1, memuat: hariIni)
            #expect(Hitung.ringkasBills(b, di: periode, berikutnya: true).map(\.status) == [.terlewat])
            #expect(Hitung.ringkasBills(b, di: periode, berikutnya: true).map(\.jumlah) == [1])
            // "Belum Masuk Periode Ini" hanya tanggal di Periode itu (No 248); Bills tetap menagihnya.
            let belum = jenis == .bills ? Hitung.billsBelumLunas([b], di: periode) : Hitung.belumMasuk([b], di: periode)
            #expect(belum == (jenis == .bills ? 100_000 : 0))
            _ = try KelolaBills.tandaiLunas(b, jatuhTempo: geser(-100), context)
            #expect(Hitung.selesai(b) && Hitung.ringkasBills(b, di: periode).isEmpty)
        }
    }

    @Test(arguments: [(Ulang.mingguan, -5, 2), (.mingguan, -9, -2), (.harian, -3, 0)])
    func mingguanDanHarianKeTanggalTerdekat(ulang: Ulang, mulai: Int, terdekat: Int) throws {
        let gaji = try jadwal("Upah Uji", 100_000, geser(mulai))
        gaji.ulang = ulang
        try context.save()
        let t = try Pencatat.konfirmasi(try kartu(100_000, .pemasukan), context)
        #expect(t.bills === gaji && t.jatuhTempoDibayar == geser(terdekat))
        // Tanggal terdekatnya sudah tercatat: tidak pindah ke tanggal lain.
        context.delete(try #require(try context.fetch(FetchDescriptor<Transaksi>()).first { $0 === t }))
        _ = try KelolaBills.tandaiLunas(gaji, jatuhTempo: geser(terdekat), context)
        #expect(
            try KelolaBills.cocok(
                100_000, bank, hariIni, nama: nil, chat: false, jenis: .pemasukan, context) == nil)
    }

    @Test func pemasukanTercocokDigantikanTransferKembaliBelumMasuk() throws {
        let tabungan = try KelolaPocket.buat(
            nama: "Tabungan Uji", jenis: .bank, saldoAwal: 500_000, aplikasi: [], context)
        let gaji = try jadwal("Uji Sendiri", 300_000)
        let masuk = try Pencatat.konfirmasi(try kartu(300_000, .pemasukan), context)
        #expect(masuk.bills === gaji)
        let p = PerluDicek(
            sumber: .notifikasi, nominal: 300_000, jenis: .transfer, judul: "Transfer", tanggal: hariIni,
            pocket: tabungan, kategori: nil)
        p.pocketTujuan = bank
        p.gantikan = masuk.id
        context.insert(p)
        try context.save()
        _ = try Pencatat.konfirmasi(p, context)
        #expect(Hitung.saldo(bank) == 1_300_000 && Hitung.saldo(tabungan) == 200_000)
        #expect(Hitung.statusBills(gaji, jatuhTempo: hariIni, hariIni: hariIni) == .akanDatang)
    }

    @Test func judulJadwalDilepasSaatJenisDiganti() throws {
        _ = try jadwal()
        let p = try kartu(5_000_000, .pemasukan)
        try Pencatat.isiDariBills(p, context)
        #expect(p.judul == "Gaji Uji")
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        #expect(p.judul != "Gaji Uji")
    }

    @Test func namaBungaBukanKataBunga() throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try jadwal("Bunga Uji", 75_000)
            let isi = "Transfer masuk Rp75.000 dari BUNGA UJI ke rekening kamu berhasil."
            let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: hariIni))
            #expect(h.namaTerbaca != nil)
            _ = try Pencatat.catatOtomatis(h, judul: "", isi: isi, app: "Jago", context)
            let p = try #require(try context.fetch(FetchDescriptor<PerluDicek>()).first)
            #expect(p.judul == "Bunga Uji")
        }
    }

    @Test func penyeimbangPemasukanSaldoTetap() throws {
        let gaji = try jadwal()
        let t = try #require(
            try KelolaBills.tandaiLunas(gaji, jatuhTempo: hariIni, termasukDiSaldo: true, context))
        t.nominal = 4_000_000
        Pencatat.samakanPenyeimbang(t)
        try context.save()
        #expect(Hitung.saldo(bank) == 1_000_000)
        #expect(throws: (any Error).self) { try Pencatat.periksaUbah(t, jenis: .pengeluaran, nominal: 4_000_000) }
        _ = try Pencatat.hapusTransaksi(t, context)
        let urungan = try #require(Urungan.terakhir)
        #expect(Hitung.saldo(bank) == 1_000_000)
        try urungan.kembalikan(context)
        #expect(Hitung.saldo(bank) == 1_000_000)
        #expect(try context.fetchCount(FetchDescriptor<Transaksi>()) == 2)
        let kembali = try #require(
            try context.fetch(FetchDescriptor<Transaksi>()).first { $0.jenis == .pemasukan })
        try KelolaBills.lepas(kembali, context)
        #expect(Hitung.saldo(bank) == 1_000_000)
        #expect(kembali.bills == nil && kembali.jatuhTempoDibayar == nil)
        let jadwal = try #require(try context.fetch(FetchDescriptor<Bills>()).first)
        #expect(Hitung.statusBills(jadwal, jatuhTempo: hariIni, hariIni: hariIni) == .akanDatang)
    }

    @Test func nomorCadanganNaikHanyaBilaAdaJadwalPemasukan() throws {
        func versi() throws -> Int {
            try #require(
                try JSONSerialization.jsonObject(with: Cadangan.ekspor(context)) as? [String: Any])["versi"] as? Int ?? 0
        }
        _ = try jadwal("Listrik Uji", 200_000, jenis: .bills)
        #expect(try versi() == 4)
        _ = try jadwal()
        #expect(try versi() == 5)
    }
}

extension JadwalPemasukanTests {
    @Test func barisTerlewatTerbacaSesudahDibayar() throws {
        try Kabar.$suite.withValue(suite) {
            for jenis in [JenisBills.bills, .pemasukan] {
                let b = try jadwal("Baris \(jenis)", 100_000, geser(-1), jenis: jenis)
                try Kabar.perbarui(context)
                let id = b.id
                let baris = { try context.fetch(FetchDescriptor<Pemberitahuan>()).filter { $0.sasaran == id } }
                #expect(try !baris().isEmpty && baris().allSatisfy { !$0.dibaca })
                _ = try KelolaBills.tandaiLunas(b, jatuhTempo: geser(-1), context)
                #expect(try baris().allSatisfy(\.dibaca))
            }
        }
    }
}
