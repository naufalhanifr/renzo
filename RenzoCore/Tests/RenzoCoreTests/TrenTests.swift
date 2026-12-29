import Foundation
@testable import RenzoCore
import SwiftData
import Testing

/// PRD §4.6 Tren (No 266). Periode mulai tanggal 28: 28 Nov – 27 Des 2026 mulai Sabtu dan berakhir Minggu,
/// 28 Des 2026 – 27 Jan 2027 mulai Senin dan berakhir Rabu.
@MainActor struct TrenTests {
    let context: ModelContext
    let a = Pocket(nama: "A", jenis: .bank, saldoAwal: 1_000)
    let b = Pocket(nama: "B", jenis: .bank)
    let makan = Kategori(nama: "Makan", jenis: .pengeluaran, ikon: "katMakan")

    init() throws {
        context = ModelContext(try wadahUji())
        context.insert(a)
        context.insert(b)
        context.insert(makan)
    }

    @discardableResult
    func catat(_ jenis: JenisTransaksi, _ nominal: Int, _ tanggal: Date, asal: Transaksi? = nil) -> Transaksi {
        let t = Transaksi(
            jenis: jenis, nominal: nominal, judul: "Uji", tanggal: tanggal, pocket: a,
            pocketTujuan: jenis == .transfer ? b : nil, kategori: jenis == .pengeluaran ? makan : nil, refundDari: asal)
        context.insert(t)
        return t
    }

    func periode(_ tanggal: Date) -> Periode { Periode(tanggalMulai: 28, memuat: tanggal) }

    func tren(
        _ semua: [Transaksi], _ satuan: SatuanTren, _ p: Periode, _ hariIni: Date, pemasukan: Bool = false
    ) -> Tren {
        Hitung.tren(semua, pemasukan: pemasukan, satuan: satuan, periode: p, hariIni: hariIni)
    }

    @Test func hariSampaiHariIniTanpaTransfer() throws {
        let semua = [
            catat(.pengeluaran, 999, tgl(2026, 11, 27, 23, 59)),
            catat(.pengeluaran, 100, tgl(2026, 11, 28)),
            catat(.transfer, 5_000, tgl(2026, 11, 28, 10, 0)),
            catat(.pemasukan, 50, tgl(2026, 11, 28, 11, 0)),
            catat(.pengeluaran, 200, tgl(2026, 12, 10, 20, 0)),
        ]
        let p = periode(tgl(2026, 12, 10))
        let hasil = tren(semua, .hari, p, tgl(2026, 12, 10, 15, 0))
        #expect(hasil.titik.count == 13)
        #expect(hasil.titik.first == TitikTren(mulai: tgl(2026, 11, 28), batas: tgl(2026, 11, 29), nilai: 100))
        #expect(hasil.ini == TitikTren(mulai: tgl(2026, 12, 10), batas: tgl(2026, 12, 11), nilai: 200))
        #expect(hasil.lalu?.mulai == tgl(2026, 12, 9) && hasil.lalu?.nilai == 0)
        #expect(hasil.rataRata == 300 / 13)
        let masuk = tren(semua, .hari, p, tgl(2026, 12, 10, 15, 0), pemasukan: true)
        #expect(masuk.titik.map(\.nilai).reduce(0, +) == 50 && masuk.titik.first?.nilai == 50)

        // Periode yang sudah lewat: sampai hari terakhirnya, 27 Des.
        let lewat = tren(semua, .hari, p, tgl(2027, 1, 5))
        #expect(lewat.titik.count == 30)
        #expect(lewat.ini.mulai == tgl(2026, 12, 27) && lewat.ini.batas == tgl(2026, 12, 28))
    }

    @Test func mingguMulaiSeninTerpotongBatasPeriode() throws {
        let semua = [
            catat(.pengeluaran, 10, tgl(2026, 11, 29, 23, 0)),
            catat(.pengeluaran, 20, tgl(2026, 11, 30)),
            catat(.pengeluaran, 70, tgl(2027, 1, 27, 20, 0)),
            catat(.pengeluaran, 999, tgl(2027, 1, 28)),
        ]
        // Awalnya terpotong: Sabtu 28 dan Minggu 29 Nov saja.
        let nov = tren(semua, .minggu, periode(tgl(2026, 12, 10)), tgl(2027, 1, 5))
        #expect(nov.titik.map(\.mulai) == [
            tgl(2026, 11, 28), tgl(2026, 11, 30), tgl(2026, 12, 7), tgl(2026, 12, 14), tgl(2026, 12, 21),
        ])
        #expect(nov.titik.first?.batas == tgl(2026, 11, 30) && nov.ini.batas == tgl(2026, 12, 28))
        #expect(nov.titik.first?.nilai == 10 && nov.titik[1].nilai == 20)

        // Akhirnya terpotong: Senin 25 sampai Rabu 27 Jan; 28 Jan sudah Periode berikutnya.
        let des = periode(tgl(2027, 1, 10))
        let penuh = tren(semua, .minggu, des, tgl(2027, 1, 27, 12, 0))
        #expect(penuh.titik.map(\.mulai) == [
            tgl(2026, 12, 28), tgl(2027, 1, 4), tgl(2027, 1, 11), tgl(2027, 1, 18), tgl(2027, 1, 25),
        ])
        #expect(penuh.ini == TitikTren(mulai: tgl(2027, 1, 25), batas: tgl(2027, 1, 28), nilai: 70))

        // Periode berjalan: sampai minggu ini.
        let berjalan = tren(semua, .minggu, des, tgl(2027, 1, 6))
        #expect(berjalan.titik.map(\.mulai) == [tgl(2026, 12, 28), tgl(2027, 1, 4)])
        #expect(berjalan.lalu?.mulai == tgl(2026, 12, 28))
    }

    @Test func periodePalingBanyakEnamSejakTransaksiPertama() throws {
        let keluar = catat(.pengeluaran, 300, tgl(2026, 10, 27, 22, 0))
        let semua = [
            keluar, catat(.refund, 100, tgl(2026, 11, 2), asal: keluar), catat(.pengeluaran, 40, tgl(2026, 12, 27)),
        ]
        let p = periode(tgl(2026, 12, 10))
        let hasil = tren(semua, .periode, p, tgl(2026, 12, 10))
        #expect(hasil.titik.map(\.mulai) == [tgl(2026, 9, 28), tgl(2026, 10, 28), tgl(2026, 11, 28)])
        #expect(hasil.titik.map(\.batas) == [tgl(2026, 10, 28), tgl(2026, 11, 28), tgl(2026, 12, 28)])
        // Refund mengurangi Periode Pengeluaran asalnya.
        #expect(hasil.titik.map(\.nilai) == [200, 0, 40])
        #expect(hasil.rataRata == 80 && hasil.lalu?.nilai == 0 && hasil.ini.nilai == 40)

        let lama = semua + [catat(.pengeluaran, 1, tgl(2025, 1, 1))]
        let enam = tren(lama, .periode, p, tgl(2026, 12, 10))
        #expect(enam.titik.count == 6 && enam.titik.first?.mulai == tgl(2026, 6, 28))
    }

    @Test func tahunKalenderSejakTransaksiPertama() throws {
        let semua = [
            catat(.pengeluaran, 5, tgl(2025, 3, 1)),
            catat(.pengeluaran, 7, tgl(2026, 12, 31, 23, 0)),
            catat(.pengeluaran, 9, tgl(2027, 1, 1)),
        ]
        let des = periode(tgl(2026, 12, 10))
        let hasil = tren(semua, .tahun, des, tgl(2027, 1, 5))
        #expect(hasil.titik.map(\.mulai) == [tgl(2025, 1, 1), tgl(2026, 1, 1)])
        #expect(hasil.titik.map(\.nilai) == [5, 7])
        // 28 Des – 27 Jan: tahunnya mengikuti hari terakhir yang tampil.
        let jan = tren(semua, .tahun, periode(tgl(2027, 1, 5)), tgl(2027, 1, 5))
        #expect(jan.titik.map(\.nilai) == [5, 7, 9] && jan.ini.batas == tgl(2028, 1, 1))
    }

    @Test func tanpaTransaksiSatuTitik() {
        let p = periode(tgl(2026, 12, 10))
        for satuan in [SatuanTren.periode, .tahun] {
            let hasil = tren([], satuan, p, tgl(2026, 12, 10))
            #expect(hasil.titik.count == 1 && hasil.rataRata == 0 && hasil.lalu == nil)
        }
        // Periode yang belum tiba: hanya hari pertamanya.
        let depan = tren([], .hari, periode(tgl(2027, 1, 5)), tgl(2026, 12, 10))
        #expect(depan.titik.map(\.mulai) == [tgl(2026, 12, 28)])
    }
}
