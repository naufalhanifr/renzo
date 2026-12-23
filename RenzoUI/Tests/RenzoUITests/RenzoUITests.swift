import RenzoCore
import SwiftData
import Testing
import UIKit

@testable import RenzoUI

@Test func fontOutfitTerdaftar() {
    GayaTeks.fontTerdaftar
    #expect(UIFont(name: "Outfit-Regular", size: 14) != nil)
    #expect(UIFont(name: "Outfit-Medium", size: 14) != nil)
}

@Test func tandaNominal() {
    #expect(JenisTransaksi.pengeluaran.teks(45_000) == "−Rp 45.000")
    #expect(JenisTransaksi.pemasukan.teks(1_200_000) == "+Rp 1.200.000")
    #expect(JenisTransaksi.refund.teks(27_000) == "+Rp 27.000")
    #expect(JenisTransaksi.transfer.teks(500_000) == "Rp 500.000")
}

@Test func formatTanggal() {
    #expect(Tanggal.hari(ContohData.hariIni) == "Sabtu, 19 Des 2026")
    #expect(Tanggal.lengkap(ContohData.hariIni) == "19 Des 2026, 14.00")
}

@MainActor @Test func setiapIkonKategoriPunyaAset() throws {
    let wadah = try RenzoStore.container(inMemory: true)
    try RenzoStore.isiAwal(wadah.mainContext)
    for kategori in try wadah.mainContext.fetch(FetchDescriptor<Kategori>()) {
        #expect(UIImage(named: kategori.ikon, in: .module, with: nil) != nil, "\(kategori.ikon)")
    }
}

@MainActor @Test func riwayatSamaDenganHomeDaily() throws {
    let wadah = try RenzoStore.container(inMemory: true)
    let context = wadah.mainContext
    try ContohData.isi(context)
    let periode = Periode(tanggalMulai: 1, memuat: ContohData.hariIni)
    func riwayat() throws -> [RiwayatHari] {
        RiwayatHari.susun(try context.fetch(FetchDescriptor()), try context.fetch(FetchDescriptor()), di: periode)
    }

    let hari = try riwayat()
    #expect(hari.prefix(2).map { Tanggal.hari($0.id) } == ["Sabtu, 19 Des 2026", "Jumat, 18 Des 2026"])
    #expect(hari[0].masuk == 1_200_000 && hari[0].keluar == 172_000 && hari[0].baris.count == 4)
    #expect(hari[1].masuk == 0 && hari[1].keluar == 364_000 && hari[1].baris.count == 4)
    #expect(hari.reduce(0) { $0 + $1.keluar } == 7_006_000)

    let asal = try #require(try context.fetch(FetchDescriptor<Transaksi>()).first { $0.nominal == 127_000 })
    context.insert(
        Transaksi(
            jenis: .refund, nominal: 27_000, judul: "Refund", tanggal: ContohData.hariIni, pocket: asal.pocket,
            refundDari: asal))
    #expect(try riwayat()[0].keluar == 145_000)
}

@MainActor @Test func daftarIkonLengkapDanUnik() {
    let aset = KelompokIkon.semua.flatMap(\.isi).map(\.aset)
    #expect(aset.count == 218)
    #expect(Set(aset).count == aset.count)
    for nama in aset {
        #expect(UIImage(named: nama, in: .module, with: nil) != nil, "\(nama)")
    }
}
