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

extension View {
    /// Layar penuh untuk tempat yang tidak bisa mendorong sendiri (lembar, akar app): tetap masuk dari kanan
    /// dan bisa digeser kembali, sementara yang di bawahnya utuh. `isi` menerima cara menutup dirinya.
    func halaman<Isi: View>(
        tampil: Binding<Bool>, selesai: (() -> Void)? = nil,
        @ViewBuilder isi: @escaping (_ tutup: @escaping () -> Void) -> Isi
    ) -> some View {
        fullScreenCover(isPresented: tampil, onDismiss: selesai) {
            LayarDorong(tutup: { tampil.wrappedValue = false }, isi: isi)
        }
        // Cover-nya sendiri tidak bergerak; yang bergerak dorongan di dalamnya.
        .transaction(value: tampil.wrappedValue) { $0.disablesAnimations = true }
    }
}

/// Akar bening supaya dorongan dan geser kembali bawaan sistem berlaku untuk layar pertamanya.
private struct LayarDorong<Isi: View>: View {
    let tutup: () -> Void
    let isi: (@escaping () -> Void) -> Isi
    @State private var buka = false

    var body: some View {
        NavigationStack {
            Color.clear
                .containerBackground(.clear, for: .navigation)
                .navigationDestination(isPresented: $buka) {
                    isi { buka = false }
                        .toolbarVisibility(.hidden, for: .navigationBar)
                        // `onDisappear` juga datang saat layar ini mendorong layar lain; `buka` masih `true` saat itu.
                        .onDisappear { if !buka { tutup() } }
                }
        }
        .presentationBackground(.clear)
        .onAppear { buka = true }
    }
}
