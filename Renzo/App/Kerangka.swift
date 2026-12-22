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

    var body: some View {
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
            Home(hariIni: hariIni, tanggalKalender: $tanggalKalender, bukaBudget: { (tab, bagianStats) = (.stats, .budget) }) {
                kartu = $0
            }
        case .pocket: DaftarPocket()
        case .stats:
            Stats(hariIni: hariIni, bagian: $bagianStats) { (tab, tanggalKalender) = (.home, $0) }
        case .more:
            VStack(spacing: 0) {
                HeaderLayar(judul: item.rawValue)
                Spacer(minLength: 0)
            }
            .background(Warna.page)
        }
    }

    private var hariIni: Date {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-contoh") { return ContohData.hariIni }
        #endif
        return .now
    }
}
