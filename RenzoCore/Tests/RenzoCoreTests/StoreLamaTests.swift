import CoreData
import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Store dan ekspornya dibuat dari kode 0.4.0 (93bc6d5), sebelum ada model baru. Data karangan.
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

    @Test func store040TerbukaTanpaPerubahan() throws {
        let asli = try berkas("store-93bc6d5", "store")
        let salinan = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
        try FileManager.default.copyItem(at: asli, to: salinan)
        let c = try wadahUji(url: salinan).mainContext

        let lama = try isi(Data(contentsOf: berkas("cadangan-93bc6d5", "json")))
        let baru = try isi(Cadangan.ekspor(c))
        #expect(Set(baru.keys) == Set(lama.keys))
        for (bagian, nilai) in lama { #expect(baru[bagian] == nilai, "beda di \(bagian)") }

        let saldo = try c.fetch(FetchDescriptor<Pocket>()).sorted { $0.urutan < $1.urutan }.map(Hitung.saldo)
        #expect(saldo == [445_000, 12_700_000, 340_000, 250_000])

        // Model lama tidak boleh berubah sedikit pun, termasuk kolom baru yang tidak ikut diekspor.
        let sekarang = try sidikModel(salinan)
        for (entitas, sidik) in try sidikModel(asli) { #expect(sekarang[entitas] == sidik, "model \(entitas) berubah") }
    }
}
