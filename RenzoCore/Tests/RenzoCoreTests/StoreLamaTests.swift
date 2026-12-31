import CoreData
import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Store dan ekspornya dibuat dari kode 0.4.0 (93bc6d5) dan 0.5.3 (5487dd4). Data karangan.
/// Kalau tes ini gagal, perbaiki modelnya; jangan buat ulang berkasnya.
@MainActor
struct StoreLamaTests {
    private func berkas(_ nama: String, _ akhiran: String) throws -> URL {
        try #require(Bundle.module.url(forResource: nama, withExtension: akhiran, subdirectory: "Fixtures"))
    }

    /// Daftar diurutkan dulu: urutan fetch bukan bagian dari data.
    private func isi(_ data: Data) throws -> [String: String] {
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        func teks(_ nilai: Any) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: nilai, options: [.sortedKeys, .fragmentsAllowed]), as: UTF8.self)
        }
        return try json.mapValues { nilai in
            guard let daftar = nilai as? [Any] else { return try teks(nilai) }
            return try daftar.map(teks).sorted().joined(separator: "\n")
        }
    }

    private func sidikModel(_ url: URL) throws -> [String: Data] {
        let meta = try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: url)
        return try #require(meta[NSStoreModelVersionHashesKey] as? [String: Data])
    }

    private func salin(_ nama: String) throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let salinan = folder.appending(path: "renzo.store")
        try FileManager.default.copyItem(at: try berkas(nama, "store"), to: salinan)
        return salinan
    }

    private func saldo(_ c: ModelContext) throws -> [Int] {
        try c.fetch(FetchDescriptor<Pocket>()).sorted { $0.urutan < $1.urutan }.map(Hitung.saldo)
    }

    /// Ekspor sama persis dengan yang ditulis kode lama, dan model selain Pocket tidak berubah sedikit pun.
    private func samaDenganKodeLama(_ nama: String, saldo harus: [Int]) throws {
        let salinan = try salin("store-\(nama)")
        let c = try wadahUji(url: salinan).mainContext

        let lama = try isi(Data(contentsOf: berkas("cadangan-\(nama)", "json")))
        let baru = try isi(Cadangan.ekspor(c))
        #expect(Set(baru.keys) == Set(lama.keys))
        for (bagian, nilai) in lama { #expect(baru[bagian] == nilai, "beda di \(bagian)") }
        #expect(try saldo(c) == harus)
        #expect(try c.fetch(FetchDescriptor<Pocket>()).allSatisfy { !$0.dihapus })

        // Termasuk kolom baru yang tidak ikut diekspor. Pocket hanya bertambah `dihapus` (SkemaV3).
        let sekarang = try sidikModel(salinan)
        for (entitas, sidik) in try sidikModel(try berkas("store-\(nama)", "store")) {
            if entitas == "Pocket" { #expect(sekarang[entitas] != sidik) } else {
                #expect(sekarang[entitas] == sidik, "model \(entitas) berubah")
            }
        }
        try hapusLaluBukaLagi(salinan)
    }

    /// Satu Pocket ber-Transaksi dihapus dan disimpan, lalu store dibuka lagi dari berkasnya.
    private func hapusLaluBukaLagi(_ url: URL) throws {
        let c = ModelContext(try wadahUji(url: url))
        let semua = try c.fetch(FetchDescriptor<Pocket>()).sorted { $0.urutan < $1.urutan }
        let pocket = try #require(semua.first { !$0.transaksi.isEmpty })
        let (id, jumlah, saldoSemua, total) = (pocket.id, pocket.transaksi.count, try saldo(c), Hitung.saldoTotal(semua))
        try KelolaPocket.hapus(pocket, c)

        let lagi = ModelContext(try wadahUji(url: url))
        let pulih = try lagi.fetch(FetchDescriptor<Pocket>())
        let dihapus = try #require(pulih.first { $0.id == id })
        #expect(dihapus.dihapus && dihapus.transaksi.count == jumlah && dihapus.aplikasi.isEmpty)
        #expect(pulih.filter(\.dihapus).count == 1)
        #expect(try saldo(lagi) == saldoSemua && Hitung.saldoTotal(pulih) == total)
        let data = try Cadangan.ekspor(lagi)
        #expect(try (JSONSerialization.jsonObject(with: data) as? [String: Any])?["versi"] as? Int == 7)
    }

    @Test func store040TerbukaTanpaPerubahan() throws {
        try samaDenganKodeLama("93bc6d5", saldo: [445_000, 12_700_000, 340_000, 250_000])
    }

    /// Dibuat kode 0.5.3 (5487dd4, skema sama dengan 0.5.2), semua model terisi termasuk Split Bill.
    @Test func store053TerbukaTanpaPerubahan() throws {
        try samaDenganKodeLama("5487dd4", saldo: [660_000, 18_350_000, 9_420_000, 6_540_000, 3_100_000, 1_275_000, 485_000, 1_200_000])
    }

    /// Lebih lama dari 0.4.0: datanya dimigrasi, jadi dibandingkan seperti di `MigrasiTests`.
    @Test func storeSebelum040BisaDihapusLaluDibukaLagi() throws {
        let salinan = try salin("store-4b5be55")
        let c = try wadahUji(url: salinan).mainContext
        let pocket = try c.fetch(FetchDescriptor<Pocket>())
        #expect(pocket.count == 8 && pocket.allSatisfy { !$0.dihapus })
        #expect(try c.fetchCount(FetchDescriptor<Transaksi>()) == 86)
        try hapusLaluBukaLagi(salinan)
    }
}
