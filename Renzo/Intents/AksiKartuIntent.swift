import AppIntents
import RenzoCore

struct KonfirmasiTransaksiIntent: AppIntent {
    static let title: LocalizedStringResource = "Konfirmasi transaksi"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Hasil baca") var id: String

    init() {}
    init(id: String) { self.id = id }

    @MainActor func perform() async throws -> some IntentResult {
        let context = try Penyimpanan.wadah().mainContext
        // Ketukan kedua tidak menemukan hasil bacanya lagi, jadi tidak tercatat dobel.
        if let hasil = try cariHasilBaca(id, context) { try Pencatat.konfirmasi(hasil, context) }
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

/// Hasil baca sudah ada di Perlu dicek sebelum kartu tampil. Snippet tidak bisa ditutup dari kode,
/// jadi kartunya diganti kabar supaya pemilik tahu ketukannya diterima.
struct NantiIntent: AppIntent {
    static let title: LocalizedStringResource = "Nanti"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    /// Cukup di memori: bila proses berhenti, kartunya juga sudah tidak tampil.
    @MainActor static var ditunda: Set<String> = []

    @Parameter(title: "Hasil baca") var id: String

    init() {}
    init(id: String) { self.id = id }

    @MainActor func perform() async throws -> some IntentResult {
        Self.ditunda.insert(id)
        return .result()
    }
}
