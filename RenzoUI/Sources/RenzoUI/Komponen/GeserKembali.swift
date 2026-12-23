import SwiftUI

/// Geser dari tepi kiri untuk kembali. UIKit mematikannya bila bar bawaan disembunyikan,
/// jadi dinyalakan lagi dari header buatan sendiri.
struct GeserKembali: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController { Pemasang() }
    func updateUIViewController(_ layar: UIViewController, context: Context) {}

    private final class Pemasang: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            navigationController?.interactivePopGestureRecognizer?.delegate = PenjagaGeser.bersama
        }
    }
}

/// Satu untuk semua tumpukan navigasi, karena `delegate` hanya dipegang lemah.
@MainActor final class PenjagaGeser: NSObject, UIGestureRecognizerDelegate {
    static let bersama = PenjagaGeser()
    /// Jumlah dialog atau kartu yang menutupi layar; selama itu panah kembali tidak bisa diketuk.
    var tertutup = 0

    func gestureRecognizerShouldBegin(_ gerak: UIGestureRecognizer) -> Bool {
        guard tertutup == 0, let tumpukan = gerak.view?.next as? UINavigationController else { return false }
        // Di layar akar tidak ada yang bisa dikembalikan; dibiarkan mulai, layarnya bisa macet.
        return tumpukan.viewControllers.count > 1
    }
}
