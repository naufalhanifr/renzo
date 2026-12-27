import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Data karangan. Batas waktunya longgar: hanya menangkap kembalinya hitungan kuadrat.
@MainActor
struct KinerjaSplitTests {
    /// No 78: hasil baru harus sama persis dengan rumus lama (yang menjumlahkan ulang di tiap Refund).
    @Test func pengurangRefundSamaDenganRumusLama() throws {
        let context = try wadahUji().mainContext
        let pocket = Pocket(nama: "Tunai Uji", jenis: .tunai)
        context.insert(pocket)
        let makan = Kategori(nama: "Makan Uji", jenis: .pengeluaran, ikon: "fork.knife", bawaan: false, urutan: 0)
        let jalan = Kategori(nama: "Jalan Uji", jenis: .pengeluaran, ikon: "car", bawaan: false, urutan: 1)
        context.insert(makan)
        context.insert(jalan)
        var benih: UInt64 = 78
        func acak(_ n: Int) -> Int {
            benih = benih &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((benih >> 33) % UInt64(n))
        }
        let sekarang = Date(timeIntervalSince1970: 1_798_000_000)
        func hari() -> Date { sekarang.addingTimeInterval(Double(acak(8) - 4) * 20 * 86_400) }
        var semua: [Transaksi] = []
        func catat(_ jenis: JenisTransaksi, _ nominal: Int) -> Transaksi {
            let t = Transaksi(
                jenis: jenis, nominal: nominal, judul: "Uji", tanggal: hari(), pocket: pocket,
                kategori: acak(2) == 0 ? makan : jalan, sumber: .manual)
            context.insert(t)
            // Banyak yang tanggal dan waktu catatnya sama, supaya urutan id ikut teruji.
            t.dibuat = sekarang.addingTimeInterval(Double(acak(3)))
            semua.append(t)
            return t
        }
        let asal = (0..<12).map { _ in catat(.pengeluaran, 1_000 * (1 + acak(100))) }
        for _ in 0..<150 { catat(.refund, 500 * (1 + acak(60))).refundDari = asal[acak(asal.count)] }
        _ = catat(.refund, 700)  // tanpa asal
        try context.save()

        func lama(_ t: Transaksi, _ periode: Periode) -> Int {
            switch t.jenis {
            case .pengeluaran: return periode.memuat(t.tanggal) ? t.nominal : 0
            case .refund:
                guard let induk = t.refundDari, periode.memuat(induk.tanggal) else { return 0 }
                let ini = (t.tanggal, t.dibuat, t.id.uuidString)
                let sebelum = induk.refund.reduce(0) {
                    ($1.tanggal, $1.dibuat, $1.id.uuidString) < ini ? $0 + $1.nominal : $0
                }
                return -min(t.nominal, max(0, induk.nominal - sebelum))
            default: return 0
            }
        }
        var terpotong = 0
        for geser in -4...4 {
            let periode = Periode(tanggalMulai: 1, memuat: sekarang.addingTimeInterval(Double(geser) * 30 * 86_400))
            let harus = semua.reduce(0) { $0 + lama($1, periode) }
            #expect(Hitung.total(semua, di: periode).pengeluaran == harus)
            for k in [makan, jalan] {
                let milik = semua.filter { ($0.jenis == .refund ? $0.refundDari?.kategori : $0.kategori) === k }
                let budget = Budget(kategori: k, nominal: 1)
                #expect(Hitung.pemakaianBudget(budget, semua, di: periode) == milik.reduce(0) { $0 + lama($1, periode) })
            }
            terpotong += semua.filter { $0.jenis == .refund && -lama($0, periode) < $0.nominal && lama($0, periode) != 0 }.count
        }
        // Batas nominal asal benar-benar ikut teruji.
        #expect(terpotong > 0)
    }

    @Test func ribuanRefundDanOrangTidakNaikKuadrat() throws {
        let context = try wadahUji().mainContext
        let pocket = Pocket(nama: "Tunai Uji", jenis: .tunai)
        context.insert(pocket)
        let asal = Transaksi(
            jenis: .pengeluaran, nominal: 10_000, judul: "A", tanggal: .now, pocket: pocket, sumber: .manual)
        context.insert(asal)
        let orang = (0..<1_000).map {
            BagianSplit(transaksi: asal.id, nama: "O\($0)", nominal: 10, saya: false, urutan: $0)
        }
        orang.forEach(context.insert)
        for o in orang {
            let r = Transaksi(jenis: .refund, nominal: 10, judul: "R", tanggal: .now, pocket: pocket, sumber: .manual)
            context.insert(r)
            r.refundDari = asal
            o.pembayaran = [r.id]
        }
        try context.save()
        let semua = try context.fetch(FetchDescriptor<Transaksi>())
        let mulai = Date.now
        #expect(Hitung.total(semua, di: Periode(tanggalMulai: 1, memuat: .now)).pengeluaran == 0)
        #expect(SplitBill.daftar(semua, orang).first?.lunas == true)
        #expect(Date.now.timeIntervalSince(mulai) < 2)
    }
}
