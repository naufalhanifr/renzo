import SwiftUI

/// Token gerak, halaman "Gerak" di Design System.
public enum Gerak {
    public static let tekan = Animation.spring(duration: 0.25, bounce: 0.3)
    public static let pindah = Animation.smooth(duration: 0.35)
    /// Juga pengganti gerak saat Reduce Motion.
    /// Denyut skeleton, hanya selama memuat.
    public static let denyut = Animation.easeInOut(duration: 1).repeatForever(autoreverses: true)
    public static let pudar = Animation.easeOut(duration: 0.2)
    /// Jarak geser isi saat pindah menu atau segmen.
    public static let geserHalaman: CGFloat = 28
    /// Pindah menu: isi lama hilang dulu, baru yang baru muncul, supaya teksnya tidak bertumpuk. Total ±0,35 dtk.
    public static let halamanKeluar = Animation.easeOut(duration: 0.1)
    public static let halamanMasuk = Animation.smooth(duration: 0.25).delay(0.1)
}

/// Meredup (dan mengecil) selama ditekan: masuk langsung, lepas pakai `Gerak.tekan`. Tidak memakai gesture,
/// jadi ketukan tidak tertunda.
struct EfekTekan: ViewModifier {
    let ditekan: Bool
    var mengecil = true
    @Environment(\.accessibilityReduceMotion) private var diam

    func body(content: Content) -> some View {
        content
            .scaleEffect(ditekan && mengecil && !diam ? 0.97 : 1)
            .opacity(ditekan ? 0.85 : 1)
            .animation(ditekan ? nil : diam ? Gerak.pudar : Gerak.tekan, value: ditekan)
    }
}

/// Pengganti `.plain` untuk kartu dan tile (`.kartu`) serta baris (`.baris`).
public struct GayaTekan: ButtonStyle {
    let mengecil: Bool
    @Environment(\.isEnabled) private var aktif

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(aktif ? 1 : 0.5)
            .modifier(EfekTekan(ditekan: configuration.isPressed, mengecil: mengecil))
    }
}

extension ButtonStyle where Self == GayaTekan {
    public static var kartu: GayaTekan { GayaTekan(mengecil: true) }
    public static var baris: GayaTekan { GayaTekan(mengecil: false) }
}

private struct AngkaBergerak: ViewModifier {
    let teks: String
    @Environment(\.accessibilityReduceMotion) private var diam

    func body(content: Content) -> some View {
        // Nilai dibaca dari teksnya, hanya untuk menentukan arah gulir angka.
        let nilai = Double(teks.filter(\.isNumber)) ?? 0
        content
            .contentTransition(diam ? .identity : .numericText(value: teks.contains("−") ? -nilai : nilai))
            .animation(diam ? nil : Gerak.pindah, value: teks)
    }
}

extension View {
    /// Angka bergulir saat nilainya berubah selagi tampil, tidak saat layar dibuka.
    func angkaBergerak(_ teks: String) -> some View { modifier(AngkaBergerak(teks: teks)) }
}

/// Getar hanya untuk lima hal ini. Dipanggil langsung dari aksinya, bukan lewat `.sensoryFeedback`, karena
/// lembar dan dialog sering sudah hilang sebelum sempat memicu getarnya.
@MainActor enum Getar {
    static func pilih() { UISelectionFeedbackGenerator().selectionChanged() }
    static func tersimpan() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func hapus() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func galat() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}

extension EnvironmentValues {
    /// Diisi app: `true` selama layar kunci belum dibuka, supaya gerak masuk tidak habis di baliknya.
    @Entry public var menungguKunci = false
}

extension Gerak {
    @MainActor static var homeSudahMasuk = false
    /// `true` hanya untuk tampilan pertama sesudah app dibuka.
    @MainActor static var baruDibuka = true
    @MainActor static var grafikSudahTumbuh: Set<String> = []
}

private struct Masuk: ViewModifier {
    let urutan: Int
    @State private var tampil: Bool
    @Environment(\.menungguKunci) private var menungguKunci
    @Environment(\.accessibilityReduceMotion) private var diam

    init(urutan: Int, sudah: Bool) {
        self.urutan = urutan
        _tampil = State(initialValue: sudah)
    }

    func body(content: Content) -> some View {
        content
            .opacity(tampil ? 1 : 0)
            .offset(y: tampil || diam ? 0 : 12)
            .onChange(of: menungguKunci, initial: true) {
                guard !tampil, !menungguKunci else { return }
                // Jeda awal: saat app baru dibuka, layar peluncuran masih memudar menutupi gerak ini.
                let jeda = Gerak.baruDibuka ? 0.25 : 0
                withAnimation(diam ? Gerak.pudar.delay(jeda) : Gerak.pindah.delay(jeda + Double(urutan) * 0.06)) { tampil = true }
                // Ditunda sebentar, supaya semua kelompok di tampilan pertama mendapat jeda yang sama.
                Task {
                    try? await Task.sleep(for: .seconds(0.25))
                    Gerak.baruDibuka = false
                }
            }
    }
}

extension View {
    /// Masuk bertahap: kelompok `urutan` (0...3) pudar naik, berjeda 60 ms. Reduce Motion: pudar bersamaan.
    @MainActor func masuk(_ urutan: Int, sudah: Bool = false) -> some View {
        modifier(Masuk(urutan: urutan, sudah: sudah))
    }
}

/// Grafik tumbuh sekali per proses: `isi` menerima `false` (nilai dasar) lalu `true` (nilai sebenarnya).
/// Reduce Motion: langsung nilai sebenarnya, hanya pudar.
struct Tumbuh<Isi: View>: View {
    private let kunci: String
    private let pudarSaja: Bool
    private let isi: (Bool) -> Isi
    @State private var tumbuh: Bool
    @State private var tampil: Bool
    @Environment(\.accessibilityReduceMotion) private var diam

    /// `pudarSaja`: grafik yang tidak punya nilai dasar (donat) hanya pudar masuk.
    init(_ kunci: String, pudarSaja: Bool = false, @ViewBuilder isi: @escaping (Bool) -> Isi) {
        self.kunci = kunci
        self.pudarSaja = pudarSaja
        self.isi = isi
        let lama = Gerak.grafikSudahTumbuh.contains(kunci)
        _tumbuh = State(initialValue: lama || UIAccessibility.isReduceMotionEnabled)
        _tampil = State(initialValue: lama)
    }

    var body: some View {
        isi(tumbuh)
            .opacity(tampil || !(diam || pudarSaja) ? 1 : 0)
            .onAppear {
                Gerak.grafikSudahTumbuh.insert(kunci)
                withAnimation(diam ? Gerak.pudar : Gerak.pindah) { (tumbuh, tampil) = (true, true) }
            }
    }
}

extension AnyTransition {
    /// Pudar sambil membesar dari `skala`. Reduce Motion: pudar saja.
    @MainActor static func muncul(dari skala: CGFloat) -> AnyTransition {
        UIAccessibility.isReduceMotionEnabled ? .opacity : .scale(scale: skala).combined(with: .opacity)
    }

    /// Meluncur dari bawah dan kembali ke sana. Reduce Motion: pudar saja.
    /// Tambahan 48 pt: latar lembar melewati area aman, yang tidak ikut dihitung `move`.
    @MainActor static var luncur: AnyTransition {
        UIAccessibility.isReduceMotionEnabled ? .opacity : .move(edge: .bottom).combined(with: .offset(y: 48))
    }

    /// Isi segmen: masuk pendek dari sisi pilihannya (`arah` -1 atau 1) sambil pudar. Reduce Motion: pudar saja.
    @MainActor static func geser(_ arah: CGFloat) -> AnyTransition {
        let masuk: AnyTransition = UIAccessibility.isReduceMotionEnabled
            ? .opacity.animation(Gerak.pudar)
            : .offset(x: arah * Gerak.geserHalaman).combined(with: .opacity).animation(Gerak.pindah)
        return .asymmetric(insertion: masuk, removal: .identity)
    }

    /// Isi yang berganti: yang baru pudar masuk, yang lama langsung hilang supaya susunan tidak bergeser dua kali.
    static var ganti: AnyTransition { .asymmetric(insertion: .opacity.animation(Gerak.pudar), removal: .identity) }
}

private struct GeserGalat<Nilai: Equatable>: ViewModifier {
    let galat: Nilai
    @Environment(\.accessibilityReduceMotion) private var diam

    func body(content: Content) -> some View {
        content.animation(diam ? nil : Gerak.pindah, value: galat)
    }
}

private struct PudarMasuk: ViewModifier {
    @State private var tampil = false

    func body(content: Content) -> some View {
        content.opacity(tampil ? 1 : 0).onAppear { withAnimation(Gerak.pudar) { tampil = true } }
    }
}

extension View {
    /// Isi di bawah pesan galat bergeser halus saat pesannya muncul atau hilang. Reduce Motion: langsung.
    func geserGalat(_ galat: some Equatable) -> some View { modifier(GeserGalat(galat: galat)) }

    /// Keadaan kosong atau gagal. Jangan dipakai pada baris yang digulir.
    func pudarMasuk() -> some View { modifier(PudarMasuk()) }
}

extension EnvironmentValues {
    /// Geser mendatar isi halaman tab selama pindah menu; header tidak ikut.
    @Entry public var geserTab: CGFloat = 0
    /// Naik tiap menu halaman ini diketuk di tab bar: isinya digulir ke paling atas.
    @Entry public var ketukanTab = 0
}

private struct KeAtas: ViewModifier {
    @Environment(\.ketukanTab) private var ketukan
    @State private var posisi = ScrollPosition()

    func body(content: Content) -> some View {
        content.scrollPosition($posisi).onChange(of: ketukan) { posisi.scrollTo(edge: .top) }
    }
}

private struct GeserTab: ViewModifier {
    @Environment(\.geserTab) private var geser

    func body(content: Content) -> some View { content.offset(x: geser) }
}

extension View {
    /// Dipasang di isi yang digulir pada keempat halaman tab.
    func geserTab() -> some View { modifier(GeserTab()) }

    /// Dipasang di gulir halaman tab yang tidak memegang `ScrollPosition` sendiri.
    func keAtasSaatDiketuk() -> some View { modifier(KeAtas()) }
}

extension Binding where Value: CaseIterable & Equatable {
    /// Mencatat arah pindah segmen ke `arah` sebelum nilainya berganti.
    func berarah(_ arah: Binding<CGFloat>) -> Binding {
        Binding {
            wrappedValue
        } set: { baru in
            let semua = Array(Value.allCases)
            if let lama = semua.firstIndex(of: wrappedValue), let tujuan = semua.firstIndex(of: baru), lama != tujuan {
                arah.wrappedValue = tujuan > lama ? 1 : -1
            }
            wrappedValue = baru
        }
    }
}
