import RenzoCore
import RenzoUI
import SwiftUI

/// Navigasi utama: empat tab, tombol + di tengah, dan lapisan di atas semuanya.
struct Kerangka: View {
    @State private var tab = TabRenzo.home
    @State private var kartu: PerluDicek?

    var body: some View {
        TabView(selection: $tab) {
            ForEach(TabRenzo.allCases, id: \.self) { item in
                Tab(value: item) {
                    layar(item).toolbarVisibility(.hidden, for: .tabBar)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Menu catat dibuat di M2.
            TabBar(aktif: $tab) {}
        }
        .lapisan(kartu != nil, letak: .bottom) {
            if let kartu { kartuKonfirmasi(kartu) }
        }
    }

    @ViewBuilder private func layar(_ item: TabRenzo) -> some View {
        switch item {
        case .home: Home(hariIni: hariIni) { kartu = $0 }
        case .stats, .pocket, .more:
            VStack(spacing: 0) {
                HeaderLayar(judul: item.rawValue)
                Spacer(minLength: 0)
            }
            .background(Warna.page)
        }
    }

    private func kartuKonfirmasi(_ hasil: PerluDicek) -> some View {
        KartuKonfirmasi(
            nominal: hasil.nominal, jenis: hasil.jenis, judul: hasil.judul, kategori: hasil.kategori?.nama,
            pocket: hasil.pocket?.nama, tanggal: hasil.tanggal, pocketTujuan: hasil.pocketTujuan?.nama,
            pengeluaranAsal: hasil.refundDari.map { ($0.tanggal, $0.nominal) }
        ) { aksi, label in
            switch aksi {
            case .nanti: Button { kartu = nil } label: { label }
            default: label
            }
        }
    }

    private var hariIni: Date {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-contoh") { return ContohData.hariIni }
        #endif
        return .now
    }
}
