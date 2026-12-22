import SwiftUI

public struct SegmentedControl<Pilihan: Hashable & RawRepresentable<String>>: View {
    let pilihan: [Pilihan]
    @Binding var terpilih: Pilihan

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
                        .gaya(.label, dipilih ? Warna.teksPrimary : Warna.teksSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background {
                            if dipilih {
                                Color.clear.permukaan(Warna.card, radius: Radius.isi, elevasi: .duaTerang)
                            }
                        }
                        .padding(.horizontal, Spasi.s2)
                        .padding(.vertical, Spasi.s4)
                        .contentShape(.rect)
                }
                .buttonStyle(.baris)
                .accessibilityAddTraits(dipilih ? .isSelected : [])
            }
        }
        .padding(.horizontal, Spasi.s2)
        .permukaan(Warna.subtle)
    }
}
