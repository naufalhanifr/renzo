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

extension View {
    /// Nominal yang tidak muat mengecil, tidak patah di tengah angka.
    func nominalUtuh() -> some View { lineLimit(1).minimumScaleFactor(0.3) }

    /// Di huruf sangat besar, kata yang lebih lebar dari barisnya mengecil, tidak patah di tengah.
    func kataUtuh(_ teks: String) -> some View { modifier(KataUtuh(jumlahKata: teks.split(separator: " ").count)) }
}

/// Lencana tidak pernah dua baris; teks di sebelahnya yang turun. Di huruf sangat besar ia mengecil bila tetap tidak muat.
struct LencanaUtuh: ViewModifier {
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    func body(content: Content) -> some View {
        content
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .fixedSize(horizontal: !ukuranHuruf.isAccessibilitySize, vertical: false)
    }
}

private struct KataUtuh: ViewModifier {
    let jumlahKata: Int
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    func body(content: Content) -> some View {
        let besar = ukuranHuruf.isAccessibilitySize
        // Baris sebanyak kata: kalau satu kata butuh dua baris, SwiftUI mengecilkan hurufnya.
        content.lineLimit(besar ? jumlahKata : nil).minimumScaleFactor(besar ? 0.5 : 1)
    }
}

extension String {
    /// "Rp" tidak boleh tertinggal di baris sebelum angkanya.
    var rpUtuh: String { replacingOccurrences(of: "Rp ", with: "Rp\u{00a0}") }
}
