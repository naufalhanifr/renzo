import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct BillsBawaanTests {
    let wadah = try! RenzoStore.container(inMemory: true)
    var context: ModelContext { wadah.mainContext }
    let pocket = Pocket(nama: "Uji", jenis: .bank)

    init() throws {
        try RenzoStore.isiAwal(context)
        context.insert(pocket)
    }

    private func tgl(_ bulan: Int, _ hari: Int, _ tahun: Int = 2026) -> Date {
        Calendar.renzo.date(from: DateComponents(year: tahun, month: bulan, day: hari))!
    }

    private func bills(_ pertama: Date, ulang: Ulang = .bulanan) throws -> Bills {
        let kategori = try #require(try context.fetch(FetchDescriptor<Kategori>()).first { $0.jenis == .pengeluaran })
        return try KelolaBills.simpan(
            IsianBills(
                jenis: .bills, nama: "Iuran Uji", nominal: 100_000, jatuhTempoPertama: pertama, ulang: ulang,
                pocket: pocket, kategori: kategori), context)
    }

    private func ditagih(_ b: Bills, _ hariIni: Date, mulai: Int = 1) -> [Date] {
        Hitung.jatuhTempoDitagih(b, di: Periode(tanggalMulai: mulai, memuat: hariIni), hariIni: hariIni)
    }

    @Test func dibayarSesudahGantiPeriodeMelunasiYangLama() throws {
        let b = try bills(tgl(11, 30))
        let desember = Periode(tanggalMulai: 1, memuat: tgl(12, 2))
        #expect(ditagih(b, tgl(12, 2)) == [tgl(11, 30), tgl(12, 30)])
        #expect(Hitung.billsBelumLunas([b], di: desember, hariIni: tgl(12, 2)) == 200_000)
        let bayar = Transaksi(
            jenis: .pengeluaran, nominal: 100_000, judul: "Iuran Uji", tanggal: tgl(12, 2), pocket: pocket,
            namaTerbaca: "Iuran Uji")
        context.insert(bayar)
        try KelolaBills.hubungkan(bayar, context)
        try context.save()
        #expect(Calendar.renzo.isDate(try #require(bayar.jatuhTempoDibayar), inSameDayAs: tgl(11, 30)))
        #expect(ditagih(b, tgl(12, 2)) == [tgl(12, 30)])
        #expect(Hitung.billsBelumLunas([b], di: desember, hariIni: tgl(12, 2)) == 100_000)
    }

    @Test func palingJauhSatuPeriode() throws {
        let b = try bills(tgl(9, 10))
        #expect(ditagih(b, tgl(12, 2)) == [tgl(11, 10), tgl(12, 10)])
        // Periode yang bukan berjalan tidak membawa apa pun.
        let oktober = Periode(tanggalMulai: 1, memuat: tgl(10, 1))
        #expect(Hitung.jatuhTempoDitagih(b, di: oktober, hariIni: tgl(12, 2)) == [tgl(10, 10)])
        try KelolaBills.tandaiLunas(b, jatuhTempo: tgl(12, 10), tanggal: tgl(12, 2), context)
        #expect(Hitung.statusBills(b, jatuhTempo: tgl(11, 10), hariIni: tgl(12, 2)) == .terlewat)
    }

    @Test func periodeMulai25Dan31() throws {
        let b = try bills(tgl(9, 28))
        #expect(ditagih(b, tgl(11, 26), mulai: 25) == [tgl(10, 28), tgl(11, 28)])
        // Mulai 31: Periode berjalan 30 Nov–30 Des, sebelumnya 31 Okt–29 Nov.
        #expect(ditagih(b, tgl(12, 2), mulai: 31) == [tgl(11, 28), tgl(12, 28)])
    }

    @Test func tahunanDanBaruBulanIni() throws {
        let tahunan = try bills(tgl(11, 30, 2025), ulang: .tahunan)
        #expect(ditagih(tahunan, tgl(12, 2)) == [tgl(11, 30)])
        #expect(ditagih(tahunan, tgl(1, 2, 2027)) == [])
        let baru = try bills(tgl(12, 5))
        #expect(ditagih(baru, tgl(12, 2)) == [tgl(12, 5)])
    }

    private func status(_ b: Bills, _ tempo: Date) -> StatusBills {
        Hitung.statusBills(b, jatuhTempo: tempo, hariIni: tgl(12, 20))
    }

    @Test func tanggalDiubahSesudahDibayarTetapLunas() throws {
        let b = try bills(tgl(11, 5))
        try KelolaBills.tandaiLunas(b, jatuhTempo: tgl(11, 5), tanggal: tgl(11, 5), context)
        // Pembayaran November tidak melunasi Desember.
        #expect(status(b, tgl(12, 5)) == .terlewat)
        try KelolaBills.tandaiLunas(b, jatuhTempo: tgl(12, 5), tanggal: tgl(12, 5), context)
        b.jatuhTempoPertama = tgl(11, 10)
        #expect(status(b, tgl(12, 10)) == .lunas)
        #expect(ditagih(b, tgl(12, 20)) == [tgl(12, 10)])
        #expect(ditagih(b, tgl(12, 26), mulai: 25) == [tgl(1, 10, 2027)])
    }

    @Test func tempoTanggal31() throws {
        let b = try bills(tgl(10, 31))
        try KelolaBills.tandaiLunas(b, jatuhTempo: tgl(11, 30), tanggal: tgl(11, 30), context)
        #expect(status(b, tgl(11, 30)) == .lunas)
        #expect(status(b, tgl(10, 31)) == .terlewat)
        #expect(status(b, tgl(12, 31)) == .akanDatang)
    }

    private func ubah(_ b: Bills, tempo: Date, jadi: Date, ulang: Ulang? = nil) throws {
        try KelolaBills.simpan(
            IsianBills(
                jenis: b.jenis, nama: b.nama, nominal: b.nominal, jatuhTempoPertama: jadi, ulang: ulang ?? b.ulang,
                pocket: b.pocket, kategori: b.kategori), ke: b, tempoDiedit: tempo, context)
    }

    private func pertama(_ b: Bills) -> Date { Calendar.renzo.startOfDay(for: b.jatuhTempoPertama) }

    @Test func gantiHariTidakMenghapusTagihanLalu() throws {
        let b = try bills(tgl(9, 29))
        try ubah(b, tempo: tgl(12, 29), jadi: tgl(12, 28))
        #expect(pertama(b) == tgl(9, 28))
        #expect(ditagih(b, tgl(12, 2)) == [tgl(11, 28), tgl(12, 28)])
        try ubah(b, tempo: tgl(12, 28), jadi: tgl(12, 28))
        #expect(pertama(b) == tgl(9, 28))
        try ubah(b, tempo: tgl(12, 28), jadi: tgl(1, 5, 2027))
        #expect(pertama(b) == tgl(1, 5, 2027))
    }

    private func lunasi(_ b: Bills, _ tempo: Date) throws {
        try KelolaBills.tandaiLunas(b, jatuhTempo: tempo, tanggal: min(tempo, tgl(12, 23)), context)
    }

    @Test(arguments: [1, 25])
    func ubahKe31SudahLunasTidakMemunculkanTagihan(mulai: Int) throws {
        let b = try bills(tgl(11, 3))
        try lunasi(b, tgl(11, 3))
        try lunasi(b, tgl(12, 3))
        try ubah(b, tempo: tgl(12, 3), jadi: tgl(12, 31))
        #expect(pertama(b) == tgl(12, 31))
        let periode = Periode(tanggalMulai: mulai, memuat: tgl(12, 23))
        let tagihan = ditagih(b, tgl(12, 23), mulai: mulai)
        #expect(tagihan.allSatisfy { $0 >= tgl(12, 1) })
        #expect(Hitung.billsBelumLunas([b], di: periode, hariIni: tgl(12, 23)) == 0)
    }

    @Test(arguments: [1, 25])
    func ubahKe31BulanAsalBelumLunasMajuJuga(mulai: Int) throws {
        let b = try bills(tgl(11, 3))
        try ubah(b, tempo: tgl(12, 3), jadi: tgl(12, 31))
        #expect(pertama(b) == tgl(12, 31))
        let tagihan = ditagih(b, tgl(12, 26), mulai: mulai)
        #expect(tagihan.contains(tgl(12, 31)))
        #expect(tagihan.allSatisfy { $0 >= tgl(12, 1) })
    }

    @Test func februari() throws {
        let b = try bills(tgl(1, 31))
        try ubah(b, tempo: tgl(2, 28), jadi: tgl(2, 27))
        #expect(pertama(b) == tgl(1, 27))
        let tahunan = try bills(tgl(2, 28, 2026), ulang: .tahunan)
        try ubah(tahunan, tempo: tgl(2, 28, 2028), jadi: tgl(2, 29, 2028))
        #expect(pertama(tahunan) == tgl(2, 29, 2028))
        #expect(Hitung.jatuhTempo(tahunan, di: Periode(tanggalMulai: 1, memuat: tgl(2, 1, 2028))) == [tgl(2, 29, 2028)])
    }

    @Test func pengingatTigaTempoBelumLunas() throws {
        let b = try bills(tgl(12, 20))
        try KelolaBills.tandaiLunas(b, jatuhTempo: tgl(1, 20, 2027), tanggal: tgl(12, 1), context)
        let hari = Kabar.pengingat([b], sekarang: tgl(12, 2)).map { Calendar.renzo.startOfDay(for: $0.waktu) }
        #expect(hari == [tgl(12, 19), tgl(2, 19, 2027), tgl(3, 19, 2027)])
    }

    @Test func kabarMenyebutTemponyaDanTidakLebihDariSatuPeriode() throws {
        _ = try bills(tgl(9, 30))
        try Kabar.perbarui(context, hariIni: tgl(12, 29))
        try Kabar.perbarui(context, hariIni: tgl(12, 29))
        let kabar = try context.fetch(FetchDescriptor<Pemberitahuan>(sortBy: [SortDescriptor(\.tanggal)]))
        #expect(kabar.map(\.jenis) == [.billsTerlewat, .billsBesok])
        #expect(kabar.map { Kabar.jatuhTempo($0) } == [tgl(11, 30), tgl(12, 30)])
    }
}
