import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct BiayaIkutTerhapusTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank: Pocket

    init() throws {
        try RenzoStore.isiAwal(wadah.mainContext)
        bank = try KelolaPocket.buat(
            nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Jago"], wadah.mainContext)
    }

    private func catat() throws -> Transaksi {
        let kategori = try KelolaKategori.penampung(.pengeluaran, context)
        let utama = PerluDicek(
            sumber: .notifikasi, nominal: 150_000, jenis: .pengeluaran, judul: "Bayar Uji", tanggal: .now,
            pocket: bank, kategori: kategori)
        let biaya = PerluDicek(
            sumber: .notifikasi, nominal: 2_500, jenis: .pengeluaran, judul: "Bayar Admin", tanggal: .now,
            pocket: nil, kategori: nil)
        context.insert(utama)
        context.insert(biaya)
        biaya.indukBiaya = utama.id
        try context.save()
        return try Pencatat.konfirmasi(utama, context)
    }

    @Test func pengingatDicekHanyaJumlah() throws {
        #expect(try Kabar.pengingatDicek(context) == nil)
        context.insert(
            PerluDicek(
                sumber: .notifikasi, nominal: 77_000, jenis: .pengeluaran, judul: "Bayar Rahasia", tanggal: .now,
                pocket: bank, kategori: nil))
        #expect(try Kabar.pengingatDicek(context) == "1 transaksi nunggu dicek.")
    }

    @Test func biayaAdminIkutTerhapusDanKembali() throws {
        let t = try catat()
        // Biaya lain yang berdiri sendiri: tidak ikut terhapus.
        context.insert(
            Transaksi(
                jenis: .pengeluaran, nominal: 2_500, judul: "Bayar Admin", tanggal: .now, pocket: bank,
                kategori: try KelolaKategori.penampung(.pengeluaran, context)))
        try context.save()
        #expect(Hitung.saldo(bank) == 845_000)

        #expect(try Pencatat.hapusTransaksi(t, context).count == 2)
        #expect(Hitung.saldo(bank) == 997_500)
        #expect(try context.fetchCount(FetchDescriptor<Transaksi>()) == 1)

        try Urungan.terakhir?.kembalikan(context)
        #expect(Hitung.saldo(bank) == 845_000)
    }
}
