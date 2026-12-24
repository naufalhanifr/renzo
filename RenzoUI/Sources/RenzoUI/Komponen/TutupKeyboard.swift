import SwiftUI

extension View {
    /// Ketukan di luar kolom isian menutup keyboard. Dipasang sekali di akar app: satu pengenal di window
    /// menjangkau semua layar dan lembar, dan ketukannya tetap sampai ke tombol di bawahnya.
    public func ketukTutupKeyboard() -> some View {
        background(PasangPenutup().accessibilityHidden(true))
    }
}

private struct PasangPenutup: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { Pemasang() }
    func updateUIView(_ view: UIView, context: Context) {}

    private final class Pemasang: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window { PenutupKeyboard.bersama.pasang(di: window) }
        }
    }
}

@MainActor final class PenutupKeyboard: NSObject, UIGestureRecognizerDelegate {
    static let bersama = PenutupKeyboard()
    /// Keyboard terbuka saat sentuhan terakhir dimulai: ketukan itu hanya menutupnya, lembarnya tetap.
    private(set) var tadiTerbuka = false
    private var ditahan = false
    private lazy var ketuk: UITapGestureRecognizer = {
        let k = UITapGestureRecognizer(target: self, action: #selector(tutup))
        k.cancelsTouchesInView = false
        k.delaysTouchesEnded = false
        k.delegate = self
        return k
    }()

    fileprivate func pasang(di window: UIWindow) {
        if ketuk.view !== window { window.addGestureRecognizer(ketuk) }
    }

    /// Untuk tombol yang tidak boleh berbuat apa-apa selagi mengetik (keypad nominal): `true` berarti ketukan ini
    /// hanya menutup keyboard.
    func telanKetukan() -> Bool {
        // VoiceOver mengaktifkan tombol tanpa sentuhan, jadi keyboardnya juga diperiksa di sini.
        let mengetik = ketuk.view.map(sedangMengetik) ?? false
        if mengetik { ketuk.view?.endEditing(true) }
        defer { tadiTerbuka = false }
        return tadiTerbuka || mengetik
    }

    /// Dipanggil kotak isian yang memfokuskan dirinya sendiri saat diketuk di luar teksnya.
    func tahan() { ditahan = true }

    @objc private func tutup() {
        // Ditunda satu putaran supaya `tahan()` dari ketukan yang sama sempat tercatat.
        Task { @MainActor [self] in
            if !ditahan { ketuk.view?.endEditing(true) }
            ditahan = false
        }
    }

    func gestureRecognizer(_ gerak: UIGestureRecognizer, shouldReceive sentuhan: UITouch) -> Bool {
        tadiTerbuka = gerak.view.map(sedangMengetik) ?? false
        ditahan = false
        // Kolom teks dikecualikan: pindah kolom tidak boleh menurunkan keyboard dulu.
        return !sequence(first: sentuhan.view, next: { $0?.superview }).contains { $0 is UITextInput }
    }

    func gestureRecognizer(
        _ gerak: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith lain: UIGestureRecognizer
    ) -> Bool { true }

    private func sedangMengetik(_ view: UIView) -> Bool {
        (view.isFirstResponder && view is UITextInput) || view.subviews.contains(where: sedangMengetik)
    }
}
