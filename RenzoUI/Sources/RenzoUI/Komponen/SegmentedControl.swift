import SwiftUI

public struct SegmentedControl<Pilihan: Hashable & RawRepresentable<String>>: View {
    let pilihan: [Pilihan]
    @Binding var terpilih: Pilihan
    @Namespace private var ruang
    @Environment(\.accessibilityReduceMotion) private var diam
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    public init(_ pilihan: [Pilihan], terpilih: Binding<Pilihan>) {
        self.pilihan = pilihan
        _terpilih = terpilih
    }

    public var body: some View {
        // Semua label satu ukuran huruf: turun bersama sampai label terpanjang muat di segmennya (No 251).
        ViewThatFits(in: .horizontal) {
            ForEach(DynamicTypeSize.allCases.filter { $0 <= ukuranHuruf }.reversed(), id: \.self) { ukuran in
                segmen.dynamicTypeSize(ukuran)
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

    private var segmen: some View {
        SamaLebar {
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
    }
}

/// Segmen sama lebar. Lebar idealnya selebar label terpanjang kali jumlah segmen, supaya `ViewThatFits`
/// menilai muat tidaknya label terpanjang di segmennya, bukan jumlah semua label.
struct SamaLebar: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
        let lebar = (ideal.map(\.width).max() ?? 0) * CGFloat(subviews.count)
        return CGSize(width: proposal.width ?? lebar, height: ideal.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let lebar = bounds.width / CGFloat(max(subviews.count, 1))
        for (i, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + lebar * CGFloat(i), y: bounds.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: lebar, height: bounds.height))
        }
    }
}
