import RenzoCore
import RenzoUI
import SwiftData
import SwiftUI

@main
struct RenzoApp: App {
    @State private var wadah = try? Penyimpanan.wadah()

    init() {
        BerkasSementara.bersihkan()
        // Juga saat dibangunkan di latar belakang oleh tombol notifikasi, sebelum ada layar.
        KabarCatat.daftarkanKategori()
        KabarDiketuk.bersama.pasang(
            tanggapi: { aksi, info in
                guard let context = try? Penyimpanan.wadah().mainContext else { return false }
                return await PengingatBills.tanggapi(aksi: aksi, info: info, context)
            }, sasaran: PengingatBills.sasaran)
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let nama = UserDefaults.standard.string(forKey: "katalog"), let bagian = Katalog.Bagian(rawValue: nama) {
                Katalog(bagian)
            } else if let nama = UserDefaults.standard.string(forKey: "bukaan"), let layar = Pembukaan(bagian: nama),
                      let wadah {
                layar.modelContainer(wadah).ketukTutupKeyboard()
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
            Akar().modelContainer(wadah).ketukTutupKeyboard()
        } else {
            VStack(spacing: Spasi.s12) {
                EmptyState(ikon: "warning32", judul: "Gagal Memuat", isi: "Data tidak bisa dibaca. Coba lagi.")
                Button("Coba lagi") { wadah = try? Penyimpanan.wadah() }.buttonStyle(.utama)
            }
            .padding(Spasi.s16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Warna.page)
        }
    }
}

/// Pembukaan sampai selesai, sesudahnya app; keduanya terkunci bila Face ID diaktifkan.
private struct Akar: View {
    @Environment(\.scenePhase) private var fase
    @Environment(\.modelContext) private var context
    @Query private var pengaturan: [Pengaturan]
    /// `false` sebelum keputusan mengunci diambil.
    @State private var diperiksa = false

    private var terkunci: Bool {
        pengaturan.first.map { $0.pembukaanSelesai && $0.faceID } ?? false
    }

    var body: some View {
        Group {
            if pengaturan.first?.pembukaanSelesai == true {
                Kerangka()
                    .onChange(of: fase, initial: true) {
                        if fase == .active { kabari() }
                        if fase == .background { Task { await KabarCatat.ingatkanDicek(context) } }
                    }
                    .environment(\.billsBerubah, kabari)
                    .environment(\.autentikasi, Autentikasi.aktifkan)
                    .environment(\.menungguKunci, !diperiksa || Kunci.bersama.sedangMengunci)
            } else {
                NavigationStack {
                    Pembukaan { await Autentikasi.aktifkan() }.toolbarVisibility(.hidden, for: .navigationBar)
                }
            }
        }
        .onAppear {
            if terkunci { Kunci.bersama.kunci() }
            diperiksa = true
        }
        .onChange(of: fase) {
            guard fase != .active else { return Kunci.bersama.lepasTutup() }
            guard terkunci else { return }
            if fase == .background { Kunci.bersama.kunci() } else { Kunci.bersama.tutup() }
        }
    }

    /// Mengisi halaman Notifikasi dan menjadwalkan Pengingat Bills.
    private func kabari() {
        try? Kabar.perbarui(context)
        Task { try? await PengingatBills.jadwalkan(context) }
    }
}
