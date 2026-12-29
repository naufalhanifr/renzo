import AppIntents
import Foundation
import RenzoCore
import UIKit
import UniformTypeIdentifiers
import UserNotifications

/// Dipanggil automation Shortcuts setiap ada notifikasi dari app bank atau e-wallet.
struct CatatNotifikasiIntent: AppIntent {
    static let title: LocalizedStringResource = "Catat notifikasi"
    static let description = IntentDescription("Membaca notifikasi bank atau e-wallet, lalu menanyakan konfirmasimu.")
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
        _ = try await catat(judul: judul, isi: isi, namaApp: namaApp, idApp: idApp, diterima: diterima, layar: false)
        return .result()
    }
}

/// Aksi pertama "Catat Renzo" yang membaca layar. Mengembalikan id hasil baca bila layarnya perlu dipotret, lalu
/// popup-nya ditampilkan `LengkapiNamaIntent`; selain itu kosong dan semuanya selesai di sini.
struct CatatNotifikasiLayarIntent: AppIntent {
    static let title: LocalizedStringResource = "Catat notifikasi, cek layar"
    static let description = IntentDescription("Seperti Catat notifikasi, tetapi meminta potret layar bila nama tokonya tidak terbaca.")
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

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: try await catat(judul: judul, isi: isi, namaApp: namaApp, idApp: idApp, diterima: diterima, layar: true))
    }
}

/// Aksi kedua: nama toko dari potret layar, lalu popup. Tanpa gambar pun popup-nya tetap tampil.
struct LengkapiNamaIntent: AppIntent {
    static let title: LocalizedStringResource = "Lengkapi nama dari layar"
    static let description = IntentDescription("Membaca nama toko dari potret layar, lalu menanyakan konfirmasimu.")
    static let supportedModes: IntentModes = .background
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Hasil baca") var id: String?
    @Parameter(title: "Gambar", supportedContentTypes: [.image], inputConnectionBehavior: .connectToPreviousIntentResult)
    var gambar: IntentFile?

    static var parameterSummary: some ParameterSummary {
        Summary("Lengkapi \(\.$id) dari \(\.$gambar)")
    }

    @MainActor func perform() async throws -> some IntentResult {
        // Jalur otomatis: tidak ada galat yang tampil ke pemilik.
        // Bukan id hasil baca: notifikasi lain tidak boleh ikut ditarik.
        guard let id, UUID(uuidString: id) != nil, let context = try? Penyimpanan.wadah().mainContext else { return .result() }
        var (baris, tertutup) = ([String](), 0)
        if (try? cariHasilBaca(id, context)) != nil, let data = gambar?.data {
            // Yang tidak dikenali dianggap besar.
            let ukuran: PembacaGambar.UkuranTeks =
                switch UIApplication.shared.preferredContentSizeCategory {
                case .extraSmall, .small, .medium, .large: .biasa
                case .extraLarge, .extraExtraLarge, .extraExtraExtraLarge: .sedang
                default: .besar
                }
            (baris, tertutup) = await barisGambar(data, ukuran: ukuran)
        }
        // Diambil sesudah membaca gambar: selagi itu bisa sudah diurus di Renzo.
        let perluDicek = try? cariHasilBaca(id, context)
        if let perluDicek, !baris.isEmpty {
            _ = try? Pencatat.lengkapiDariLayar(perluDicek, baris: baris, tertutup: tertutup, context)
        }
        // Kabar cadangan ditarik; popup yang dilewatkan mengirimnya lagi.
        let pusat = UNUserNotificationCenter.current()
        pusat.removePendingNotificationRequests(withIdentifiers: [id])
        pusat.removeDeliveredNotifications(withIdentifiers: [id])
        // Sudah dikonfirmasi atau dilewati di Renzo: tidak ada popup.
        guard let perluDicek else { return .result() }
        // Arah yang tetap belum jelas, atau popup dimatikan: tetap di Perlu Dicek, kabarnya dikirim sekarang.
        guard Pencatat.kartuSesudahLayar(perluDicek) else {
            await KabarCatat.perluDicek(perluDicek)
            return .result()
        }
        try await tampilkanKartu(perluDicek, context)
        return .result()
    }
}

/// Baca gambar dibatasi: iOS memutus aksi di latar belakang sekitar 30 detik, dan popup masih harus tampil.
@MainActor private func barisGambar(_ data: Data, ukuran: PembacaGambar.UkuranTeks) async -> (baris: [String], tertutup: Int) {
    let (hasil, kirim) = AsyncStream.makeStream(of: (baris: [String], tertutup: Int).self)
    let baca = Task { kirim.yield((try? await PembacaGambar.barisLayar(dari: data, ukuran: ukuran)) ?? ([], 0)) }
    let batas = Task {
        try await Task.sleep(for: .seconds(8))
        kirim.yield(([], 0))
    }
    defer {
        baca.cancel()
        batas.cancel()
    }
    var pertama = hasil.makeAsyncIterator()
    return await pertama.next() ?? ([], 0)
}

extension AppIntent {
    /// `layar`: boleh menunda popup demi potret layar; hasilnya id hasil baca itu, selain itu kosong.
    @MainActor fileprivate func catat(
        judul: String?, isi: String?, namaApp: String?, idApp: String?, diterima: Date?, layar: Bool
    ) async throws -> String {
        let waktu = diterima.flatMap { (Pencatat.tanggalAwal...Date.now).contains($0) ? $0 : nil } ?? .now
        // Sebelum disaring: promo dan isi kosong pun membuktikan sambungannya.
        guard
            let app = StatusSambungan.terima(
                idApp: idApp, namaApp: namaApp, waktu: waktu, idSendiri: Bundle.main.bundleIdentifier)
        else { return "" }
        let context = try Penyimpanan.wadah().mainContext
        if Pencatat.kosong(judul), Pencatat.kosong(isi) {
            if let kabar = try Pencatat.tandaiTidakTerbaca(app: app, idApp: idApp, tanggal: waktu, context) {
                await KabarCatat.tidakTerbaca(kabar)
            }
            return ""
        }
        guard
            let hasil = Pembaca.baca(
                judul: judul ?? "", isi: isi ?? "", app: app,
                sendiri: try Pencatat.namaPocket(app: app, context), diterima: waktu,
                ingat: { Pencatat.ingatan($0, context) })
        else { return "" }
        let catatan = try Pencatat.catatOtomatis(
            hasil, judul: judul ?? "", isi: isi ?? "", app: app, context)
        // Tidak dipotret bila terkunci, atau popup lain sedang menutupi layar.
        if layar, !hpTerkunci, !kartuTampil, let p = try? Pencatat.perluLayar(catatan, context) {
            // Potret bisa gagal dan shortcut berhenti: kabar ini tetap sampai kecuali aksi kedua menariknya.
            await KabarCatat.perluDicek(p, sesudah: 60)
            await KabarCatat.ingatkanDicek(context)
            return p.id.uuidString
        }
        var kartu: [PerluDicek] = []
        // Notifikasi dulu: kartu bisa menunggu sampai tiga menit.
        for satu in catatan {
            switch satu {
            case .perluDicek(let perluDicek): await KabarCatat.perluDicek(perluDicek)
            case .butuhKartu(let perluDicek): kartu.append(perluDicek)
            }
        }
        await KabarCatat.ingatkanDicek(context)
        for (urutan, perluDicek) in kartu.enumerated() {
            do { try await tampilkanKartu(perluDicek, context) } catch {
                // "Nanti" menghentikan intent; kartu sisanya tidak akan tampil.
                for sisa in kartu.dropFirst(urutan + 1) { await KabarCatat.perluDicek(sisa) }
                throw error
            }
        }
        return ""
    }
}
