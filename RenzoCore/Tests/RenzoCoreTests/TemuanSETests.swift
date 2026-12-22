import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct TemuanSETests {
    let wadah = try! RenzoStore.container(inMemory: true)
    var context: ModelContext { wadah.mainContext }
    let panjang = String(repeating: "a", count: 1_500)

    init() throws { try RenzoStore.isiAwal(context) }

    @Test(arguments: [
        "Bayar Rp44.000 ke Kedai Karangan berhasil. Bila dibatalkan, uang akan dikembalikan.",
        "Bayar Rp44.000 ke Kedai Karangan berhasil. Dalam hal pesanan batal, dana dikembalikan.",
        "Bayar Rp44.000 ke Kedai Karangan berhasil, uang bisa dikembalikan dalam 7 hari.",
        "Bayar Rp44.000 ke Kedai Karangan berhasil. Rp44.000 akan dikembalikan bila stok habis.",
    ])
    func syaratBukanRefund(isi: String) throws {
        let hasil = try #require(Pembaca.baca(judul: "Pembayaran berhasil", isi: isi, app: "SeaBank", diterima: .now))
        #expect(hasil.jenis == .pengeluaran)
        #expect(hasil.nominal == 44_000)
        #expect(hasil.namaTerbaca == "Kedai Karangan")
    }

    @Test func refundYangSudahTerjadiTetapRefund() throws {
        let hasil = try #require(
            Pembaca.baca(judul: "Refund", isi: "Dana Rp44.000 sudah dikembalikan ke saldo kamu.", app: "SeaBank", diterima: .now))
        #expect(hasil.jenis == .refund)
    }

    @Test func nilaiBatasBisaDipulihkan() throws {
        let p = try KelolaPocket.buat(nama: panjang, jenis: .bank, saldoAwal: Rupiah.maksimum, context)
        #expect(p.nama.count == 100)
        _ = try KelolaPocket.sesuaikanSaldo(p, menjadi: -Rupiah.maksimum, context)
        try Cadangan.impor(try Cadangan.ekspor(context), context)
        let pulih = try #require(try context.fetch(FetchDescriptor<Pocket>()).first)
        #expect(Hitung.saldo(pulih) == -Rupiah.maksimum)
        #expect(pulih.transaksi.count == 1)
    }

    @Test func dataLamaYangTerlanjurPanjangBisaDipulihkan() throws {
        context.insert(Pocket(nama: panjang, jenis: .bank, saldoAwal: 1_000_000_000_000))
        try context.save()
        try Cadangan.impor(try Cadangan.ekspor(context), context)
        #expect(try context.fetch(FetchDescriptor<Pocket>()).first?.nama == panjang)
    }

    @Test func urutanYangDiubahDitolak() throws {
        context.insert(Pocket(nama: "Uji", jenis: .bank, urutan: Int.max))
        try context.save()
        let file = try Cadangan.ekspor(context)
        #expect(throws: GalatCadangan.rusak) { try Cadangan.impor(file, context) }
    }
}
