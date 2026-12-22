import RenzoCore
import RenzoUI
import SwiftData
import SwiftUI

@main
struct RenzoApp: App {
    @State private var wadah = try? Penyimpanan.wadah()

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let nama = UserDefaults.standard.string(forKey: "katalog"), let bagian = Katalog.Bagian(rawValue: nama) {
                Katalog(bagian)
            } else {
                isi
            }
            #else
            isi
            #endif
        }
    }

    @ViewBuilder private var isi: some View {
        if let wadah {
            Kerangka().modelContainer(wadah)
        } else {
            VStack(spacing: Spasi.s12) {
                EmptyState(ikon: "warning32", judul: "Gagal memuat", isi: "Data tidak bisa dibaca. Coba lagi.")
                Button("Coba lagi") { wadah = try? Penyimpanan.wadah() }.buttonStyle(.utama)
            }
            .padding(Spasi.s16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Warna.page)
        }
    }
}
