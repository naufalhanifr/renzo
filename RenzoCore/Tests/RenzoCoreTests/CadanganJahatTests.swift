import Foundation
import RenzoCore
import SwiftData
import Testing

/// Temuan SE: isi file cadangan tidak dipercaya.
@MainActor struct CadanganJahatTests {
    let context: ModelContext

    init() throws {
        context = ModelContext(try wadahUji())
        try RenzoStore.isiAwal(context)
    }

    func ubah(_ edit: (inout [String: Any]) -> Void) throws -> Data {
        var isi = try #require(try JSONSerialization.jsonObject(with: Cadangan.ekspor(context)) as? [String: Any])
        edit(&isi)
        return try JSONSerialization.data(withJSONObject: isi)
    }

    @Test func pembukaanSelaluSelesaiSesudahImpor() throws {
        let data = try ubah {
            var p = $0["pengaturan"] as! [String: Any]
            p["pembukaanSelesai"] = false
            $0["pengaturan"] = p
        }
        try Cadangan.impor(data, context)
        #expect(try RenzoStore.pengaturan(context).pembukaanSelesai)
    }

    @Test func lainnyaTerhapusDanRefundKeBukanPengeluaranDitolak() throws {
        let terhapus = try ubah {
            $0["kategori"] = ($0["kategori"] as! [[String: Any]]).map {
                var k = $0
                if k["bawaan"] as! Bool { k["dihapus"] = true }
                return k
            }
            $0["versi"] = 4
        }
        #expect(throws: GalatCadangan.self) { try Cadangan.impor(terhapus, context) }

        let pocket = try KelolaPocket.buat(nama: "Tunai", jenis: .tunai, saldoAwal: 0, context)
        context.insert(
            Transaksi(jenis: .refund, nominal: 50_000, judul: "Refund", tanggal: tgl(2026, 12, 19), pocket: pocket))
        try context.save()
        let diriSendiri = try ubah {
            $0["transaksi"] = ($0["transaksi"] as! [[String: Any]]).map {
                var t = $0
                t["refundDari"] = t["id"]
                return t
            }
        }
        #expect(throws: GalatCadangan.self) { try Cadangan.impor(diriSendiri, context) }
    }

    @Test func eksporTidakPernahMembuatFileYangDitolak() throws {
        for i in 0..<10_001 {
            context.insert(
                Pemberitahuan(jenis: .perluDicek, judul: "Uji", isi: "", tanggal: tgl(2026, 12, 19) + Double(i)))
        }
        try context.save()
        try Cadangan.impor(try Cadangan.ekspor(context), context)
        #expect(try context.fetchCount(FetchDescriptor<Pemberitahuan>()) == 10_000)
        for _ in 0..<5_001 {
            context.insert(
                PerluDicek(
                    sumber: .notifikasi, nominal: 1, jenis: .pengeluaran, judul: "", tanggal: tgl(2026, 12, 19),
                    pocket: nil, kategori: nil))
        }
        try context.save()
        #expect(throws: GalatCadangan.perluDicekPenuh) { try Cadangan.ekspor(context) }
    }

    @Test(arguments: ["=1+1", "  =1+1", "\n=1+1", "\u{200B}=1+1", "＝1+1", "+1", "\t1"])
    func rumusDiCsvDiberiPetik(judul: String) throws {
        let pocket = try KelolaPocket.buat(nama: "Tunai", jenis: .tunai, saldoAwal: 0, context)
        context.insert(
            Transaksi(jenis: .pengeluaran, nominal: 1_000, judul: judul, tanggal: tgl(2026, 12, 19), pocket: pocket))
        try context.save()
        #expect(String(decoding: try Cadangan.csv(context), as: UTF8.self).contains("\"'" + judul + "\""))
    }
}
