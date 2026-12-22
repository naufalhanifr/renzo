import AppIntents
import Foundation
import RenzoCore

/// Dipanggil automation Shortcuts setiap ada notifikasi dari app bank atau e-wallet.
struct CatatNotifikasiIntent: AppIntent {
    static let title: LocalizedStringResource = "Catat notifikasi"
    static let description = IntentDescription("Membaca notifikasi bank atau e-wallet, lalu menampilkan kartu konfirmasi.")
    static let supportedModes: IntentModes = .background
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    // Semua opsional: parameter wajib yang kosong membuat Shortcuts bertanya ke pemilik.
    @Parameter(title: "Judul") var judul: String?
    @Parameter(title: "Isi") var isi: String?
    @Parameter(title: "Nama app") var namaApp: String?
    /// Bundle ID pengirim. Didahulukan karena nama di Home Screen tidak bisa dipastikan.
    @Parameter(title: "ID app") var idApp: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Catat notifikasi dari \(\.$namaApp)") {
            \.$judul
            \.$isi
            \.$idApp
        }
    }

    @MainActor private static var kartuTampil = false

    @MainActor func perform() async throws -> some IntentResult {
        let app = AplikasiDidukung.nama(idApp: idApp) ?? namaApp ?? ""
        let context = try Penyimpanan.wadah().mainContext
        if (judul ?? "").isEmpty, (isi ?? "").isEmpty {
            try Pencatat.tandaiTidakTerbaca(app: app, tanggal: .now, context)
            return .result()
        }
        guard
            let hasil = Pembaca.baca(judul: judul ?? "", isi: isi ?? "", app: app, diterima: .now),
            let perluDicek = try Pencatat.simpanKePerluDicek(hasil, app: app, context)
        else { return .result() }
        // iOS menolak kartu kedua selagi yang pertama tampil; yang menyusul cukup menunggu di Perlu dicek.
        // Jenis yang belum pasti hanya bisa dipilih di Renzo, jadi tanpa kartu.
        guard !Self.kartuTampil, !perluDicek.belumPasti else { return .result() }
        Self.kartuTampil = true
        defer { Self.kartuTampil = false }
        let id = perluDicek.id
        let mirip = try Pencatat.mirip(perluDicek, context) != nil
        // "Nanti", kartu yang diusap, dan waktu habis melempar galat yang sama, jadi penolakan tidak boleh
        // menghapus apa pun: hasil bacanya tetap di Perlu dicek.
        try await requestConfirmation(
            actionName: .custom(
                acceptLabel: mirip ? "Beda, simpan" : "Konfirmasi", acceptAlternatives: [],
                denyLabel: "Nanti", denyAlternatives: [], destructive: false),
            snippetIntent: KartuSnippet(id: id))
        // Dibaca ulang: isinya bisa sudah diubah atau dilewati lewat kartu.
        guard let akhir = try cariHasilBaca(id.uuidString, context) else { return .result() }
        do { try Pencatat.konfirmasi(akhir, context) } catch is GalatCatat { throw GalatKartu.belumLengkap }
        return .result()
    }
}

enum GalatKartu: Error, CustomLocalizedStringResourceConvertible {
    case belumLengkap

    var localizedStringResource: LocalizedStringResource {
        "Isinya belum lengkap. Buka Perlu dicek di Renzo untuk melengkapi."
    }
}
