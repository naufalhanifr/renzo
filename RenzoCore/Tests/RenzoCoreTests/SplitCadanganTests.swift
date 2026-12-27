import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Data karangan.
@MainActor
struct SplitCadanganTests {
    private func isian(_ context: ModelContext) throws -> (Transaksi, [BagianSplit]) {
        try RenzoStore.isiAwal(context)
        let pocket = Pocket(nama: "Tunai Uji", jenis: .tunai)
        context.insert(pocket)
        let makan = Transaksi(
            jenis: .pengeluaran, nominal: 100_000, judul: "Makan Malam", tanggal: .now, pocket: pocket, sumber: .manual)
        context.insert(makan)
        let bagian = [
            BagianSplit(transaksi: makan.id, nama: "Saya", nominal: 50_000, saya: true, urutan: 0),
            BagianSplit(transaksi: makan.id, nama: "Budi", nominal: 50_000, saya: false, urutan: 1),
        ]
        bagian.forEach(context.insert)
        bagian[1].pembayaran = [UUID()]
        bagian[1].diikhlaskan = true
        context.insert(StrukSplit(transaksi: makan.id, pesanan: Data(#"{"item":[]}"#.utf8)))
        try context.save()
        return (makan, bagian)
    }

    private func json(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func cadanganVersi6MemuatSplitDanBisaDipulihkan() throws {
        let asal = try wadahUji().mainContext
        let (_, bagian) = try isian(asal)
        let data = try Cadangan.ekspor(asal)
        #expect(try json(data)["versi"] as? Int == 6)

        let tujuan = try wadahUji().mainContext
        _ = try isian(tujuan)
        try Cadangan.impor(data, tujuan)
        let pulih = try tujuan.fetch(FetchDescriptor<BagianSplit>(sortBy: [SortDescriptor(\.urutan)]))
        #expect(pulih.map(\.id) == bagian.map(\.id))
        #expect(pulih[1].pembayaran == bagian[1].pembayaran)
        #expect(pulih[1].diikhlaskan)
        #expect(try tujuan.fetch(FetchDescriptor<StrukSplit>()).map(\.pesanan) == [Data(#"{"item":[]}"#.utf8)])
    }

    @Test func splitTanpaTransaksiTidakDiekspor_lalu_dibersihkanSaatDibukaLagi() throws {
        let context = try wadahUji().mainContext
        let (makan, _) = try isian(context)
        context.delete(makan)
        try context.save()

        let file = try json(Cadangan.ekspor(context))
        #expect(file["split"] == nil && file["struk"] == nil)
        #expect((file["versi"] as? Int ?? 0) < 6)
        // Masih ada di store selagi Undo bisa memakainya.
        #expect(try context.fetchCount(FetchDescriptor<BagianSplit>()) == 2)

        try RenzoStore.isiAwal(context)
        #expect(try context.fetchCount(FetchDescriptor<BagianSplit>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<StrukSplit>()) == 0)
    }

    @Test func fileSplitYangRusakDitolak() throws {
        let context = try wadahUji().mainContext
        _ = try isian(context)
        var file = try json(Cadangan.ekspor(context))
        var split = try #require(file["split"] as? [[String: Any]])
        split[0]["transaksi"] = UUID().uuidString
        file["split"] = split
        let data = try JSONSerialization.data(withJSONObject: file)
        #expect(throws: GalatCadangan.rusak) { try Cadangan.impor(data, context) }
        #expect(try context.fetchCount(FetchDescriptor<BagianSplit>()) == 2)
    }
}
