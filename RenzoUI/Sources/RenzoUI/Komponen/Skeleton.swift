import SwiftUI

/// Isi sementara selagi memuat: blok abu yang berdenyut, diam bila Reduce Motion. VoiceOver membaca "Memuat".
struct Skeleton<Isi: View>: View {
    @ViewBuilder let isi: Isi
    @State private var redup = false
    @Environment(\.accessibilityReduceMotion) private var diam

    var body: some View {
        isi
            .foregroundStyle(Warna.garisSubtle)
            .opacity(redup ? 0.5 : 1)
            .animation(diam ? nil : Gerak.denyut, value: redup)
            .onAppear { redup = !diam }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Memuat")
    }
}

/// Satu blok skeleton; tanpa `lebar` selebar wadahnya.
struct Balok: View {
    var lebar: CGFloat?
    var tinggi: CGFloat = 14

    var body: some View {
        RoundedRectangle(cornerRadius: tinggi > 16 ? Radius.isi : 4).frame(width: lebar, height: tinggi)
    }
}
