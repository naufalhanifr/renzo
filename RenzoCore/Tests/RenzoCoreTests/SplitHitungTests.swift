import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Data karangan; angkanya sama dengan desain Split Bill.
@MainActor
struct SplitHitungTests {
    @Test func bagiRataSisanyaKePemilik() {
        #expect(SplitBill.bagiRata(total: 100_000, orang: 4) == [25_000, 25_000, 25_000, 25_000])
        #expect(SplitBill.bagiRata(total: 100_000, orang: 3) == [33_334, 33_333, 33_333])
        #expect(SplitBill.bagiRata(total: 2, orang: 3) == [2, 0, 0])
        #expect(SplitBill.bagiRata(total: 100, orang: 0).isEmpty)
    }

    @Test func dariStrukSebandingDanJumlahnyaPas() throws {
        let (saya, budi, ani, citra) = (UUID(), UUID(), UUID(), UUID())
        func oleh(_ ids: UUID...) -> [PesananSplit.Item.Pemesan] { ids.map { .init(bagian: $0) } }
        let pesanan = PesananSplit(
            item: [
                .init(nama: "Nasi Goreng", jumlah: 2, harga: 25_000, pemesan: oleh(budi, ani)),
                .init(nama: "Sate Ayam", harga: 20_000, pemesan: oleh(saya, citra)),
                .init(nama: "Es Teh", jumlah: 4, harga: 5_000, pemesan: oleh(saya, budi, ani, citra)),
            ], pajak: 10_000)
        let hasil = SplitBill.dariStruk(total: 100_000, pesanan: pesanan, orang: [saya, budi, ani, citra], saya: saya)
        #expect(hasil == [saya: 16_668, budi: 33_333, ani: 33_333, citra: 16_666])
    }

    @Test func dariStrukPorsiDisebarDanTigaOrangSatuPesanan() {
        let (saya, budi, ani) = (UUID(), UUID(), UUID())
        let disebar = PesananSplit(item: [
            .init(nama: "Es Teh", jumlah: 4, harga: 5_000, pemesan: [.init(bagian: budi, porsi: 3), .init(bagian: ani)])
        ])
        #expect(
            SplitBill.dariStruk(total: 20_000, pesanan: disebar, orang: [saya, budi, ani], saya: saya)
                == [saya: 0, budi: 15_000, ani: 5_000])
        // Sepertiga dikali tiga harus tetap bulat.
        let sepertiga = PesananSplit(item: (1...3).map { _ in
            .init(nama: "Sate", harga: 10_000, pemesan: [saya, budi, ani].map { .init(bagian: $0) })
        })
        #expect(
            SplitBill.dariStruk(total: 30_000, pesanan: sepertiga, orang: [saya, budi, ani], saya: saya)
                == [saya: 10_000, budi: 10_000, ani: 10_000])
    }

    @Test func dariStrukMenolakPesananTanpaPemesanDanAngkaTidakMasukAkal() {
        let saya = UUID()
        func hitung(_ item: PesananSplit.Item) -> [UUID: Int]? {
            SplitBill.dariStruk(total: 10_000, pesanan: .init(item: [item]), orang: [saya], saya: saya)
        }
        let pemesan = [PesananSplit.Item.Pemesan(bagian: saya)]
        #expect(hitung(.init(nama: "A", harga: 10_000)) == nil)
        #expect(hitung(.init(nama: "A", harga: 10_000, pemesan: [.init(bagian: UUID())])) == nil)
        #expect(hitung(.init(nama: "A", jumlah: .max, harga: 10_000, pemesan: pemesan)) == nil)
        #expect(hitung(.init(nama: "A", harga: 0, pemesan: pemesan)) == nil)
    }

    @Test func statusDanRingkasanMengikutiBagianTiapOrang() throws {
        let context = try wadahUji().mainContext
        let tunai = Pocket(nama: "Tunai Uji", jenis: .tunai)
        context.insert(tunai)
        let makan = Transaksi(
            jenis: .pengeluaran, nominal: 100_000, judul: "Makan Malam", tanggal: .now, pocket: tunai, sumber: .manual)
        context.insert(makan)
        let bagian = ["Saya", "Budi", "Ani", "Citra", "Dodi"].enumerated().map {
            BagianSplit(transaksi: makan.id, nama: $1, nominal: 20_000, saya: $0 == 0, urutan: $0)
        }
        bagian.forEach(context.insert)
        for (orang, nominal) in [(1, 20_000), (2, 15_000), (3, 25_000)] {
            let uang = Transaksi(
                jenis: .refund, nominal: nominal, judul: "Bayar", tanggal: .now, pocket: tunai, sumber: .manual)
            context.insert(uang)
            uang.refundDari = makan
            bagian[orang].pembayaran = [uang.id, UUID()]
        }
        bagian[4].diikhlaskan = true
        try context.save()

        let r = try #require(SplitBill.ringkasan(makan, bagian))
        #expect(r.orang.map(\.status) == [nil, .lunas, .kurang, .lebih, .diikhlaskan])
        #expect((r.sudahBayar, r.perluBayar, r.belumKembali, r.lunas) == (2, 3, 5_000, false))
        #expect((r.sudahKembali, r.ditagih, r.lebih, r.pengeluaran) == (60_000, 60_000, 5_000, 40_000))
        #expect(r.orang[1].pocket === tunai)
        #expect(SplitBill.namaDiingat(bagian).count == 4)
    }
}
