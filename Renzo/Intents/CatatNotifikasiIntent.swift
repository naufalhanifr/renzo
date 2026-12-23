import AppIntents
import Foundation
import RenzoCore

/// Dipanggil automation Shortcuts setiap ada notifikasi dari app bank atau e-wallet.
struct CatatNotifikasiIntent: AppIntent {
    static let title: LocalizedStringResource = "Catat notifikasi"
    static let description = IntentDescription("Membaca notifikasi bank atau e-wallet, lalu mencatatnya.")
    static let supportedModes: IntentModes = .background
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    // Semua opsional: parameter wajib yang kosong membuat Shortcuts bertanya ke pemilik.
    @Parameter(title: "Judul") var judul: String?
    @Parameter(title: "Isi") var isi: String?
    @Parameter(title: "Nama app") var namaApp: String?
    /// Bundle ID pengirim. Didahulukan karena nama di Home Screen tidak bisa dipastikan.
    @Parameter(title: "ID app") var idApp: String?
    /// Waktu notifikasi tiba. Notifikasi bisa mengantre di belakang kartu yang masih tampil.
    @Parameter(title: "Waktu") var diterima: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Catat notifikasi dari \(\.$namaApp)") {
            \.$judul
            \.$isi
            \.$idApp
            \.$diterima
        }
    }

    @MainActor func perform() async throws -> some IntentResult {
        let waktu = diterima.flatMap { (Pencatat.tanggalAwal...Date.now).contains($0) ? $0 : nil } ?? .now
        // Sebelum disaring: promo dan isi kosong pun membuktikan sambungannya.
        guard
            let app = StatusSambungan.terima(
                idApp: idApp, namaApp: namaApp, waktu: waktu, idSendiri: Bundle.main.bundleIdentifier)
        else { return .result() }
        let context = try Penyimpanan.wadah().mainContext
        if (judul ?? "").isEmpty, (isi ?? "").isEmpty {
            try Pencatat.tandaiTidakTerbaca(app: app, tanggal: waktu, context)
            return .result()
        }
        guard
            let hasil = Pembaca.baca(
                judul: judul ?? "", isi: isi ?? "", app: app, diterima: waktu,
                ingat: { Pencatat.ingatan($0, context) })
        else { return .result() }
        let catatan = try Pencatat.catatOtomatis(hasil, judul: judul ?? "", isi: isi ?? "", app: app, context)
        var kartu: [PerluDicek] = []
        var bayarBills = false
        // Notifikasi dulu: kartu bisa menunggu sampai tiga menit.
        for satu in catatan {
            switch satu {
            case .tercatat(let transaksi, let lama):
                bayarBills = bayarBills || transaksi.bills != nil
                await KabarCatat.tercatat(transaksi, menggantikan: lama, context)
            case .perluDicek(let perluDicek): await KabarCatat.perluDicek(perluDicek)
            case .butuhKartu(let perluDicek): kartu.append(perluDicek)
            }
        }
        if bayarBills { try? await PengingatBills.jadwalkan(context, mintaIzin: false) }
        for (urutan, perluDicek) in kartu.enumerated() {
            do { try await tampilkanKartu(perluDicek, context) } catch {
                // "Nanti" menghentikan intent; kartu sisanya tidak akan tampil.
                for sisa in kartu.dropFirst(urutan + 1) { await KabarCatat.perluDicek(sisa) }
                throw error
            }
        }
        return .result()
    }
}
