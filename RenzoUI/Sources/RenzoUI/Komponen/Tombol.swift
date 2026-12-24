import SwiftUI

/// `Button` di Figma. Tombol utama ditaruh paling kanan.
public struct GayaTombol: ButtonStyle {
    enum Tipe { case primary, secondary, tertiary }

    let tipe: Tipe
    var tinggi: CGFloat = 48
    @Environment(\.isEnabled) private var aktif

    public func makeBody(configuration: Configuration) -> some View {
        let ditekan = configuration.isPressed
        configuration.label
            .gaya(.bodyMedium, warnaTeks)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Spasi.s20)
            .padding(.vertical, Spasi.s8)
            .frame(maxWidth: .infinity, minHeight: tinggi)
            .permukaan(latar(ditekan), garis: garis, elevasi: ditekan || !aktif ? nil : elevasi)
            .contentShape(.rect)
            .animation(Gerak.pudar, value: aktif)
            .modifier(EfekTekan(ditekan: ditekan))
    }

    private var warnaTeks: Color {
        if !aktif { return Warna.teksDisabled }
        return tipe == .primary ? Warna.teksOnPrimary : Warna.teksPrimary
    }

    private func latar(_ ditekan: Bool) -> Color {
        switch tipe {
        case .primary: aktif ? (ditekan ? Warna.aksiPressed : Warna.aksi) : Warna.aksiDisabled
        case .secondary: ditekan ? Warna.subtle : Warna.card
        case .tertiary: ditekan ? Warna.subtle : .clear
        }
    }

    private var garis: Color? {
        guard tipe == .secondary else { return nil }
        return aktif ? Warna.garisStrong : Warna.garisSubtle
    }

    private var elevasi: Elevasi? {
        switch tipe {
        case .primary: .duaGelap
        case .secondary: .duaTerang
        case .tertiary: nil
        }
    }
}

extension ButtonStyle where Self == GayaTombol {
    public static var utama: GayaTombol { GayaTombol(tipe: .primary) }
    public static var kedua: GayaTombol { GayaTombol(tipe: .secondary) }
    public static var ketiga: GayaTombol { GayaTombol(tipe: .tertiary) }
}

/// Tombol berpasangan: berdampingan sama lebar, atau ditumpuk dengan tombol utama di atas
/// bila labelnya tidak muat satu baris.
struct BarisTombol: Layout {
    private let jarak = Spasi.s12

    private func lebarSama(_ lebar: CGFloat, _ tombol: Subviews) -> CGFloat? {
        let tiap = (lebar - jarak * CGFloat(tombol.count - 1)) / CGFloat(max(1, tombol.count))
        return tombol.count < 2 || tombol.allSatisfy { $0.sizeThatFits(.unspecified).width <= tiap } ? tiap : nil
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let lebar = proposal.replacingUnspecifiedDimensions().width
        let tiap = lebarSama(lebar, subviews)
        let tinggi = subviews.map { $0.sizeThatFits(.init(width: tiap ?? lebar, height: nil)).height }
        return CGSize(
            width: lebar,
            height: tiap != nil ? tinggi.max()! : tinggi.reduce(0, +) + jarak * CGFloat(subviews.count - 1))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if let tiap = lebarSama(bounds.width, subviews) {
            var x = bounds.minX
            for t in subviews {
                t.place(at: CGPoint(x: x, y: bounds.minY), proposal: .init(width: tiap, height: bounds.height))
                x += tiap + jarak
            }
        } else {
            var y = bounds.minY
            for t in subviews.reversed() {
                let ukuran = ProposedViewSize(width: bounds.width, height: nil)
                t.place(at: CGPoint(x: bounds.minX, y: y), proposal: ukuran)
                y += t.sizeThatFits(ukuran).height + jarak
            }
        }
    }
}

/// Tombol ikon di header: lingkaran 36, area sentuh 44.
public struct TombolIkon: View {
    let ikon: String
    let label: String
    var titik = false
    let aksi: () -> Void

    public init(ikon: String, label: String, titik: Bool = false, aksi: @escaping () -> Void) {
        self.ikon = ikon
        self.label = label
        self.titik = titik
        self.aksi = aksi
    }

    public var body: some View {
        Button(action: aksi) {
            ZStack { Image(ikon: ikon).id(ikon).transition(.opacity) }
                .animation(Gerak.pudar, value: ikon)
                .foregroundStyle(Warna.ikonPrimary)
                .frame(width: 36, height: 36)
                .permukaan(Warna.card, radius: Radius.pill, elevasi: .satu)
                .overlay(alignment: .topLeading) {
                    ZStack {
                        if titik {
                            Circle()
                                .fill(Warna.bahaya)
                                .frame(width: 8, height: 8)
                                .background { Circle().fill(Warna.card).padding(-1) }
                                .transition(.muncul(dari: 0.5))
                        }
                    }
                    .animation(Gerak.pudar, value: titik)
                    .offset(x: 20, y: 8)
                }
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.kartu)
        .accessibilityLabel(label)
    }
}

extension View {
    /// Tombol Simpan/Lanjut: nonaktif selama `kurang` terisi. Isian yang kurang hanya disampaikan ke VoiceOver.
    func tunggu(_ kurang: String?) -> some View { disabled(kurang != nil).accessibilityHint(kurang ?? "") }
}

/// Area tombol di dasar layar dan lembar: garis atas selebar wadah, tombol 12 di bawahnya dan 24 dari tepi bawah
/// layar. Tombolnya disusun `BarisTombol`; tanpa tombol, areanya tidak digambar.
struct AreaBawah<Isi: View>: View {
    /// Padding wadahnya, supaya garis tetap selebar layar.
    var luber: CGFloat = 0
    @ViewBuilder let isi: Isi

    var body: some View {
        Group(subviews: isi) { tombol in
            if !tombol.isEmpty {
                BarisTombol { tombol }
                    .padding(.horizontal, Spasi.s16)
                    .padding(.top, Spasi.s12)
                    .padding(.bottom, Spasi.s24)
                    .overlay(alignment: .top) { Warna.garisSubtle.frame(height: 1) }
                    .background(Warna.card)
                    .padding(.horizontal, -luber)
                    .preference(key: AdaAreaBawah.self, value: true)
            }
        }
    }
}

extension View {
    /// Wadah berisi `AreaBawah` sampai ke tepi bawah layar, supaya isinya terlihat tepat sampai garisnya.
    func sampaiDasar() -> some View { modifier(SampaiDasar()) }
}

private struct SampaiDasar: ViewModifier {
    @State private var ada = false

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(AdaAreaBawah.self) { ada = $0 }
            .ignoresSafeArea(.container, edges: ada ? .bottom : [])
    }
}

/// Lembar berisi `AreaBawah` tidak menambah jarak sendiri di bawahnya.
struct AdaAreaBawah: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}
