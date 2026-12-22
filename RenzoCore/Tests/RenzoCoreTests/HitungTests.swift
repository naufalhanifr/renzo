import Foundation
import RenzoCore
import SwiftData
import Testing

@MainActor struct HitungTests {
    let context: ModelContext
    let a = Pocket(nama: "A", jenis: .bank, saldoAwal: 1_000)
    let b = Pocket(nama: "B", jenis: .bank)
    let makan = Kategori(nama: "Makan", jenis: .pengeluaran, ikon: "katMakan")

    init() throws {
        context = ModelContext(try RenzoStore.container(inMemory: true))
        context.insert(a)
        context.insert(b)
        context.insert(makan)
    }

    func catat(_ jenis: JenisTransaksi, _ nominal: Int, _ tanggal: Date, _ p: Pocket, ke: Pocket? = nil, asal: Transaksi? = nil)
        -> Transaksi
    {
        let t = Transaksi(
            jenis: jenis, nominal: nominal, judul: "Uji", tanggal: tanggal, pocket: p, pocketTujuan: ke,
            kategori: jenis == .pengeluaran ? makan : nil, refundDari: asal)
        context.insert(t)
        return t
    }

    @Test func saldoSemuaJenis() {
        let keluar = catat(.pengeluaran, 300, tgl(2026, 12, 1), a)
        _ = catat(.pemasukan, 500, tgl(2026, 12, 1), a)
        _ = catat(.transfer, 200, tgl(2026, 12, 2), a, ke: b)
        _ = catat(.refund, 100, tgl(2026, 12, 3), b, asal: keluar)
        _ = catat(.penyesuaian, -50, tgl(2026, 12, 4), a)
        #expect(Hitung.saldo(a) == 950)
        #expect(Hitung.saldo(b) == 300)
        b.disembunyikan = true
        #expect(Hitung.saldoTotal([a, b]) == 950)
    }

    @Test func refundMengurangiPeriodeAsal() throws {
        let budget = Budget(kategori: makan, nominal: 1_000)
        context.insert(budget)
        let keluar = catat(.pengeluaran, 300, tgl(2026, 11, 30), a)
        let refund = catat(.refund, 100, tgl(2026, 12, 2), b, asal: keluar)
        let lain = catat(.transfer, 999, tgl(2026, 12, 2), a, ke: b)
        let nov = Periode(tanggalMulai: 1, memuat: keluar.tanggal)
        let des = Periode(tanggalMulai: 1, memuat: refund.tanggal)
        let semua = [keluar, refund, lain]
        #expect(Hitung.total(semua, di: nov).pengeluaran == 200)
        #expect(Hitung.total(semua, di: des).pengeluaran == 0)
        #expect(Hitung.pemakaianBudget(budget, semua, di: nov) == 200)
        #expect(Hitung.pemakaianBudget(budget, semua, di: des) == 0)
    }

    func bills(_ jatuhTempo: Date, _ ulang: Ulang = .bulanan) -> Bills {
        let b = Bills(
            jenis: .bills, nama: "Uji", nominal: 100, jatuhTempoPertama: jatuhTempo, ulang: ulang, pocket: a,
            kategori: makan)
        context.insert(b)
        return b
    }

    @Test func jatuhTempoTanggal31() {
        let b = bills(tgl(2026, 12, 31))
        #expect(Hitung.jatuhTempo(b, di: Periode(tanggalMulai: 1, memuat: tgl(2027, 2, 1))) == [tgl(2027, 2, 28)])
        #expect(Hitung.jatuhTempo(b, di: Periode(tanggalMulai: 1, memuat: tgl(2027, 4, 1))) == [tgl(2027, 4, 30)])
        #expect(Hitung.jatuhTempo(b, di: Periode(tanggalMulai: 1, memuat: tgl(2026, 11, 1))).isEmpty)
        // Periode lintas bulan 25 Jan – 24 Feb memuat 31 Jan, bukan 28 Feb.
        #expect(Hitung.jatuhTempo(b, di: Periode(tanggalMulai: 25, memuat: tgl(2027, 2, 1))) == [tgl(2027, 1, 31)])
    }

    @Test func jatuhTempoTahunan() {
        let b = bills(tgl(2026, 12, 20), .tahunan)
        #expect(Hitung.jatuhTempo(b, di: Periode(tanggalMulai: 1, memuat: tgl(2027, 6, 1))).isEmpty)
        #expect(Hitung.jatuhTempo(b, di: Periode(tanggalMulai: 1, memuat: tgl(2027, 12, 1))) == [tgl(2027, 12, 20)])
        #expect(Hitung.jatuhTempoBerikutnya(b, sejak: tgl(2026, 12, 21)) == tgl(2027, 12, 20))
    }

    @Test func statusDiHariJatuhTempo() {
        let b = bills(tgl(2026, 12, 20))
        let tempo = tgl(2026, 12, 20)
        #expect(Hitung.statusBills(b, jatuhTempo: tempo, hariIni: tgl(2026, 12, 20, 23, 59)) == .akanDatang)
        #expect(Hitung.statusBills(b, jatuhTempo: tempo, hariIni: tgl(2026, 12, 21)) == .terlewat)
        catat(.pengeluaran, 100, tgl(2026, 12, 25), a).bills = b
        b.pembayaran.first?.jatuhTempoDibayar = tempo
        #expect(Hitung.statusBills(b, jatuhTempo: tempo, hariIni: tgl(2026, 12, 26)) == .lunas)
        #expect(Hitung.billsBelumLunas([b], di: Periode(tanggalMulai: 1, memuat: tempo)) == 0)
    }

    @Test(arguments: [
        (1_000_000, 0, 19, 83_000), (1_000_000, 0, 31, 1_000_000), (1_000_000, 0, 30, 1_000_000),
        (100_000, 200_000, 19, 0), (11_999, 0, 19, 0),
    ])
    func amanDibelanjakan(total: Int, bills: Int, hari: Int, perHari: Int) {
        let hariIni = tgl(2026, 12, hari, 20)
        let aman = Hitung.amanDibelanjakan(
            total: total, billsBelumLunas: bills, periode: Periode(tanggalMulai: 1, memuat: hariIni), hariIni: hariIni)
        #expect(aman.perHari == perHari)
        #expect(aman.bebasPeriode == total - bills)
    }
}
