import AppIntents
import Foundation
import RenzoCore
import UniformTypeIdentifiers

/// Dipanggil lewat Back Tap atau bagikan: screenshot bukti transfer atau bayar jadi kartu konfirmasi.
struct BacaScreenshotIntent: AppIntent {
    static let title: LocalizedStringResource = "Baca screenshot"
    static let description = IntentDescription("Membaca screenshot bukti transaksi, lalu menampilkan kartu konfirmasi.")
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Gambar", supportedContentTypes: [.image], inputConnectionBehavior: .connectToPreviousIntentResult)
    var gambar: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("Baca \(\.$gambar)")
    }

    @MainActor func perform() async throws -> some IntentResult {
        // Gambar hanya dibaca di memori, tidak disalin atau disimpan.
        let baris = try await PembacaGambar.baris(dari: gambar.data)
        guard let hasil = Pembaca.baca(baris: baris, diterima: .now) else { throw GalatKartu.tidakTerbaca }
        let context = try Penyimpanan.wadah().mainContext
        guard let perluDicek = try Pencatat.simpanDariGambar(hasil, baris: baris, sumber: .screenshot, context)
        else { throw GalatKartu.sudahTercatat }
        try await tampilkanKartu(perluDicek, context)
        return .result()
    }
}
