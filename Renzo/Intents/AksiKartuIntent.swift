import AppIntents
import Observation
import RenzoCore
import SwiftData

/// Hasil baca yang harus dibuka app: isian yang tidak bisa diubah di dalam snippet.
@Observable @MainActor final class Tujuan {
    static let bersama = Tujuan()
    var hasilBaca: UUID?
}

/// Isian yang pilihannya tampil di dalam kartu snippet.
enum IsianPilihan: String, AppEnum {
    case kategori, pocket, pocketTujuan

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Isian"
    static let caseDisplayRepresentations: [IsianPilihan: DisplayRepresentation] = [
        .kategori: "Kategori", .pocket: "Pocket", .pocketTujuan: "Pocket tujuan",
    ]
}

/// Mengganti isi kartu jadi daftar pilihan.
struct BukaPilihanIntent: AppIntent {
    static let title: LocalizedStringResource = "Ubah isian"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    /// Cukup di memori: bila proses berhenti, kartunya juga sudah tidak tampil.
    @MainActor static var terbuka: [String: IsianPilihan] = [:]

    @Parameter(title: "Hasil baca") var id: String
    @Parameter(title: "Isian") var isian: IsianPilihan

    init() {}
    init(id: String, isian: IsianPilihan) {
        self.id = id
        self.isian = isian
    }

    @MainActor func perform() async throws -> some IntentResult {
        Self.terbuka[id] = isian
        return .result()
    }
}

/// Memasang pilihan lalu kembali ke kartu. `pilihan` kosong berarti "Kembali".
struct PilihIntent: AppIntent {
    static let title: LocalizedStringResource = "Pilih"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Hasil baca") var id: String
    @Parameter(title: "Pilihan") var pilihan: String?

    init() {}
    init(id: String, pilihan: UUID?) {
        self.id = id
        self.pilihan = pilihan?.uuidString
    }

    @MainActor func perform() async throws -> some IntentResult {
        let isian = BukaPilihanIntent.terbuka.removeValue(forKey: id)
        let context = try Penyimpanan.wadah().mainContext
        guard let dipilih = pilihan.flatMap({ UUID(uuidString: $0) }), let hasil = try cariHasilBaca(id, context)
        else { return .result() }
        switch isian {
        case .kategori: hasil.kategori = try context.fetch(FetchDescriptor<Kategori>()).first { $0.id == dipilih }
        case .pocket: hasil.pocket = try context.fetch(FetchDescriptor<Pocket>()).first { $0.id == dipilih }
        case .pocketTujuan: hasil.pocketTujuan = try context.fetch(FetchDescriptor<Pocket>()).first { $0.id == dipilih }
        case nil: break
        }
        try context.save()
        return .result()
    }
}

/// Nominal, Judul, Tanggal, dan Pengeluaran asal diubah di dalam app.
struct BukaHasilBacaIntent: AppIntent {
    static let title: LocalizedStringResource = "Buka di Renzo"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: "Hasil baca") var id: String

    init() {}
    init(id: String) { self.id = id }

    @MainActor func perform() async throws -> some IntentResult {
        Tujuan.bersama.hasilBaca = UUID(uuidString: id)
        CatatNotifikasiIntent.menunggu[id]?.cancel()
        return .result()
    }
}

/// "Sama, lewati" di Mirip transaksi.
struct LewatiIntent: AppIntent {
    static let title: LocalizedStringResource = "Lewati transaksi"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Hasil baca") var id: String

    init() {}
    init(id: String) { self.id = id }

    @MainActor func perform() async throws -> some IntentResult {
        let context = try Penyimpanan.wadah().mainContext
        if let hasil = try cariHasilBaca(id, context) { try Pencatat.lewati(hasil, context) }
        return .result()
    }
}
