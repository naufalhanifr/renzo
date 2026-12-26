import SwiftUI

public struct TilePintasan: View {
    let ikon: String
    let label: String
    var jumlah = 0
    let aksi: () -> Void

    public init(ikon: String, label: String, jumlah: Int = 0, aksi: @escaping () -> Void) {
        self.ikon = ikon
        self.label = label
        self.jumlah = jumlah
        self.aksi = aksi
    }

    public var body: some View {
        Button(action: aksi) {
            VStack(spacing: Spasi.s4) {
                Ubin(ikon: ikon, ukuran: .pintasan)
                    // Menempel di kanan: angka yang panjang tumbuh ke kiri, tidak terpotong tepi layar.
                    .overlay(alignment: .topTrailing) {
                        ZStack {
                            if jumlah > 0 {
                                Lencana(teks: jumlah > 99 ? "99+" : "\(jumlah)", nada: .bahaya).fixedSize()
                                    // Tetap seukuran standar, supaya tidak menutupi ikonnya.
                                    .dynamicTypeSize(...DynamicTypeSize.large)
                                    .contentTransition(.numericText(value: Double(jumlah)))
                                    .transition(.muncul(dari: 0.5))
                            }
                        }
                        .animation(Gerak.pudar, value: jumlah)
                        .offset(x: 15, y: -8)
                    }
                Text(label).gaya(.label).lineLimit(1).minimumScaleFactor(0.5)
                    // Lima tile sebaris: huruf dibatasi seperti TabBar, tekan lama untuk melihatnya besar.
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            .frame(minWidth: 44, maxWidth: 62)
            .accessibilityShowsLargeContentViewer()
            .contentShape(.rect)
        }
        .buttonStyle(.kartu)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(jumlah > 0 ? "\(jumlah)" : "")
        .accessibilityAddTraits(.isButton)
    }
}
