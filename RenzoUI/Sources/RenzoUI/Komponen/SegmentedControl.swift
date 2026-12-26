import SwiftUI

public struct SegmentedControl<Pilihan: Hashable & RawRepresentable<String>>: View {
    let pilihan: [Pilihan]
    @Binding var terpilih: Pilihan
    @Namespace private var ruang
    @Environment(\.accessibilityReduceMotion) private var diam

    public init(_ pilihan: [Pilihan], terpilih: Binding<Pilihan>) {
        self.pilihan = pilihan
        _terpilih = terpilih
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(pilihan, id: \.self) { item in
                let dipilih = item == terpilih
                Button {
                    if item != terpilih { Getar.pilih() }
                    terpilih = item
                } label: {
                    Text(item.rawValue)
                        .gaya(.labelMedium, dipilih ? Warna.teksPrimary : Warna.teksSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .matchedGeometryEffect(id: item, in: ruang)
                        .padding(.horizontal, Spasi.s2)
                        .padding(.vertical, Spasi.s4)
                        .contentShape(.rect)
                }
                .buttonStyle(.baris)
                .accessibilityAddTraits(dipilih ? .isSelected : [])
            }
        }
        // Penanda bergeser ke pilihan baru. Reduce Motion: pudar pindah tempat.
        .background {
            Color.clear.permukaan(Warna.card, radius: Radius.isi, elevasi: .duaTerang)
                .matchedGeometryEffect(id: terpilih, in: ruang, isSource: false)
                .id(diam ? terpilih : nil)
                .transition(.opacity)
                .accessibilityHidden(true)
        }
        .animation(diam ? Gerak.pudar : Gerak.pindah, value: terpilih)
        .padding(.horizontal, Spasi.s2)
        .permukaan(Warna.subtle)
    }
}
