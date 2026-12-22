import RenzoCore
import SwiftData
import SwiftUI

/// Daftar app per kelompok dengan kotak centang dan pencarian.
private struct DaftarAplikasi: View {
    let cari: String
    let terpilih: (String) -> Bool
    /// Keterangan di kanan, dan apakah baris bisa diketuk.
    let keadaan: (String) -> (keterangan: String?, aktif: Bool)
    let ketuk: (String) -> Void
    @Environment(\.tautanShortcut) private var tautan
    @State private var panduanLain = false

    var body: some View {
        let kelompok = AplikasiDidukung.Kelompok.allCases.compactMap { k in
            let app = AplikasiDidukung.daftar(k).filter { cari.isEmpty || $0.localizedCaseInsensitiveContains(cari) }
            return app.isEmpty ? nil : (k, app)
        }
        if kelompok.isEmpty {
            EmptyState(
                ikon: "search32", judul: "App tidak ditemukan", isi: "Tambahkan lewat \"App tidak ada di daftar\".")
        }
        ForEach(kelompok, id: \.0) { k, daftar in
            JudulBagian(k.rawValue)
            VStack(spacing: 0) {
                ForEach(daftar, id: \.self) { app in
                    let k = keadaan(app)
                    BarisCentang(app, terpilih: terpilih(app), keterangan: k.keterangan) { ketuk(app) }
                        .disabled(!k.aktif)
                }
            }
            .padding(.horizontal, Spasi.s16)
            .padding(.vertical, Spasi.s4)
            .permukaan(Warna.card, elevasi: .satu)
        }
        KartuBaris {
            Button { panduanLain = true } label: { BarisIsian("App tidak ada di daftar", nilai: "") }
                .buttonStyle(.plain)
        }
        .fullScreenCover(isPresented: $panduanLain) { PanduanAppLain(tautan: tautan) }
    }
}

extension EnvironmentValues {
    /// Link "Tambah Shortcut" untuk layar di dalam form, yang tidak menerimanya lewat argumen.
    @Entry var tautanShortcut: URL?
}

/// Mencentang app membuka lembar pilih Pocket; perubahan langsung tersimpan. Dipakai pembukaan dan More.
struct AplikasiLangsung: View {
    @Environment(\.modelContext) private var context
    @Query private var aplikasi: [AplikasiNotifikasi]
    @Query(filter: #Predicate<Pocket> { !$0.disembunyikan }, sort: \Pocket.urutan) private var pocket: [Pocket]
    @State private var cari = ""
    @State private var dipilih: String?
    @State private var tambahPocket = false
    let tautan: URL?

    var body: some View {
        VStack(spacing: Spasi.s12) {
            Input("Cari app", contoh: "Cari app", nilai: $cari, tanpaLabel: true)
            DaftarAplikasi(cari: cari) { app in
                pemilik(app) != nil
            } keadaan: { app in
                (pemilik(app)?.nama, true)
            } ketuk: { app in
                if let p = pemilik(app) {
                    atur(p) { $0.remove(app) }
                } else {
                    dipilih = app
                }
            }
        }
        .bottomSheet(tampil: Binding(get: { dipilih != nil }, set: { if !$0 { dipilih = nil } })) { lembar }
    }

    private var lembar: some View {
        let app = dipilih ?? ""
        return VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("Pocket untuk \(app)").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(pocket.filter { $0.jenis != .tunai }) { p in
                    Button { pasang(app, ke: p) } label: {
                        BarisIsian(p.nama, nilai: Rupiah.teks(Hitung.saldo(p)))
                    }
                    .buttonStyle(.plain)
                }
                Button { tambahPocket = true } label: { BarisIsian("Tambah Pocket", nilai: "") }
                    .buttonStyle(.plain)
            }
        }
        .fullScreenCover(isPresented: $tambahPocket) {
            TambahPocket(aplikasiAwal: [app]) { dipilih = nil }
        }
    }

    private func pemilik(_ app: String) -> Pocket? { aplikasi.first { $0.namaApp == app }?.pocket }

    private func pasang(_ app: String, ke p: Pocket) {
        atur(p) { $0.insert(app) }
        dipilih = nil
    }

    private func atur(_ p: Pocket, _ ubah: (inout Set<String>) -> Void) {
        var daftar = Set(p.aplikasi.map(\.namaApp))
        ubah(&daftar)
        // Galat di sini hanya bila app sudah dipakai Pocket lain, yang tidak bisa terjadi dari layar ini.
        try? KelolaPocket.aturAplikasi(daftar, untuk: p, context)
    }
}

/// Memilih app untuk satu Pocket. App milik Pocket lain tidak bisa dipilih.
struct PilihAplikasi: View {
    @Environment(\.dismiss) private var tutup
    @Query private var aplikasi: [AplikasiNotifikasi]
    @State private var cari = ""
    @State private var pilihan: Set<String>
    let milik: Pocket?
    let simpan: (Set<String>) -> Void

    init(awal: Set<String>, milik: Pocket? = nil, simpan: @escaping (Set<String>) -> Void) {
        _pilihan = State(initialValue: awal)
        self.milik = milik
        self.simpan = simpan
    }

    var body: some View {
        HalamanIsian("Aplikasi notifikasi", kembali: { tutup() }) {
            Input("Cari app", contoh: "Cari app", nilai: $cari, tanpaLabel: true)
            DaftarAplikasi(cari: cari) { pilihan.contains($0) } keadaan: { app in
                guard let p = aplikasi.first(where: { $0.namaApp == app })?.pocket, p !== milik else {
                    return (nil, true)
                }
                return ("dipakai \(p.nama)", false)
            } ketuk: { app in
                if pilihan.remove(app) == nil { pilihan.insert(app) }
            }
            Button("Simpan") {
                simpan(pilihan)
                tutup()
            }
            .buttonStyle(.utama)
        }
    }
}

/// "App tidak ada di daftar": panduan memasang shortcut kedua.
struct PanduanAppLain: View {
    @Environment(\.dismiss) private var tutup
    @Environment(\.openURL) private var buka
    let tautan: URL?

    var body: some View {
        HalamanIsian("Tambah app lain", kembali: { tutup() }) {
            LangkahAppLain()
        } aksi: {
            Button("Selesai") { tutup() }.buttonStyle(.kedua)
            Button("Tambah Shortcut") { buka(tautan ?? .shortcuts) }.buttonStyle(.utama)
        }
    }
}

extension URL {
    /// Membuka app Shortcuts, dipakai selama link shortcut Renzo belum ada.
    static let shortcuts = URL(string: "shortcuts://")!
}
