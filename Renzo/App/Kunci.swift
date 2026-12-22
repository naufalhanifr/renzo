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
@MainActor @Observable final class Kunci {
    static let bersama = Kunci()
    private var jendela: UIWindow?
    var sedangMengunci: Bool { jendela != nil }
    private var penutup: UIWindow?

    func kunci() {
        // Papan ketik milik jendela di bawahnya tetap menerima ketikan di atas layar kunci.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        guard jendela == nil,
              let baru = jendelaBaru(.alert + 1, LayarKunci { [weak self] in self?.buka() })
        else { return }
        baru.rootViewController?.view.accessibilityViewIsModal = true
        jendela = baru
    }

    /// Penutup polos selama app tidak aktif, supaya App Switcher tidak memuat isinya.
    /// Tidak meminta Face ID: dialog Face ID sendiri juga membuat app tidak aktif.
    func tutup() {
        guard penutup == nil, jendela == nil else { return }
        penutup = jendelaBaru(.alert + 2, Warna.page.ignoresSafeArea())
    }

    func lepasTutup() {
        penutup?.isHidden = true
        penutup = nil
    }

    private func jendelaBaru(_ tingkat: UIWindow.Level, _ isi: some View) -> UIWindow? {
        guard Autentikasi.adaPasscode,
              let adegan = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return nil }
        let baru = UIWindow(windowScene: adegan)
        baru.windowLevel = tingkat
        baru.rootViewController = UIHostingController(rootView: isi)
        baru.overrideUserInterfaceStyle = .light
        baru.isHidden = false
        return baru
    }

    private func buka() {
        jendela?.isHidden = true
        jendela = nil
    }
}

private struct LayarKunci: View {
    let terbuka: () -> Void
    @State private var gagal = false
    @State private var sudahMinta = false

    var body: some View {
        Terkunci(gagal: gagal) { passcode in minta(passcode: passcode) }
            // Jendela ini dibuat juga saat app pindah ke belakang; Face ID baru diminta saat tampil lagi.
            // Jendela terpisah tidak mendapat `scenePhase`, jadi keadaannya dibaca dari UIKit.
            .onAppear { mintaOtomatis() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                mintaOtomatis()
            }
    }

    private func mintaOtomatis() {
        guard UIApplication.shared.applicationState == .active, !sudahMinta else { return }
        sudahMinta = true
        minta(passcode: false)
    }

    private func minta(passcode: Bool) {
        Task {
            if await Autentikasi.minta(passcode: passcode) { terbuka() } else { gagal = true }
        }
    }
}
