import Foundation
import SwiftData

public enum SkemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)
    public static var models: [any PersistentModel.Type] {
        [
            SkemaV2.Pocket.self, SkemaV2.AplikasiNotifikasi.self, SkemaV2.Kategori.self, SkemaV2.Transaksi.self,
            SkemaV2.PerluDicek.self, SkemaV2.Bills.self, SkemaV2.Budget.self, SkemaV2.Pemberitahuan.self,
            SkemaV2.Pengaturan.self, SkemaV2.IngatanJenis.self,
        ]
    }
}

/// 0.5.0: hanya menambah model Split Bill. Kedua skema lama memakai salinan beku di `SkemaLama.swift`.
public enum SkemaV2: VersionedSchema {
    public static let versionIdentifier = Schema.Version(2, 0, 0)
    public static var models: [any PersistentModel.Type] {
        SkemaV1.models + [SkemaV2.BagianSplit.self, SkemaV2.StrukSplit.self]
    }
}

/// 0.5.4: `Pocket.dihapus`.
public enum SkemaV3: VersionedSchema {
    public static let versionIdentifier = Schema.Version(3, 0, 0)
    public static var models: [any PersistentModel.Type] {
        [
            Pocket.self, AplikasiNotifikasi.self, Kategori.self, Transaksi.self, PerluDicek.self,
            Bills.self, Budget.self, Pemberitahuan.self, Pengaturan.self, IngatanJenis.self,
            BagianSplit.self, StrukSplit.self,
        ]
    }
}

/// Tanpa `stages`: SwiftData bermigrasi ringan sendiri. Stage yang ditulis tangan membuat store yang lebih lama dari
/// 0.4.0 ditolak ("unknown model version").
public enum RencanaMigrasi: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [SkemaV1.self, SkemaV2.self, SkemaV3.self] }
    public static var stages: [MigrationStage] { [] }
}

public enum RenzoStore {
    /// Tanpa iCloud: data hanya di HP.
    public static func container(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let skema = Schema(versionedSchema: SkemaV3.self)
        let wadah = try ModelContainer(
            for: skema, migrationPlan: RencanaMigrasi.self,
            configurations: url.map { ModelConfiguration(schema: skema, url: $0, cloudKitDatabase: .none) }
                ?? ModelConfiguration(schema: skema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none))
        // Di sini, supaya juga jalan bila notifikasi datang sebelum app dibuka. Gagal: data tetap lama, app tetap
        // terbuka, dicoba lagi saat dibuka berikutnya.
        if !inMemory, let folder = folder(wadah) {
            try? Migrasi.jalankan(ModelContext(wadah), folder: folder)
        }
        return wadah
    }

    private static func folder(_ wadah: ModelContainer) -> URL? {
        wadah.configurations.first?.url.deletingLastPathComponent()
    }

    /// Cadangan yang ditulis sebelum migrasi, selama belum 30 hari; dipulihkan lewat `Cadangan.impor`.
    public static func cadanganSebelumPembaruan(_ wadah: ModelContainer) -> URL? {
        guard let berkas = folder(wadah)?.appendingPathComponent(Migrasi.berkas),
            FileManager.default.fileExists(atPath: berkas.path)
        else { return nil }
        return berkas
    }

    /// Mengisi Kategori bawaan dan Pengaturan saat pertama dibuka. Aman dipanggil berulang.
    public static func isiAwal(_ context: ModelContext, penanda: UserDefaults = .standard) throws {
        _ = try pengaturan(context)
        // Store kosong: daftar bawaan. Sama dengan migrasi dari nol.
        if try context.fetchCount(FetchDescriptor<Kategori>()) == 0 { try Migrasi.ubah(context) }
        // Sekali saja, supaya pemilik bisa menamainya "Biaya Admin" lagi.
        if !penanda.bool(forKey: "kategoriAdmin") { try namaiAdmin(context) }
        try bersihkanSplit(context)
        try context.save()
        penanda.set(true, forKey: "kategoriAdmin")
    }

    /// Split milik Transaksi yang sudah dihapus. Dibiarkan sampai app dibuka lagi supaya Undo memulihkannya.
    private static func bersihkanSplit(_ context: ModelContext) throws {
        let bagian = try context.fetch(FetchDescriptor<BagianSplit>())
        let struk = try context.fetch(FetchDescriptor<StrukSplit>())
        guard !bagian.isEmpty || !struk.isEmpty else { return }
        let ada = Set(try context.fetch(FetchDescriptor<Transaksi>()).map(\.id))
        for b in bagian where !ada.contains(b.transaksi) { context.delete(b) }
        for s in struk where !ada.contains(s.transaksi) { context.delete(s) }
    }

    /// Kategori bawaan "Biaya admin" menjadi "Admin", kecuali "Admin" sudah ada. Isinya tidak berubah.
    static func namaiAdmin(_ context: ModelContext) throws {
        let kategori = try context.fetch(FetchDescriptor<Kategori>()).filter { $0.jenis == .pengeluaran }
        guard !kategori.contains(where: { NamaTeks.sama($0.nama, "Admin") }) else { return }
        kategori.first { $0.ikon == "katBiaya" && NamaTeks.sama($0.nama, "Biaya Admin") }?.nama = "Admin"
    }

    /// Baris Pengaturan yang tunggal. Ubah isinya langsung, lalu `context.save()`.
    public static func pengaturan(_ context: ModelContext) throws -> Pengaturan {
        if let ada = try context.fetch(FetchDescriptor<Pengaturan>()).first { return ada }
        let baru = Pengaturan()
        context.insert(baru)
        return baru
    }
}
