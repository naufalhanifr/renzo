import SwiftUI

/// Token gerak, halaman "Gerak" di Design System.
public enum Gerak {
    public static let tekan = Animation.spring(duration: 0.25, bounce: 0.3)
    public static let pindah = Animation.smooth(duration: 0.35)
    /// Juga pengganti gerak saat Reduce Motion.
    public static let pudar = Animation.easeOut(duration: 0.2)
}

/// Meredup (dan mengecil) selama ditekan: masuk langsung, lepas pakai `Gerak.tekan`. Tidak memakai gesture,
/// jadi ketukan tidak tertunda.
struct EfekTekan: ViewModifier {
    let ditekan: Bool
    var mengecil = true
    @Environment(\.accessibilityReduceMotion) private var diam

    func body(content: Content) -> some View {
        content
            .scaleEffect(ditekan && mengecil && !diam ? 0.97 : 1)
            .opacity(ditekan ? 0.85 : 1)
            .animation(ditekan ? nil : diam ? Gerak.pudar : Gerak.tekan, value: ditekan)
    }
}

/// Pengganti `.plain` untuk kartu dan tile (`.kartu`) serta baris (`.baris`).
public struct GayaTekan: ButtonStyle {
    let mengecil: Bool
    @Environment(\.isEnabled) private var aktif

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(aktif ? 1 : 0.5)
            .modifier(EfekTekan(ditekan: configuration.isPressed, mengecil: mengecil))
    }
}

extension ButtonStyle where Self == GayaTekan {
    public static var kartu: GayaTekan { GayaTekan(mengecil: true) }
    public static var baris: GayaTekan { GayaTekan(mengecil: false) }
}

private struct AngkaBergerak: ViewModifier {
    let teks: String
    @Environment(\.accessibilityReduceMotion) private var diam

    func body(content: Content) -> some View {
        // Nilai dibaca dari teksnya, hanya untuk menentukan arah gulir angka.
        let nilai = Double(teks.filter(\.isNumber)) ?? 0
        content
            .contentTransition(diam ? .identity : .numericText(value: teks.contains("−") ? -nilai : nilai))
            .animation(diam ? nil : Gerak.pindah, value: teks)
    }
}

extension View {
    /// Angka bergulir saat nilainya berubah selagi tampil, tidak saat layar dibuka.
    func angkaBergerak(_ teks: String) -> some View { modifier(AngkaBergerak(teks: teks)) }
}

/// Getar hanya untuk lima hal ini. Dipanggil langsung dari aksinya, bukan lewat `.sensoryFeedback`, karena
/// lembar dan dialog sering sudah hilang sebelum sempat memicu getarnya.
@MainActor enum Getar {
    static func pilih() { UISelectionFeedbackGenerator().selectionChanged() }
    static func tersimpan() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func hapus() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func galat() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}
