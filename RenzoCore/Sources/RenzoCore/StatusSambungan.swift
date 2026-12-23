import Foundation

/// Kapan notifikasi terakhir tiap app sampai ke Renzo, untuk "Setup dipandu". Hanya nama app dan waktunya.
/// Di UserDefaults, bukan basis data: sambungannya milik HP ini, jadi tidak ikut cadangan.
@MainActor public enum StatusSambungan {
    private static let kunci = "notifikasiTerakhir"

    /// Menandai sambungan, lalu memberi nama app yang notifikasinya perlu dibaca. `nil`: dari Renzo sendiri,
    /// yang bila dibaca memicu notifikasi baru tanpa henti.
    public static func terima(
        idApp: String?, namaApp: String?, waktu: Date, idSendiri: String?, _ simpan: UserDefaults = .standard
    ) -> String? {
        let sendiri = idApp.flatMap { $0.isEmpty ? nil : $0 }.map { $0 == idSendiri } ?? (namaApp == "Renzo")
        let app = sendiri ? "Renzo" : AplikasiDidukung.nama(idApp: idApp) ?? namaApp ?? ""
        catat(app: app, waktu: waktu, simpan)
        return sendiri ? nil : app
    }

    public static func catat(app: String, waktu: Date, _ simpan: UserDefaults = .standard) {
        let nama = NamaTeks.rapikan(app)
        guard !nama.isEmpty else { return }
        var semua = isi(simpan)
        let baku = AplikasiDidukung.cocokkan(nama) ?? semua.keys.first { NamaTeks.sama($0, nama) } ?? nama
        guard semua[baku].map({ $0 < waktu }) ?? true else { return }
        semua[baku] = waktu
        // Shortcut yang salah diatur bisa meneruskan isi notifikasi sebagai nama app.
        while semua.count > 50, let lama = semua.min(by: { $0.value < $1.value }) { semua[lama.key] = nil }
        simpan.set(semua, forKey: kunci)
    }

    /// `nil`: belum ada notifikasi masuk dari app ini. `app` boleh `AplikasiNotifikasi.app`.
    public static func terakhir(app: String, _ simpan: UserDefaults = .standard) -> Date? {
        let baku = AplikasiDidukung.cocokkan(app) ?? app
        return isi(simpan).first { NamaTeks.sama($0.key, baku) }?.value
    }

    private static func isi(_ simpan: UserDefaults) -> [String: Date] {
        simpan.dictionary(forKey: kunci) as? [String: Date] ?? [:]
    }
}
