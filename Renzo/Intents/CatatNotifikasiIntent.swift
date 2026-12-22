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

    // shortcut: kartu berupa snippet hasil, jadi ada tombol "Done" bawaan di bawahnya. `requestConfirmation`
    // tidak menampilkan apa pun saat dipanggil dari automation (simulator iOS 27.3).
    @MainActor func perform() async throws -> some IntentResult & ShowsSnippetIntent {
        let app = AplikasiDidukung.nama(idApp: idApp) ?? namaApp ?? ""
        guard
            let hasil = Pembaca.baca(judul: judul ?? "", isi: isi ?? "", app: app, diterima: .now),
            let perluDicek = try Pencatat.simpanKePerluDicek(hasil, app: app, Penyimpanan.wadah().mainContext)
        else { return .result(snippetIntent: EmptySnippetIntent()) }
        return .result(snippetIntent: KartuSnippet(id: perluDicek.id))
    }
}
