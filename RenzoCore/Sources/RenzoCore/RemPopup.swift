import Foundation

/// Popup dari app chat (Gojek dan Shopee) yang ditutup tanpa Konfirmasi: 15 menit berikutnya hasil baca app itu
/// masuk Perlu dicek tanpa popup, supaya chat palsu tidak menahan popup bank. Bank dan e-wallet tidak direm.
public enum RemPopup {
    static let lama: TimeInterval = 15 * 60
    private static let kunci = "remPopup"

    /// Diisi hanya oleh tes.
    @TaskLocal public static var suite: String?
    private static var simpan: UserDefaults { suite.flatMap { UserDefaults(suiteName: $0) } ?? .standard }

    private static func chat(_ app: String?) -> String? {
        app.flatMap { AplikasiDidukung.cocokkan($0) }.flatMap { ["Gojek", "Shopee"].contains($0) ? $0 : nil }
    }

    private static var isi: [String: [Double]] {
        get { simpan.dictionary(forKey: kunci) as? [String: [Double]] ?? [:] }
        set { simpan.set(newValue, forKey: kunci) }
    }

    /// Popup app ini ditutup, di-"Nanti", atau dibiarkan.
    public static func tutup(app: String?, sekarang: Date = .now) {
        guard let app = chat(app) else { return }
        isi[app] = [sekarang.timeIntervalSince1970 + lama, 0]
    }

    /// `nil`: popup boleh tampil. Selain itu hasil baca ke berapa yang ditahan, untuk satu notifikasi per app.
    public static func tahan(app: String?, sekarang: Date = .now) -> Int? {
        guard let app = chat(app), let rem = isi[app], rem.count == 2, sekarang.timeIntervalSince1970 < rem[0]
        else { return nil }
        isi[app] = [rem[0], rem[1] + 1]
        return Int(rem[1]) + 1
    }
}
