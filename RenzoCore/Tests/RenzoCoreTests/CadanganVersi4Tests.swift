import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct CadanganVersi4Tests {
    let context: ModelContext

    init() throws {
        context = try wadahUji().mainContext
        try RenzoStore.isiAwal(context, penanda: UserDefaults(suiteName: "uji-v4-\(UUID().uuidString)")!)
    }

    private func semua<M: PersistentModel>(_ tipe: M.Type, _ di: ModelContext) throws -> [M] {
        try di.fetch(FetchDescriptor<M>())
    }

    private func versi(_ data: Data) throws -> Int {
        struct V: Decodable { var versi: Int }
        return try JSONDecoder().decode(V.self, from: data).versi
    }

    @Test func tanpaIsianBaruTetapVersiLama() throws {
        // Store yang belum dimigrasi: belum ada sub.
        let lama = try wadahUji()
        lama.mainContext.insert(Kategori(nama: "Makan", jenis: .pengeluaran, ikon: "katMakan"))
        #expect(try versi(Cadangan.ekspor(lama.mainContext, otomatis: false)) == 2)
    }

    @Test func isianBaruPulangPergi() throws {
        let pocket = try KelolaPocket.buat(nama: "Tunai", jenis: .tunai, saldoAwal: 0, context)
        let induk = try #require(try semua(Kategori.self, context).first { $0.nama == "Makan" })
        let sub = Kategori(nama: "Ngopi Uji", jenis: .pengeluaran, ikon: "katKopi")
        context.insert(sub)
        (sub.induk, sub.dihapus, sub.tanda) = (induk, true, "admin")
        let bills = Bills(
            jenis: .subs, nama: "Iuran", nominal: 50_000, jatuhTempoPertama: .now, pocket: pocket, kategori: sub)
        context.insert(bills)
        (bills.otomatis, bills.berakhirSetelah, bills.sudahDibayarAwal, bills.namaDiingat) = (false, 36, 12, "IURAN.COM")
        let trx = Transaksi(
            jenis: .pengeluaran, nominal: 50_000, judul: "Bayar Iuran", tanggal: .now, pocket: pocket, kategori: sub,
            bills: bills)
        context.insert(trx)
        let penyeimbang = Transaksi(
            jenis: .penyesuaian, nominal: 50_000, judul: "Sesuaikan Saldo", tanggal: .now, pocket: pocket)
        context.insert(penyeimbang)
        let kompensasi = penyeimbang.id, biaya = UUID()
        (trx.nominalBillsSebelum, trx.kompensasi) = (45_000, kompensasi)
        let dicek = PerluDicek(
            sumber: .notifikasi, nominal: 2_500, jenis: .pengeluaran, judul: "Bayar Admin", tanggal: .now,
            pocket: pocket)
        context.insert(dicek)
        dicek.indukBiaya = biaya
        try context.save()

        let data = try Cadangan.ekspor(context)
        #expect(try versi(data) == 4)
        let lain = try wadahUji().mainContext
        try Cadangan.impor(data, lain)

        let k = try #require(try semua(Kategori.self, lain).first { $0.nama == "Ngopi Uji" })
        #expect(k.induk?.id == induk.id && k.dihapus && k.tanda == "admin")
        let b = try #require(try semua(Bills.self, lain).first)
        #expect(b.otomatis == false && b.berakhirSetelah == 36 && b.sudahDibayarAwal == 12 && b.namaDiingat == "IURAN.COM")
        let t = try #require(try semua(Transaksi.self, lain).first { $0.jenis == .pengeluaran })
        #expect(t.nominalBillsSebelum == 45_000 && t.kompensasi == kompensasi && t.kategori?.id == sub.id)
        #expect(try semua(PerluDicek.self, lain).first?.indukBiaya == biaya)
    }

    /// Tiga tingkat, induk beda Jenis, induk yang tidak ada, dan tanda tak dikenal ditolak tanpa mengubah apa pun.
    @Test(arguments: ["tigaTingkat", "bedaJenis", "hilang", "tanda"])
    func susunanKategoriTidakSahDitolak(rusak: String) throws {
        let kategori = try semua(Kategori.self, context)
        let keluar = kategori.filter { $0.jenis == .pengeluaran }
        let masuk = try #require(kategori.first { $0.jenis == .pemasukan })
        keluar[1].induk = keluar[0]
        if rusak == "tigaTingkat" { keluar[2].induk = keluar[1] }
        if rusak == "bedaJenis" { keluar[2].induk = masuk }
        if rusak == "tanda" { keluar[2].tanda = "lain" }
        try context.save()
        var data = try Cadangan.ekspor(context, otomatis: false)
        if rusak == "hilang" {
            let teks = String(decoding: data, as: UTF8.self)
            data = Data(teks.replacingOccurrences(of: "\"induk\":\"\(keluar[0].id.uuidString)\"", with: "\"induk\":\"\(UUID().uuidString)\"").utf8)
        }
        let lain = try wadahUji().mainContext
        #expect(throws: GalatCadangan.rusak) { try Cadangan.impor(data, lain) }
        #expect(try semua(Kategori.self, lain).isEmpty)
    }
}
