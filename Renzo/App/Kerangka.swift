import RenzoCore
import RenzoUI
import SwiftUI

/// Navigasi utama: empat tab, tombol + di tengah, dan lapisan di atas semuanya.
struct Kerangka: View {
    @State private var tab = TabRenzo.home
    @State private var lama = TabRenzo.home
    @State private var dikunjungi: Set<TabRenzo> = []
    /// Berapa kali tiap menu diketuk, juga yang sedang aktif.
    @State private var ketukan: [TabRenzo: Int] = [:]
    @State private var catat = false
    @State private var kartu: PerluDicek?
    @State private var bagianStats = BagianStats.ringkasan
    @State private var tanggalKalender: Date?
    @State private var hariIni = Jam.sekarang()
    @Environment(\.scenePhase) private var fase

    var body: some View {
        // Layar turunan menutupi tab bar dan bisa digeser kembali.
        NavigationStack {
            tabUtama.toolbarVisibility(.hidden, for: .navigationBar)
        }
        // Di luar tumpukan: tetap bekerja saat akarnya tertutup layar turunan.
        .bukaKabar()
        .environment(\.hariIni, hariIni)
        // Tengah malam, ganti jam, atau ganti zona waktu; kembali dari latar lewat `fase`.
        .onChange(of: fase) { if fase == .active { hariIni = Jam.sekarang() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            hariIni = Jam.sekarang()
        }
    }

    /// Bukan `TabView`: halaman lama dan baru harus tampil bersamaan selama berganti. Halaman dibuat saat
    /// pertama dikunjungi lalu dibiarkan hidup, jadi posisi gulirnya tetap.
    private var tabUtama: some View {
        ZStack {
            ForEach(TabRenzo.allCases, id: \.self) { item in
                if item == tab || dikunjungi.contains(item) {
                    HalamanTab(aktif: item == tab, arah: arah(item), langsung: dikunjungi.isEmpty) {
                        IsiTab(hariIni: hariIni) { layar(item) }.equatable()
                            .environment(\.ketukanTab, ketukan[item, default: 0])
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            TabBar(aktif: Binding(get: { tab }, set: pindah)) { catat = true }
        }
        .menuCatat(tampil: $catat, kartu: $kartu)
        .kartuKonfirmasi($kartu)
    }

    @ViewBuilder private func layar(_ item: TabRenzo) -> some View {
        switch item {
        case .home:
            Home(hariIni: hariIni, tanggalKalender: $tanggalKalender) { kartu = $0 }
        case .pocket: DaftarPocket()
        case .stats:
            Stats(hariIni: hariIni, bagian: $bagianStats) {
                tanggalKalender = $0
                pindah(.home)
            }
        case .more: More(hariIni: hariIni)
        }
    }

    private func pindah(_ baru: TabRenzo) {
        ketukan[baru, default: 0] += 1
        guard baru != tab else { return }
        dikunjungi.formUnion([tab, baru])
        (lama, tab) = (tab, baru)
    }

    /// Sisi tempat halaman `item` berada: yang aktif datang dari arah tab sebelumnya, yang lain menyingkir.
    private func arah(_ item: TabRenzo) -> CGFloat {
        let urutan = TabRenzo.allCases
        let (dari, ke) = item == tab ? (lama, item) : (tab, item)
        return urutan.firstIndex(of: ke)! < urutan.firstIndex(of: dari)! ? -1 : 1
    }

}

/// Satu halaman tab: pudar silang, dan isinya bergeser pendek searah urutan tab.
private struct HalamanTab<Isi: View>: View {
    let aktif: Bool
    let arah: CGFloat
    let isi: Isi
    /// Halaman yang baru dibuat mulai dari keadaan tidak aktif, supaya masuknya ikut bergerak.
    @State private var hadir: Bool
    @Environment(\.accessibilityReduceMotion) private var diam

    init(aktif: Bool, arah: CGFloat, langsung: Bool, @ViewBuilder isi: () -> Isi) {
        self.aktif = aktif
        self.arah = arah
        self.isi = isi()
        _hadir = State(initialValue: langsung)
    }

    var body: some View {
        let tampil = aktif && hadir
        isi
            .environment(\.geserTab, tampil || diam ? 0 : arah * Gerak.geserHalaman)
            .opacity(tampil ? 1 : 0)
            .animation(diam ? Gerak.pudar : tampil ? Gerak.halamanMasuk : Gerak.halamanKeluar, value: tampil)
            // Bukan `allowsHitTesting`: dimatikan selagi halamannya masih memantul, inset bawahnya kehilangan
            // area beranda (34 pt) dan isinya berhenti di balik tab bar. Yang aktif di atas menahan ketukannya.
            .zIndex(aktif ? 1 : 0)
            .accessibilityElement(children: .contain)
            .accessibilityHidden(!aktif)
            .onAppear { hadir = true }
    }
}

/// Isi tab tidak disusun ulang hanya karena tab berganti (Home dengan 1.000 Transaksi mahal). Data dan
/// binding yang dibaca layarnya sendiri tetap memperbaruinya.
private struct IsiTab<Isi: View>: View, @MainActor Equatable {
    let hariIni: Date
    @ViewBuilder let isi: () -> Isi

    static func == (a: Self, b: Self) -> Bool { a.hariIni == b.hariIni }

    var body: some View { isi() }
}
