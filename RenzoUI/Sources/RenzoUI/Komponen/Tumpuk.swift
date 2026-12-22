import SwiftUI

/// Berdampingan; ditumpuk pada ukuran huruf aksesibilitas supaya nama dan nominal mendapat lebar penuh.
struct Tumpuk<Isi: View>: View {
    var sejajar = VerticalAlignment.center
    var jarak = Spasi.s8
    @ViewBuilder let isi: Isi
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    var body: some View {
        let susunan = ukuranHuruf.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spasi.s4))
            : AnyLayout(HStackLayout(alignment: sejajar, spacing: jarak))
        susunan { isi }
    }
}

private struct NominalUtuh: ViewModifier {
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    func body(content: Content) -> some View {
        let besar = ukuranHuruf.isAccessibilitySize
        content.lineLimit(besar ? 1 : nil).minimumScaleFactor(besar ? 0.5 : 1)
    }
}

extension View {
    /// Pada ukuran huruf aksesibilitas nominal mengecil, tidak patah di tengah angka.
    func nominalUtuh() -> some View { modifier(NominalUtuh()) }
}

extension String {
    /// "Rp" tidak boleh tertinggal di baris sebelum angkanya.
    var rpUtuh: String { replacingOccurrences(of: "Rp ", with: "Rp\u{00a0}") }
}
