import RenzoCore
import RenzoUI
import SwiftData
import SwiftUI

/// Navigasi utama: empat tab, tombol + di tengah, dan lapisan di atas semuanya.
struct Kerangka: View {
    @Environment(\.modelContext) private var context
    @State private var tab = TabRenzo.home
    @State private var catat = false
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
            TabBar(aktif: $tab) { catat = true }
        }
        .menuCatat(tampil: $catat)
        .kartuKonfirmasi($kartu)
        // `initial`: saat app dibuka dari snippet, nilainya sudah terisi sebelum view ini muncul.
        .onChange(of: Tujuan.bersama.hasilBaca, initial: true) { bukaTujuan() }
    }

    private func bukaTujuan() {
        guard let id = Tujuan.bersama.hasilBaca else { return }
        Tujuan.bersama.hasilBaca = nil
        let cari = FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.id == id })
        if let hasil = try? context.fetch(cari).first { kartu = hasil }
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

    private var hariIni: Date {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-contoh") { return ContohData.hariIni }
        #endif
        return .now
    }
}
