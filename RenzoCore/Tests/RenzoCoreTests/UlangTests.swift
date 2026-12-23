import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct UlangTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let pocket = Pocket(nama: "Uji", jenis: .bank)

    init() throws {
        try RenzoStore.isiAwal(context)
        context.insert(pocket)
    }

    private func tgl(_ bulan: Int, _ hari: Int, _ tahun: Int = 2026) -> Date {
        Calendar.renzo.date(from: DateComponents(year: tahun, month: bulan, day: hari))!
    }

    private func isian(
        _ pertama: Date, _ ulang: Ulang, setiap: Int = 1, nama: String = "Iuran Uji", pengingat: Bool? = nil
    ) throws -> IsianBills {
        let kategori = try #require(try context.fetch(FetchDescriptor<Kategori>()).first { $0.jenis == .pengeluaran })
        return IsianBills(
            jenis: .bills, nama: nama, nominal: 10_000, jatuhTempoPertama: pertama, ulang: ulang, setiap: setiap,
            pocket: pocket, kategori: kategori, pengingat: pengingat)
    }

    private func bills(
        _ pertama: Date, _ ulang: Ulang, setiap: Int = 1, nama: String = "Iuran Uji", pengingat: Bool? = nil
    ) throws -> Bills {
        try KelolaBills.simpan(isian(pertama, ulang, setiap: setiap, nama: nama, pengingat: pengingat), context)
    }

    private func periode(_ tanggal: Date) -> Periode { Periode(tanggalMulai: 1, memuat: tanggal) }
    private func tempo(_ b: Bills, _ tanggal: Date) -> [Date] { Hitung.jatuhTempo(b, di: periode(tanggal)) }

    @Test func harianDanMingguanMelewatiBulanDanTahun() throws {
        let harian = try bills(tgl(12, 30), .harian)
        #expect(tempo(harian, tgl(12, 1)) == [tgl(12, 30), tgl(12, 31)])
        #expect(tempo(harian, tgl(1, 1, 2027)).count == 31)
        #expect(tempo(harian, tgl(11, 1)).isEmpty)
        let tigaHari = try bills(tgl(2, 27, 2028), .harian, setiap: 3)
        #expect(tempo(tigaHari, tgl(3, 1, 2028)).prefix(2) == [tgl(3, 1, 2028), tgl(3, 4, 2028)])
        let duaMinggu = try bills(tgl(12, 1), .mingguan, setiap: 2)
        #expect(tempo(duaMinggu, tgl(12, 1)) == [tgl(12, 1), tgl(12, 15), tgl(12, 29)])
        #expect(tempo(duaMinggu, tgl(1, 1, 2027)) == [tgl(1, 12, 2027), tgl(1, 26, 2027)])
        // Periode mulai tanggal 25 memotong jadwal di tengah.
        #expect(
            Hitung.jatuhTempo(duaMinggu, di: Periode(tanggalMulai: 25, memuat: tgl(1, 1, 2027)))
                == [tgl(12, 29), tgl(1, 12, 2027)])
    }

    @Test func setiapBeberapaBulanDanTahun() throws {
        let tigaBulan = try bills(tgl(8, 31), .bulanan, setiap: 3)
        #expect(tempo(tigaBulan, tgl(9, 1)).isEmpty)
        #expect(tempo(tigaBulan, tgl(11, 1)) == [tgl(11, 30)])
        #expect(tempo(tigaBulan, tgl(2, 1, 2027)) == [tgl(2, 28, 2027)])
        #expect(tempo(tigaBulan, tgl(5, 1, 2027)) == [tgl(5, 31, 2027)])
        #expect(Hitung.jatuhTempoBerikutnya(tigaBulan, sejak: tgl(12, 1)) == tgl(2, 28, 2027))
        let duaTahun = try bills(tgl(2, 29, 2028), .tahunan, setiap: 2)
        #expect(tempo(duaTahun, tgl(2, 1, 2029)).isEmpty)
        #expect(tempo(duaTahun, tgl(2, 1, 2030)) == [tgl(2, 28, 2030)])
        #expect(tempo(duaTahun, tgl(2, 1, 2032)) == [tgl(2, 29, 2032)])
    }

    @Test func lunasPerTanggalDanBawaanSatuPeriode() throws {
        let b = try bills(tgl(10, 6), .mingguan)
        let hariIni = tgl(12, 10)
        // November (bawaan) 5 tempo, Desember 5; Oktober tidak ditagih lagi.
        #expect(Hitung.billsBelumLunas([b], di: periode(hariIni), hariIni: hariIni) == 90_000)
        let bayar = Transaksi(
            jenis: .pengeluaran, nominal: 10_000, judul: "Iuran Uji", tanggal: hariIni, pocket: pocket,
            namaTerbaca: "Iuran Uji")
        context.insert(bayar)
        try KelolaBills.hubungkan(bayar, context)
        // Yang dilunasi hanya tempo dekat tanggal bayar (H-3 sampai H+7).
        #expect(Calendar.renzo.isDate(try #require(bayar.jatuhTempoDibayar), inSameDayAs: tgl(12, 8)))
        try KelolaBills.tandaiLunas(b, jatuhTempo: tgl(12, 1), tanggal: hariIni, context)
        #expect(Hitung.statusBills(b, jatuhTempo: tgl(12, 8), hariIni: hariIni) == .lunas)
        #expect(Hitung.statusBills(b, jatuhTempo: tgl(11, 24), hariIni: hariIni) == .terlewat)
        #expect(Hitung.billsBelumLunas([b], di: periode(hariIni), hariIni: hariIni) == 70_000)
    }

    @Test func ringkasSatuBarisPerStatus() throws {
        let b = try bills(tgl(12, 7), .harian)
        let hariIni = tgl(12, 10)
        try KelolaBills.tandaiLunas(b, jatuhTempo: tgl(12, 8), tanggal: hariIni, context)
        #expect(
            Hitung.ringkasBills(b, di: periode(hariIni), hariIni: hariIni) == [
                RingkasBills(status: .terlewat, jatuhTempo: tgl(12, 7), jumlah: 2, total: 20_000),
                RingkasBills(status: .akanDatang, jatuhTempo: tgl(12, 10), jumlah: 22, total: 220_000),
                RingkasBills(status: .lunas, jatuhTempo: tgl(12, 8), jumlah: 1, total: 10_000),
            ])
        let nanti = try bills(tgl(3, 5, 2027), .bulanan)
        #expect(Hitung.ringkasBills(nanti, di: periode(hariIni), hariIni: hariIni).isEmpty)
        #expect(
            Hitung.ringkasBills(nanti, di: periode(hariIni), hariIni: hariIni, berikutnya: true).map(\.jatuhTempo)
                == [tgl(3, 5, 2027)])
    }

    @Test func ubahJadwalHarianMemulaiBaru() throws {
        let b = try bills(tgl(12, 1), .harian)
        try KelolaBills.simpan(isian(tgl(12, 5), .harian), ke: b, tempoDiedit: tgl(12, 5), context)
        #expect(tempo(b, tgl(12, 1)).first == tgl(12, 1), "tanggal sama: jadwal tetap")
        try KelolaBills.simpan(isian(tgl(12, 20), .harian), ke: b, tempoDiedit: tgl(12, 5), context)
        #expect(tempo(b, tgl(12, 1)).first == tgl(12, 20))
        try KelolaBills.simpan(isian(tgl(12, 22), .harian, setiap: 2), ke: b, tempoDiedit: tgl(12, 20), context)
        #expect(tempo(b, tgl(12, 1)).first == tgl(12, 22))
    }

    @Test func gantiHariBillsTigaBulananTetapSefase() throws {
        let b = try bills(tgl(9, 10), .bulanan, setiap: 3)
        try KelolaBills.simpan(isian(tgl(12, 20), .bulanan, setiap: 3), ke: b, tempoDiedit: tgl(12, 10), context)
        #expect(tempo(b, tgl(9, 1)) == [tgl(9, 20)])
        #expect(tempo(b, tgl(10, 1)).isEmpty)
        #expect(Hitung.jatuhTempo(b, sepadan: tgl(12, 10)) == tgl(12, 20))
    }

    @Test(arguments: [(25, StatusBills.akanDatang), (10, .lunas)])
    func harianJadiBulananHanyaTanggalPasYangMelunasi(hari: Int, status: StatusBills) throws {
        let b = try bills(tgl(12, 1), .harian)
        for h in [5, 10] { try KelolaBills.tandaiLunas(b, jatuhTempo: tgl(12, h), tanggal: tgl(12, h), context) }
        try KelolaBills.simpan(isian(tgl(12, hari), .bulanan), ke: b, tempoDiedit: tgl(12, 11), context)
        #expect(Hitung.statusBills(b, jatuhTempo: tgl(12, hari), hariIni: tgl(12, 11)) == status)
        #expect(b.pembayaran.count == 2)
    }

    @Test func isianDiperiksa() throws {
        for setiap in [0, 366] {
            #expect(throws: GalatBills.setiapTidakSah) { try bills(tgl(12, 1), .harian, setiap: setiap) }
        }
        #expect(try bills(tgl(12, 1), .harian).pengingat == false)
        #expect(try bills(tgl(12, 1), .mingguan, nama: "Lain").pengingat)
    }

    @Test func totalPerBulanDibulatkanSekali() throws {
        let daftar = [
            try bills(tgl(12, 1), .harian), try bills(tgl(12, 1), .mingguan, setiap: 2),
            try bills(tgl(12, 1), .bulanan, setiap: 3), try bills(tgl(12, 1), .tahunan),
        ]
        // 304166,67 + 21666,67 + 3333,33 + 833,33
        #expect(Hitung.perBulan(daftar) == 330_000)
    }

    private func kabar(_ jenis: JenisPemberitahuan) throws -> [Pemberitahuan] {
        try context.fetch(FetchDescriptor<Pemberitahuan>()).filter { $0.jenis == jenis }
    }

    @Test(arguments: [(Ulang.harian, false), (.mingguan, true)])
    func satuKabarTerlewatPerBills(ulang: Ulang, menyalaLagi: Bool) throws {
        _ = try bills(tgl(11, 3), ulang)
        try Kabar.perbarui(context, hariIni: tgl(12, 2))
        let satu = try #require(try kabar(.billsTerlewat).first)
        #expect(try kabar(.billsTerlewat).count == 1)
        satu.dibaca = true
        try Kabar.perbarui(context, hariIni: tgl(12, 2))
        #expect(satu.dibaca)
        try Kabar.perbarui(context, hariIni: tgl(12, 9))
        #expect(try kabar(.billsTerlewat).count == 1)
        #expect(Kabar.jatuhTempo(satu) == tgl(12, 8))
        #expect(satu.dibaca == !menyalaLagi)
    }

    @Test(arguments: [(false, 0), (true, 1)])
    func kabarBesokHarianHanyaBilaPengingatNyala(nyala: Bool, jumlah: Int) throws {
        _ = try bills(tgl(12, 1), .harian, pengingat: nyala)
        for h in [2, 3, 4] { try Kabar.perbarui(context, hariIni: tgl(12, h)) }
        #expect(try kabar(.billsBesok).count == jumlah)
        #expect(try kabar(.billsBesok).allSatisfy { Kabar.jatuhTempo($0) == tgl(12, 5) })
    }

    @Test func pengingatDibagiMenurutWaktuTerdekat() throws {
        let harian = try bills(tgl(12, 1), .harian, nama: "Harian", pengingat: true)
        let tahunan = try bills(tgl(6, 1, 2027), .tahunan, nama: "Tahunan")
        let jadwal = Kabar.jadwal([harian, tahunan], sekarang: tgl(12, 1)).filter { $0.bills == nil }
        #expect(jadwal.filter { $0.isi.contains("Harian") }.count == 2)
        #expect(jadwal.filter { $0.isi.contains("Tahunan") }.count == 2)
        let banyak = try (1...70).map { try bills(tgl(12, 3), .harian, setiap: $0, nama: "Bills \($0)", pengingat: true) }
        let penuh = Kabar.jadwal(banyak, sekarang: tgl(12, 1))
        #expect(penuh.count == 60)
        #expect(penuh.map(\.waktu) == penuh.map(\.waktu).sorted())
    }

    /// Lima Bills harian, masing-masing 1.800 pembayaran, dibaca dari context baru. Batasnya longgar karena uji
    /// berjalan paralel; yang dijaga: perhitungan tidak membaca seluruh riwayat pembayaran.
    @Test func harianBertahunTahunTetapCepat() throws {
        let kalender = Calendar.renzo
        let akhir = kalender.siang(tgl(12, 1))
        func geser(_ n: Int) -> Date { kalender.date(byAdding: .day, value: n, to: akhir)! }
        for i in 0..<5 {
            let b = Bills(
                jenis: .bills, nama: "Uji \(i)", nominal: 1_000, jatuhTempoPertama: geser(-1_800), ulang: .harian,
                pocket: nil, kategori: nil)
            context.insert(b)
            b.pembayaran = (0..<1_800).map {
                let t = Transaksi(
                    jenis: .pengeluaran, nominal: 1_000, judul: "Bayar", tanggal: akhir, pocket: nil,
                    jatuhTempoDibayar: geser(-$0))
                context.insert(t)
                return t
            }
        }
        try context.save()
        let baru = ModelContext(wadah)
        let semua = try baru.fetch(FetchDescriptor<Bills>())
        let hariIni = geser(9)
        let mulai = ContinuousClock.now
        for b in semua { _ = Hitung.ringkasBills(b, di: periode(hariIni), hariIni: hariIni) }
        let belum = Hitung.billsBelumLunas(semua, di: periode(hariIni), hariIni: hariIni)
        _ = Hitung.amanDibelanjakan(total: 0, billsBelumLunas: belum, periode: periode(hariIni), hariIni: hariIni)
        _ = Kabar.jadwal(semua, sekarang: hariIni)
        let lama = ContinuousClock.now - mulai
        print("UKUR total", lama)
        #expect(lama < .seconds(1))
        // 2-10 Des belum dibayar, sisa Periode juga; November sudah lunas.
        #expect(belum == 5 * 30 * 1_000)
    }

    @Test func pembayaranTerbaruBerubahSaatDibayarDanDihapus() throws {
        let b = try bills(tgl(10, 1), .bulanan)
        let query = Hitung.pembayaranTerbaru(sejak: tgl(12, 10))
        try KelolaBills.tandaiLunas(b, jatuhTempo: tgl(9, 1), tanggal: tgl(9, 1), context)
        #expect(try context.fetch(query).isEmpty, "lebih lama dari dua bulan")
        let bayar = try #require(
            try KelolaBills.tandaiLunas(b, jatuhTempo: tgl(12, 1), tanggal: tgl(12, 10), context))
        #expect(try context.fetch(query).count == 1)
        context.delete(bayar)
        try context.save()
        #expect(try context.fetch(query).isEmpty)
        #expect(Hitung.statusBills(b, jatuhTempo: tgl(12, 1), hariIni: tgl(12, 10)) == .terlewat)
    }

    @Test func cadanganMembawaSetiapDanMenerimaVersiLama() throws {
        _ = try bills(tgl(12, 1), .mingguan, setiap: 2)
        let data = try Cadangan.ekspor(context)
        var isi = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        // Bills baru selalu menulis Cara Bayar, jadi versi 4.
        #expect(isi["versi"] as? Int == 4)
        try Cadangan.impor(data, context)
        #expect(try context.fetch(FetchDescriptor<Bills>()).map(\.setiap) == [2])

        var daftar = try #require(isi["bills"] as? [[String: Any]])
        daftar[0]["setiap"] = 0
        isi["bills"] = daftar
        let jahat = try JSONSerialization.data(withJSONObject: isi)
        #expect(throws: GalatCadangan.rusak) { try Cadangan.impor(jahat, context) }

        daftar[0]["setiap"] = nil
        daftar[0]["ulang"] = "bulanan"
        (isi["bills"], isi["versi"]) = (daftar, 1)
        try Cadangan.impor(try JSONSerialization.data(withJSONObject: isi), context)
        #expect(try context.fetch(FetchDescriptor<Bills>()).map(\.setiap) == [1])
    }

    @Test func cadanganDenganTerlaluBanyakBillsDitolak() throws {
        _ = try bills(tgl(12, 1), .harian)
        var isi = try #require(try JSONSerialization.jsonObject(with: Cadangan.ekspor(context)) as? [String: Any])
        let satu = try #require((isi["bills"] as? [[String: Any]])?.first)
        isi["bills"] = (0...1_000).map { _ in satu.merging(["id": UUID().uuidString]) { $1 } }
        let jahat = try JSONSerialization.data(withJSONObject: isi)
        #expect(throws: GalatCadangan.rusak) { try Cadangan.impor(jahat, context) }
    }

    @Test func storeVersiLamaTerbukaUtuh() throws {
        // Dibuat oleh kode c36e32c (versi yang terpasang), data karangan.
        let asal = try #require(
            Bundle.module.url(forResource: "store-c36e32c", withExtension: "store", subdirectory: "Fixtures"))
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let salinan = folder.appending(path: "renzo.store")
        try FileManager.default.copyItem(at: asal, to: salinan)
        let lama = try wadahUji(url: salinan)
        let daftar = try lama.mainContext.fetch(FetchDescriptor<Bills>()).sorted { $0.nama < $1.nama }
        #expect(daftar.map(\.nama) == ["Domain Uji", "Iuran Uji"])
        #expect(daftar.map(\.ulang) == [.tahunan, .bulanan])
        #expect(daftar.map(\.setiap) == [1, 1])
        #expect(daftar.map(\.pembayaran.count) == [1, 1])
        #expect(try lama.mainContext.fetch(FetchDescriptor<Pocket>()).map(\.saldoAwal) == [1_000_000])
    }
}
