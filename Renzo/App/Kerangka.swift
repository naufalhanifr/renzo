import RenzoCore
import RenzoUI
import SwiftUI

/// Navigasi utama: empat tab, tombol + di tengah, dan lapisan di atas semuanya.
struct Kerangka: View {
    @State private var tab = TabRenzo.home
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
        .environment(\.hariIni, hariIni)
        // Tengah malam, ganti jam, atau ganti zona waktu; kembali dari latar lewat `fase`.
        .onChange(of: fase) { if fase == .active { hariIni = Jam.sekarang() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            hariIni = Jam.sekarang()
        }
    }

    private var tabUtama: some View {
        TabView(selection: $tab) {
            ForEach(TabRenzo.allCases, id: \.self) { item in
                Tab(value: item) {
                    // Sisipannya di tiap tab: dipasang di TabView, isinya tidak ikut bergeser dan baris
                    // terbawah tertinggal di balik tab bar.
                    layar(item)
                        .safeAreaInset(edge: .bottom, spacing: 0) { TabBar(aktif: $tab) { catat = true } }
                        .toolbarVisibility(.hidden, for: .tabBar)
                }
            }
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
            Stats(hariIni: hariIni, bagian: $bagianStats) { (tab, tanggalKalender) = (.home, $0) }
        case .more: More(hariIni: hariIni)
        }
    }

}
