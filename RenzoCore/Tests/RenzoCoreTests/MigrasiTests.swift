import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// `store-4b5be55` dan `cadangan-4b5be55` dibuat oleh `ContohData` kode 4b5be55, versi yang terpasang di HP.
@MainActor struct MigrasiTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    var store: URL { folder.appending(path: "renzo.store") }
    var cadangan: URL { folder.appending(path: Migrasi.berkas) }
    /// Saldo di layar Pocket menurut data contoh 4b5be55.
    let saldo = [
        "Tunai": 750_000, "Mandiri": 18_350_000, "Jago": 9_420_000, "BCA": 6_540_000, "SeaBank": 3_100_000,
        "GoPay": 1_275_000, "OVO": 485_000, "BNI": 1_200_000,
    ]

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: try fixture("store-4b5be55", "store"), to: store)
    }

    private func fixture(_ nama: String, _ akhiran: String) throws -> URL {
        try #require(Bundle.module.url(forResource: nama, withExtension: akhiran, subdirectory: "Fixtures"))
    }

    /// Membuka store tanpa menjalankan migrasi data. Model sekarang, supaya isinya bisa dibaca dan diubah.
    private func mentah() throws -> ModelContext {
        let skema = Schema(versionedSchema: SkemaV3.self)
        let wadah = try ModelContainer(
            for: skema, configurations: ModelConfiguration(schema: skema, url: store, cloudKitDatabase: .none))
        tertahanMigrasi.append(wadah)
        return ModelContext(wadah)
    }

    private func semua<M: PersistentModel>(_ tipe: M.Type, _ context: ModelContext) throws -> [M] {
        try context.fetch(FetchDescriptor<M>())
    }

    /// Jumlah, nominal, penunjuk Pocket, dan Saldo sama dengan cadangan yang ditulis kode 4b5be55.
    private func samaDenganAsal(_ context: ModelContext) throws {
        let data = try Data(contentsOf: try fixture("cadangan-4b5be55", "json"))
        let asal = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        func baris(_ kunci: String, _ isian: [String]) throws -> Set<String> {
            Set(try #require(asal[kunci] as? [[String: Any]]).map { b in
                isian.map { b[$0].map { "\($0)" } ?? "-" }.joined(separator: "|")
            })
        }
        func gabung(_ isi: [Any?]) -> String { isi.map { $0.map { "\($0)" } ?? "-" }.joined(separator: "|") }
        let transaksi = try semua(Transaksi.self, context)
        #expect(transaksi.count == 86)
        #expect(
            Set(transaksi.map { gabung([$0.id.uuidString, $0.nominal, $0.jenis.rawValue, $0.pocket?.id.uuidString, $0.pocketTujuan?.id.uuidString]) })
                == (try baris("transaksi", ["id", "nominal", "jenis", "pocket", "pocketTujuan"])))
        #expect(
            Set(try semua(Bills.self, context).map { gabung([$0.id.uuidString, $0.nominal]) })
                == (try baris("bills", ["id", "nominal"])))
        #expect(
            Set(try semua(PerluDicek.self, context).map { gabung([$0.id.uuidString, $0.nominal]) })
                == (try baris("perluDicek", ["id", "nominal"])))
        #expect(try semua(Budget.self, context).map(\.nominal).sorted() == [900_000, 1_000_000, 1_500_000, 2_000_000, 2_000_000])
        let pocket = try semua(Pocket.self, context)
        #expect(Dictionary(uniqueKeysWithValues: pocket.map { ($0.nama, Hitung.saldo($0)) }) == saldo)
    }

    private func sudahMigrasi(_ context: ModelContext) throws {
        #expect(try !Migrasi.perlu(context))
        let transaksi = try semua(Transaksi.self, context).filter { $0.jenis == .pengeluaran || $0.jenis == .pemasukan }
        #expect(transaksi.allSatisfy { $0.kategori?.bisaDipilih == true })
        #expect(try semua(Bills.self, context).allSatisfy { $0.kategori?.bisaDipilih == true })
        let ngopi = try semua(Kategori.self, context).filter { $0.nama == "Ngopi" }
        #expect(ngopi.map { $0.induk?.nama } == ["Makan"])
    }

    /// Container yang dipakai intent notifikasi, sebelum app pernah dibuka.
    @Test func dibukaLangsungBermigrasiSekaliDanCadangannyaBisaDipulihkan() throws {
        let wadah = try wadahUji(url: store)
        let context = ModelContext(wadah)
        try samaDenganAsal(context)
        try sudahMigrasi(context)
        #expect(RenzoStore.cadanganSebelumPembaruan(wadah) != nil)
        let jumlah = try context.fetchCount(FetchDescriptor<Kategori>())
        #expect(try ModelContext(wadahUji(url: store)).fetchCount(FetchDescriptor<Kategori>()) == jumlah)

        let data = try Data(contentsOf: cadangan)
        #expect(String(decoding: data, as: UTF8.self).contains("\"versi\":2"))
        let lain = ModelContext(try wadahUji())
        try Cadangan.impor(data, lain)
        try samaDenganAsal(lain)
        try sudahMigrasi(lain)
    }

    @Test func gagalMencadangkanBerartiTidakMigrasi() throws {
        // Folder di tempat berkas cadangan: penulisan gagal.
        try FileManager.default.createDirectory(at: cadangan.appending(path: "isi"), withIntermediateDirectories: true)
        let context = ModelContext(try wadahUji(url: store))
        #expect(try Migrasi.perlu(context))
        #expect(try context.fetchCount(FetchDescriptor<Kategori>()) == 13)
        try samaDenganAsal(context)

        try FileManager.default.removeItem(at: cadangan)
        let lagi = ModelContext(try wadahUji(url: store))
        try sudahMigrasi(lagi)
        try samaDenganAsal(lagi)
    }

    /// Selama migrasi belum bisa jalan, Kategori tanpa sub tetap bisa dipilih, dicatat, dan dipakai Bills.
    @Test func tanpaMigrasiTetapBisaDipakai() throws {
        try FileManager.default.createDirectory(at: cadangan.appending(path: "isi"), withIntermediateDirectories: true)
        let context = ModelContext(try wadahUji(url: store))
        try RenzoStore.isiAwal(context, penanda: UserDefaults(suiteName: "uji-migrasi-\(UUID().uuidString)")!)
        #expect(try Migrasi.perlu(context))
        let kategori = try semua(Kategori.self, context).filter { $0.jenis == .pengeluaran }
        #expect(DaftarPilihan.kategori(kategori, terpilih: nil).isi.isEmpty == false)
        let makan = try #require(kategori.first { $0.nama == "Makan" })
        let pocket = try #require(try semua(Pocket.self, context).first)
        let p = PerluDicek(
            sumber: .notifikasi, nominal: 1_000, jenis: .pengeluaran, judul: "Uji", tanggal: .now, pocket: pocket,
            kategori: makan)
        context.insert(p)
        #expect(try Pencatat.konfirmasi(p, context).kategori === makan)
        try KelolaBills.simpan(
            IsianBills(
                jenis: .bills, nama: "Iuran Uji", nominal: 1_000, jatuhTempoPertama: .now, pocket: pocket,
                kategori: makan), context)
    }

    @Test func terputusSebelumSimpanDiulangDariDataLama() throws {
        try Migrasi.ubah(try mentah())
        let lama = try mentah()
        #expect(try Migrasi.perlu(lama) && lama.fetchCount(FetchDescriptor<Kategori>()) == 13)
        try samaDenganAsal(lama)
        let context = ModelContext(try wadahUji(url: store))
        try sudahMigrasi(context)
        try samaDenganAsal(context)
    }

    /// Data yang sudah terlanjur: asal Refund (menunggu dan tercatat) bukan Pengeluaran lagi. Migrasi tetap jalan;
    /// gagalnya tidak akan kelihatan di HP.
    @Test func asalRefundSalahTetapBermigrasi() throws {
        let lama = try mentah()
        let asal = try #require(try semua(Transaksi.self, lama).first { $0.jenis == .pengeluaran })
        let pocket = try #require(asal.pocket)
        let menunggu = PerluDicek(
            sumber: .notifikasi, nominal: 1_000, jenis: .refund, judul: "Uji", tanggal: asal.tanggal, pocket: pocket,
            kategori: nil)
        lama.insert(menunggu)
        let tercatat = Transaksi(jenis: .refund, nominal: 1_000, judul: "Uji", tanggal: asal.tanggal, pocket: pocket)
        lama.insert(tercatat)
        (menunggu.refundDari, tercatat.refundDari, asal.jenis) = (asal, asal, .pemasukan)
        try lama.save()

        let context = ModelContext(try wadahUji(url: store))
        #expect(try !Migrasi.perlu(context))
        let lain = ModelContext(try wadahUji())
        try Cadangan.impor(try Data(contentsOf: cadangan), lain)
        #expect(try lain.fetchCount(FetchDescriptor<Transaksi>()) == 87)
    }

    @Test func cadanganDihapusSesudahTigaPuluhHari() throws {
        let context = ModelContext(try wadahUji(url: store))
        try Migrasi.jalankan(context, folder: folder, sekarang: .now + 29 * 86_400)
        #expect(FileManager.default.fileExists(atPath: cadangan.path))
        try Migrasi.jalankan(context, folder: folder, sekarang: .now + 31 * 86_400)
        #expect(!FileManager.default.fileExists(atPath: cadangan.path))
    }

    @Test func perluDicekMenumpukTetapTercadangDanPulih() throws {
        let lama = try mentah()
        for _ in 0..<5_000 {
            lama.insert(PerluDicek(sumber: .notifikasi, nominal: 1_000, jenis: .pengeluaran, judul: "Uji", tanggal: .now, pocket: nil, kategori: nil))
        }
        try lama.save()
        try sudahMigrasi(ModelContext(try wadahUji(url: store)))
        let lain = ModelContext(try wadahUji())
        try Cadangan.impor(try Data(contentsOf: cadangan), lain)
        #expect(try lain.fetchCount(FetchDescriptor<PerluDicek>()) == 5_003)
    }

    @Test func imporCadanganLamaIkutBermigrasi() throws {
        let context = ModelContext(try wadahUji())
        try Cadangan.impor(try Data(contentsOf: try fixture("cadangan-4b5be55", "json")), context)
        try samaDenganAsal(context)
        try sudahMigrasi(context)
    }
}

@MainActor private var tertahanMigrasi: [ModelContainer] = []
