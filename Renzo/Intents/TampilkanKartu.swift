import AppIntents
import Foundation
import RenzoCore
import SwiftData

@MainActor private var kartuTampil = false
/// Diisi selagi kartu tampil.
@MainActor var tutupKartu: (() -> Void)?
/// Shortcuts memutus sekitar 4 menit.
private let batasKartu = Duration.seconds(180)

extension AppIntent {
    /// Kartu konfirmasi sistem untuk satu hasil baca, lalu mencatatnya bila pemilik setuju.
    @MainActor func tampilkanKartu(_ perluDicek: PerluDicek, _ context: ModelContext) async throws {
        guard !perluDicek.belumPasti else { return }
        let id = perluDicek.id.uuidString
        let dariNotifikasi = perluDicek.sumber == .notifikasi
        // Kartu dari notifikasi yang berakhir tanpa tercatat (juga "Nanti", diusap, diputus iOS, atau tidak sempat
        // tampil) dikabarkan satu kali. "Sama, lewati" sudah menghapus hasil bacanya.
        func kabari() async {
            if dariNotifikasi, let sisa = try? cariHasilBaca(id, context) { await KabarCatat.perluDicek(sisa) }
        }
        do { try await kartu(perluDicek, context) } catch {
            await kabari()
            throw error
        }
        await kabari()
    }

    @MainActor private func kartu(_ perluDicek: PerluDicek, _ context: ModelContext) async throws {
        // iOS menolak kartu kedua selagi yang pertama tampil; yang menyusul cukup menunggu di Perlu dicek.
        // Jenis yang belum pasti hanya bisa dipilih di Renzo, jadi tanpa kartu.
        guard !kartuTampil else { return }
        kartuTampil = true
        defer { kartuTampil = false }
        let id = perluDicek.id
        let mirip = try Pencatat.mirip(perluDicek, context) != nil
        // "Nanti", kartu yang diusap, dan waktu habis melempar galat yang sama, jadi penolakan tidak boleh
        // menghapus apa pun: hasil bacanya tetap di Perlu dicek.
        // Kartu yang dibiarkan membuat Shortcuts melapor "Timed Out"; intent selesai sendiri sebelum itu.
        let (jawaban, kirim) = AsyncStream.makeStream(of: Result<Bool, Error>.self)
        let tanya = Task { @MainActor in
            do {
                try await requestConfirmation(
                    actionName: .custom(
                        acceptLabel: mirip ? "Beda, simpan" : "Konfirmasi", acceptAlternatives: [],
                        denyLabel: "Nanti", denyAlternatives: [], destructive: false),
                    snippetIntent: KartuSnippet(id: id))
                kirim.yield(.success(true))
            } catch { kirim.yield(.failure(error)) }
        }
        let batas = Task {
            try await Task.sleep(for: batasKartu)
            kirim.yield(.success(false))
        }
        defer { batas.cancel() }
        // Tombol sistem tidak bisa disembunyikan; sesudah "Sama, lewati" intent diakhiri supaya kartunya tutup.
        tutupKartu = {
            Task {
                try? await Task.sleep(for: .seconds(2))
                kirim.yield(.success(false))
            }
        }
        defer { tutupKartu = nil }
        var pertama = jawaban.makeAsyncIterator()
        guard try await pertama.next()?.get() == true else { return tanya.cancel() }
        // Dibaca ulang: isinya bisa sudah diubah atau dilewati lewat kartu.
        guard let akhir = try cariHasilBaca(id.uuidString, context) else { return }
        do {
            let (transaksi, lama) = try Pencatat.konfirmasiGabung(akhir, context)
            if let lama { await KabarCatat.tercatat(transaksi, menggantikan: lama) }
        } catch is GalatCatat { throw GalatKartu.belumLengkap }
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
