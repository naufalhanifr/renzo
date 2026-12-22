import SwiftUI

/// Label di kiri, nilai di kanan, dan panah bila bisa diganti.
public struct BarisIsian: View {
    let label: String
    let nilai: String
    var menonjol = false
    var pemisah = false

    public init(_ label: String, nilai: String, menonjol: Bool = false, pemisah: Bool = false) {
        self.label = label
        self.nilai = nilai
        self.menonjol = menonjol
        self.pemisah = pemisah
    }

    public var body: some View {
        HStack(spacing: Spasi.s12) {
            Text(label).gaya(.body, Warna.teksSecondary)
            Text(nilai)
                .gaya(menonjol ? .subtitleMedium : .body)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary)
        }
        .padding(menonjol ? 13 : Spasi.s12)
        .frame(minHeight: menonjol ? 58 : 44)
        .overlay(alignment: .bottom) {
            if pemisah { Garis() }
        }
        .background {
            if menonjol {
                Color.clear.permukaan(Warna.subtle, radius: Radius.isi, garis: Warna.garisStrong)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Garis pemisah di dalam kartu, menjorok 12.
struct Garis: View {
    var body: some View {
        Warna.pemisah.frame(height: 1).padding(.horizontal, Spasi.s12)
    }
}
