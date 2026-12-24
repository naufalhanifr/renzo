import Foundation

/// Setelan "Popup Konfirmasi" untuk notifikasi. Mati: hasil bacanya langsung ke Perlu Dicek, tetap tanpa tercatat.
/// Di `UserDefaults`, tidak ikut cadangan.
public enum PopupKonfirmasi {
    private static let kunci = "popupKonfirmasiMati"

    /// Diisi hanya oleh tes.
    @TaskLocal public static var suite: String?
    private static var simpan: UserDefaults { suite.flatMap { UserDefaults(suiteName: $0) } ?? .standard }

    /// Bawaan menyala.
    public static var menyala: Bool {
        get { !simpan.bool(forKey: kunci) }
        set { simpan.set(!newValue, forKey: kunci) }
    }
}
