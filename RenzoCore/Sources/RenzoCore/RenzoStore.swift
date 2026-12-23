import Foundation
import SwiftData

public enum SkemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)
    public static var models: [any PersistentModel.Type] {
        [
            Pocket.self, AplikasiNotifikasi.self, Kategori.self, Transaksi.self, PerluDicek.self,
            Bills.self, Budget.self, Pemberitahuan.self, Pengaturan.self, IngatanJenis.self,
        ]
    }
}

public enum RencanaMigrasi: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [SkemaV1.self] }
    public static var stages: [MigrationStage] { [] }
}

public enum RenzoStore {
    /// Tanpa iCloud: data hanya di HP.
    public static func container(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let skema = Schema(versionedSchema: SkemaV1.self)
        return try ModelContainer(
            for: skema, migrationPlan: RencanaMigrasi.self,
            configurations: url.map { ModelConfiguration(schema: skema, url: $0, cloudKitDatabase: .none) }
                ?? ModelConfiguration(schema: skema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none))
    }

    /// Mengisi Kategori bawaan dan Pengaturan saat pertama dibuka. Aman dipanggil berulang.
    public static func isiAwal(_ context: ModelContext) throws {
        _ = try pengaturan(context)
        if try context.fetchCount(FetchDescriptor<Kategori>()) == 0 {
            let pengeluaran = [
                ("Makan", "katMakan"), ("Belanja", "katBelanja"), ("Transport", "katTransport"),
                ("Listrik", "katTagihan"), ("Ngopi", "katKopi"), ("Kesehatan", "katKesehatan"),
                ("Hiburan", "katHiburan"), ("Biaya Admin", "katBiaya"), ("Lainnya", "katLainnya"),
            ]
            let pemasukan = [
                ("Gaji", "katGaji"), ("Freelance", "katGaji"), ("Penjualan", "katGaji"), ("Lainnya", "katLainnya"),
            ]
            for (jenis, daftar) in [(JenisKategori.pengeluaran, pengeluaran), (.pemasukan, pemasukan)] {
                for (urutan, (nama, ikon)) in daftar.enumerated() {
                    context.insert(
                        Kategori(nama: nama, jenis: jenis, ikon: ikon, bawaan: nama == "Lainnya", urutan: urutan))
                }
            }
        }
        // Store lama: nama bawaan ikut Title Case, kecuali pemilik sudah mengubahnya.
        let kategori = try context.fetch(FetchDescriptor<Kategori>()).filter { $0.jenis == .pengeluaran }
        if !kategori.contains(where: { $0.nama == "Biaya Admin" }) {
            kategori.first { $0.nama == "Biaya admin" }?.nama = "Biaya Admin"
        }
        try context.save()
    }

    /// Baris Pengaturan yang tunggal. Ubah isinya langsung, lalu `context.save()`.
    public static func pengaturan(_ context: ModelContext) throws -> Pengaturan {
        if let ada = try context.fetch(FetchDescriptor<Pengaturan>()).first { return ada }
        let baru = Pengaturan()
        context.insert(baru)
        return baru
    }
}
