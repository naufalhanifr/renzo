import SwiftUI

public enum TabRenzo: String, CaseIterable {
    case home = "Home", stats = "Stats", pocket = "Pocket", more = "More"

    var ikon: String {
        switch self {
        case .home: "home"
        case .stats: "stats"
        case .pocket: "pocket"
        case .more: "more"
        }
    }
}

/// Pil kaca di bawah layar. Tombol + di tengah bukan tab, melainkan membuka menu catat.
public struct TabBar: View {
    @Binding var aktif: TabRenzo
    let tambah: () -> Void

    /// Tiap tab punya TabBar sendiri, jadi letak pil terakhir diingat di luar tampilan.
    @MainActor private static var terakhir: TabRenzo?
    @State private var pil: TabRenzo?
    @Namespace private var ruang
    @Environment(\.accessibilityReduceMotion) private var diam
    @Environment(\.accessibilityReduceTransparency) private var tembusDikurangi

    public init(aktif: Binding<TabRenzo>, tambah: @escaping () -> Void) {
        _aktif = aktif
        self.tambah = tambah
    }

    public var body: some View {
        HStack(spacing: 0) {
            tab(.home)
            Spacer(minLength: 0)
            tab(.stats)
            Spacer(minLength: 0)
            Button(action: tambah) {
                Image(ikon: "plus")
                    .foregroundStyle(Warna.teksOnPrimary)
                    .frame(width: 48, height: 48)
                    .background(Warna.aksi, in: .circle)
            }
            .buttonStyle(.kartu)
            .accessibilityLabel("Tambah")
            Spacer(minLength: 0)
            tab(.pocket)
            Spacer(minLength: 0)
            tab(.more)
        }
        // Di belakang seluruh batang, supaya pil yang sedang bergeser tidak menutupi ikon atau tombol tambah.
        .background { penanda.animation(diam ? Gerak.pudar : Gerak.pindah, value: pil) }
        .padding(.horizontal, 9)
        .padding(.vertical, Spasi.s6)
        .glassEffect(.regular.tint(.white.opacity(tembusDikurangi ? 0.85 : 0.2)), in: .capsule)
        .padding(.horizontal, Spasi.s16)
        // Batang tetap satu ukuran seperti tab bar bawaan; huruf besar dilihat lewat tekan lama.
        .dynamicTypeSize(...DynamicTypeSize.large)
        // Pil muncul di tab yang ditinggalkan lalu pindah ke tab ini.
        .onAppear {
            pil = Self.terakhir ?? aktif
            Self.terakhir = aktif
            Task { pil = aktif }
        }
    }

    private func tab(_ tab: TabRenzo) -> some View {
        let dipilih = tab == aktif
        return Button {
            if tab != aktif { Getar.pilih() }
            aktif = tab
        } label: {
            VStack(spacing: Spasi.s2) {
                Image(ikon: tab.ikon).foregroundStyle(dipilih ? Warna.ikonPrimary : Warna.ikonSecondary)
                Text(tab.rawValue).gaya(.label, dipilih ? Warna.teksPrimary : Warna.teksSecondary)
            }
            .frame(width: 56, height: 56)
            .matchedGeometryEffect(id: tab, in: ruang)
            .contentShape(.rect)
        }
        .buttonStyle(.baris)
        .accessibilityShowsLargeContentViewer {
            Image(ikon: tab.ikon)
            Text(tab.rawValue)
        }
        .accessibilityAddTraits(dipilih ? .isSelected : [])
    }

    /// Reduce Motion: pil pudar di tempat lama lalu muncul di tempat baru, tanpa geser.
    private var penanda: some View {
        Capsule().fill(tembusDikurangi ? Warna.subtle : Color.black.opacity(0.07))
            .overlay { Capsule().strokeBorder(Warna.garisSubtle) }
            .matchedGeometryEffect(id: pil ?? aktif, in: ruang, isSource: false)
            .id(diam ? pil ?? aktif : nil)
            .transition(.opacity)
            .accessibilityHidden(true)
    }
}
