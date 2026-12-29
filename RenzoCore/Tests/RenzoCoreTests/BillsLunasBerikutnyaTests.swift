import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// No 259, PRD §2 Urutan Bills dan §4.8 Status: Bills berulang yang jatuh temponya di Periode ini sudah Lunas tampil di
/// Jadwal dengan jatuh tempo berikutnya sebagai Akan datang, walau di Periode depan. Tidak ikut tagihan Periode ini.
@MainActor struct BillsLunasBerikutnyaTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank = Pocket(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000)
    let kalender = Calendar.renzo

    init() throws {
        try RenzoStore.isiAwal(context)
        context.insert(bank)
        try RenzoStore.pengaturan(context).tanggalMulaiPeriode = 28
        try context.save()
    }

    private func tanggal(_ tahun: Int, _ bulan: Int, _ hari: Int) -> Date {
        kalender.date(from: DateComponents(year: tahun, month: bulan, day: hari))!
    }

    private func bills(_ jenis: JenisBills, kali: Int? = nil) throws -> Bills {
        let jenisKategori: JenisKategori = jenis == .pemasukan ? .pemasukan : .pengeluaran
        let kategori = try context.fetch(FetchDescriptor<Kategori>()).first {
            $0.jenis == jenisKategori && $0.bisaDipilih
        }
        var isian = IsianBills(
            jenis: jenis, nama: "Uji \(jenis)", nominal: 120_000, jatuhTempoPertama: tanggal(2025, 12, 28),
            pocket: bank, kategori: kategori)
        isian.ulang = .bulanan
        isian.berakhirSetelah = kali
        return try KelolaBills.simpan(isian, context)
    }

    @Test(arguments: [JenisBills.bills, .pemasukan]) func lunasTampilJatuhTempoBerikutnya(_ jenis: JenisBills) throws {
        let b = try bills(jenis)
        let hariIni = tanggal(2025, 12, 28)
        let periode = Periode(tanggalMulai: 28, memuat: hariIni)
        let sekarang = RingkasBills(status: .akanDatang, jatuhTempo: tanggal(2025, 12, 28), jumlah: 1, total: 120_000)
        #expect(Hitung.ringkasBills(b, di: periode, hariIni: hariIni, berikutnya: true) == [sekarang])

        _ = try #require(try KelolaBills.tandaiLunas(b, jatuhTempo: hariIni, tanggal: hariIni, context))
        let januari = tanggal(2026, 1, 28)
        #expect(
            Hitung.ringkasBills(b, di: periode, hariIni: hariIni, berikutnya: true) == [
                RingkasBills(status: .akanDatang, jatuhTempo: januari, jumlah: 1, total: 120_000)
            ])
        let tampil = Hitung.jatuhTempoTampil(b, di: periode, hariIni: hariIni)
        #expect(kalender.isDate(tampil, inSameDayAs: januari))
        #expect(Hitung.statusBills(b, jatuhTempo: tampil, hariIni: hariIni) == .akanDatang)
        // Januari di Periode depan: tidak ikut Belum Dibayar atau Belum Masuk Periode Ini.
        #expect(Hitung.billsBelumLunas([b], di: periode, hariIni: hariIni) == 0)
        #expect(Hitung.belumMasuk([b], di: periode, hariIni: hariIni) == 0)
        // Bagian Bills di Stats tetap per Periode.
        #expect(Hitung.ringkasBills(b, di: periode, hariIni: hariIni).map(\.status) == [.lunas])
    }

    @Test func terlewatTetapTampilBersamaBerikutnya() throws {
        let b = try bills(.bills)
        // Periode 28 Jan–27 Feb: 28 Des belum Lunas, 28 Jan sudah.
        let hariIni = tanggal(2026, 1, 30)
        let periode = Periode(tanggalMulai: 28, memuat: hariIni)
        _ = try #require(try KelolaBills.tandaiLunas(b, jatuhTempo: tanggal(2026, 1, 28), tanggal: hariIni, context))
        #expect(
            Hitung.ringkasBills(b, di: periode, hariIni: hariIni, berikutnya: true).map(\.status) == [
                .terlewat, .akanDatang,
            ])
        #expect(
            Hitung.ringkasBills(b, di: periode, hariIni: hariIni, berikutnya: true).map(\.jatuhTempo).last
                .map { kalender.isDate($0, inSameDayAs: tanggal(2026, 2, 28)) } == true)
        #expect(Hitung.billsBelumLunas([b], di: periode, hariIni: hariIni) == 120_000)
        // Yang belum Lunas di Periode berjalan didahulukan.
        let belum = try bills(.bills)
        #expect(
            kalender.isDate(
                Hitung.jatuhTempoTampil(belum, di: periode, hariIni: hariIni), inSameDayAs: tanggal(2026, 1, 28)))
    }

    @Test func sekaliLunasPindahKeSelesai() throws {
        let b = try bills(.bills, kali: 1)
        let hariIni = tanggal(2025, 12, 28)
        let periode = Periode(tanggalMulai: 28, memuat: hariIni)
        _ = try #require(try KelolaBills.tandaiLunas(b, jatuhTempo: hariIni, tanggal: hariIni, context))
        #expect(Hitung.selesai(b))
        #expect(Hitung.ringkasBills(b, di: periode, hariIni: hariIni, berikutnya: true).isEmpty)
    }
}
