import LocalAuthentication
import RenzoUI
import SwiftUI

/// Face ID dengan cadangan passcode iPhone.
@MainActor enum Autentikasi {
    /// `passcode: false` hanya biometrik, supaya kegagalannya tampil di layar Renzo.
    static func minta(passcode: Bool) async -> Bool {
        let konteks = LAContext()
        let aturan: LAPolicy = passcode ? .deviceOwnerAuthentication : .deviceOwnerAuthenticationWithBiometrics
        do {
            return try await konteks.evaluatePolicy(aturan, localizedReason: "Buka Renzo untuk melihat uangmu.")
        } catch {
            return false
        }
    }

    static func aktifkan() async -> HasilFaceID {
        guard adaPasscode else { return .tanpaPasscode }
        return await minta(passcode: true) ? .aktif : .batal
    }

    /// Tanpa passcode di HP tidak ada yang bisa diminta, jadi data tidak boleh terkunci selamanya.
    static var adaPasscode: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }
}

/// Kunci di jendela tersendiri, supaya menutupi juga lembar dan dialog tanpa menghapus isinya.
@MainActor final class Kunci {
    static let bersama = Kunci()
    private var jendela: UIWindow?

    func kunci() {
        guard jendela == nil, Autentikasi.adaPasscode,
              let adegan = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        let baru = UIWindow(windowScene: adegan)
        baru.windowLevel = .alert + 1
        baru.rootViewController = UIHostingController(rootView: LayarKunci { [weak self] in self?.buka() })
        baru.overrideUserInterfaceStyle = .light
        baru.isHidden = false
        jendela = baru
    }

    private func buka() {
        jendela?.isHidden = true
        jendela = nil
    }
}

private struct LayarKunci: View {
    @Environment(\.scenePhase) private var fase
    let terbuka: () -> Void
    @State private var gagal = false
    @State private var sudahMinta = false

    var body: some View {
        Terkunci(gagal: gagal) { passcode in minta(passcode: passcode) }
            // Jendela ini dibuat juga saat app pindah ke belakang; Face ID baru diminta saat tampil lagi.
            .task(id: fase) {
                guard fase == .active, !sudahMinta else { return }
                sudahMinta = true
                minta(passcode: false)
            }
    }

    private func minta(passcode: Bool) {
        Task {
            if await Autentikasi.minta(passcode: passcode) { terbuka() } else { gagal = true }
        }
    }
}
