import Foundation
import SwiftData

public enum GalatKategori: Error, Equatable {
    case namaKosong, namaSudahDipakai
    /// "Lainnya" tidak bisa dihapus atau diganti nama.
    case bawaan
}

/// Jenis Kategori tidak bisa diubah setelah dibuat.
public enum KelolaKategori {
    @discardableResult
    public static func buat(nama: String, jenis: JenisKategori, ikon: String, _ context: ModelContext) throws
        -> Kategori
    {
        let nama = try periksa(nama, jenis, kecuali: nil, context)
        let sejenis = try context.fetch(FetchDescriptor<Kategori>()).filter { $0.jenis == jenis }
        let kategori = Kategori(
            nama: nama, jenis: jenis, ikon: ikon, urutan: (sejenis.map(\.urutan).max() ?? -1) + 1)
        // "Lainnya" tetap paling akhir.
        if let lainnya = sejenis.first(where: \.bawaan) {
            kategori.urutan = lainnya.urutan
            lainnya.urutan += 1
        }
        context.insert(kategori)
        try context.simpanAtauBatal()
        return kategori
    }

    public static func ubah(_ kategori: Kategori, nama: String, ikon: String, _ context: ModelContext) throws {
        if kategori.bawaan {
            guard nama == kategori.nama else { throw GalatKategori.bawaan }
        } else {
            kategori.nama = try periksa(nama, kategori.jenis, kecuali: kategori, context)
        }
        kategori.ikon = ikon
        try context.simpanAtauBatal()
    }

    /// Transaksi, Bills, dan Perlu dicek pindah ke "Lainnya"; Budget ikut terhapus.
    public static func hapus(_ kategori: Kategori, _ context: ModelContext) throws {
        guard !kategori.bawaan,
            let lainnya = try context.fetch(FetchDescriptor<Kategori>())
                .first(where: { $0.bawaan && $0.jenis == kategori.jenis })
        else { throw GalatKategori.bawaan }
        for t in kategori.transaksi { t.kategori = lainnya }
        for b in kategori.bills { b.kategori = lainnya }
        for p in kategori.perluDicek { p.kategori = lainnya }
        context.delete(kategori)
        try context.simpanAtauBatal()
    }

    private static func periksa(
        _ nama: String, _ jenis: JenisKategori, kecuali sendiri: Kategori?, _ context: ModelContext
    ) throws -> String {
        let nama = nama.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !NamaTeks.kata(nama).isEmpty else { throw GalatKategori.namaKosong }
        let kembar = try context.fetch(FetchDescriptor<Kategori>())
            .contains { $0 !== sendiri && $0.jenis == jenis && NamaTeks.sama($0.nama, nama) }
        guard !kembar else { throw GalatKategori.namaSudahDipakai }
        return nama
    }
}
