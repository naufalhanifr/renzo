import UIKit

/// Membuka file shortcut yang ikut di app lewat menu "Buka di…", tempat user memilih Shortcuts.
@MainActor final class PasangShortcut: NSObject, @MainActor UIDocumentInteractionControllerDelegate {
    /// Dipegang selama menunya tampil; tanpa ini menunya langsung hilang.
    private static var aktif: PasangShortcut?

    private let pengendali: UIDocumentInteractionController
    private let terkirim: () -> Void

    private init(file: URL, terkirim: @escaping () -> Void) {
        pengendali = UIDocumentInteractionController(url: file)
        self.terkirim = terkirim
        super.init()
        pengendali.delegate = self
    }

    /// `false` bila file atau menunya tidak bisa dibuka. `terkirim` hanya dipanggil bila Shortcuts dipilih,
    /// jadi menutup menu tanpa memilih tidak mengubah apa pun.
    static func buka(_ nama: String, terkirim: @escaping () -> Void = {}) -> Bool {
        let jendela = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        var atas = jendela?.rootViewController
        while let lanjut = atas?.presentedViewController { atas = lanjut }
        guard let file = Bundle.main.url(forResource: nama, withExtension: "shortcut"), let tampilan = atas?.view
        else { return false }
        let baru = PasangShortcut(file: file, terkirim: terkirim)
        aktif = baru
        let bawah = CGRect(x: tampilan.bounds.midX, y: tampilan.bounds.maxY, width: 0, height: 0)
        return baru.pengendali.presentOpenInMenu(from: bawah, in: tampilan, animated: true)
    }

    func documentInteractionController(
        _ controller: UIDocumentInteractionController, willBeginSendingToApplication application: String?
    ) {
        if application?.hasPrefix("com.apple.shortcuts") != false { terkirim() }
    }
}

extension URL {
    static let catatRenzo = URL(string: "shortcuts://open-shortcut?name=Catat%20Renzo")!
}

extension PesanToast {
    static let catatRenzoGagal = PesanToast("Catat Renzo tidak bisa dibuka.", nada: .bahaya)
    static let shortcutGagal = PesanToast("Shortcut tidak bisa dibuka.", nada: .bahaya)
}
