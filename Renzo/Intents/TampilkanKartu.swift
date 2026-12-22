import AppIntents
import Foundation
import RenzoCore
import SwiftData

@MainActor private var kartuTampil = false

extension AppIntent {
    /// Kartu konfirmasi sistem untuk satu hasil baca, lalu mencatatnya bila pemilik setuju.
    @MainActor func tampilkanKartu(_ perluDicek: PerluDicek, _ context: ModelContext) async throws {
        // iOS menolak kartu kedua selagi yang pertama tampil; yang menyusul cukup menunggu di Perlu dicek.
        // Jenis yang belum pasti hanya bisa dipilih di Renzo, jadi tanpa kartu.
        guard !kartuTampil, !perluDicek.belumPasti else { return }
        kartuTampil = true
        defer { kartuTampil = false }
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
        guard let akhir = try cariHasilBaca(id.uuidString, context) else { return }
        do { try Pencatat.konfirmasi(akhir, context) } catch is GalatCatat { throw GalatKartu.belumLengkap }
    }
}

enum GalatKartu: Error, CustomLocalizedStringResourceConvertible {
    case belumLengkap, tidakTerbaca, sudahTercatat

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .belumLengkap: "Isinya belum lengkap. Buka Perlu dicek di Renzo untuk melengkapi."
        case .tidakTerbaca: "Tidak ada transaksi yang terbaca di gambar ini."
        case .sudahTercatat: "Transaksi ini sudah tercatat."
        }
    }
}
