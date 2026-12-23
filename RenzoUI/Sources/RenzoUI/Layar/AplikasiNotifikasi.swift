import RenzoCore
import SwiftData
import SwiftUI

/// Daftar app per kelompok dengan kotak centang dan pencarian.
private struct DaftarAplikasi: View {
    /// App di luar daftar yang sudah tersambung lewat "Catat Renzo".
    let lain: [String]
    let cari: String
    let terpilih: (String) -> Bool
    /// Keterangan di kanan, dan apakah baris bisa diketuk.
    let keadaan: (String) -> (keterangan: String?, aktif: Bool)
    let ketuk: (String) -> Void
    @State private var panduanLain = false

    var body: some View {
        let semua =
            AplikasiDidukung.Kelompok.allCases.map {
                ($0 == .bankDigital ? "Bank Digital" : $0.rawValue, AplikasiDidukung.daftar($0))
            }
            + [("Lainnya", lain.filter { !AplikasiDidukung.semua.contains($0) }.sorted())]
        let kelompok = semua.compactMap { judul, daftar in
            let app = daftar.filter { cari.isEmpty || $0.localizedCaseInsensitiveContains(cari) }
            return app.isEmpty ? nil : (judul, app)
        }
        if kelompok.isEmpty {
            EmptyState(
                ikon: "search32", judul: "App Tidak Ditemukan", isi: "Tambahkan lewat \"App tidak ada di daftar\".")
        }
        ForEach(kelompok, id: \.0) { k, daftar in
            JudulBagian(k)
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
                .buttonStyle(.baris)
        }
        .navigationDestination(isPresented: $panduanLain) { PanduanAppLain() }
    }
}

/// Mencentang app membuka lembar pilih Pocket; perubahan langsung tersimpan. Dipakai pembukaan dan More.
struct AplikasiLangsung: View {
    @Environment(\.modelContext) private var context
    @Query private var aplikasi: [AplikasiNotifikasi]
    @Query(filter: #Predicate<Pocket> { !$0.disembunyikan }, sort: \Pocket.urutan) private var pocket: [Pocket]
    @State private var cari = ""
    @State private var dipilih: String?
    @State private var tambahPocket = false
    var body: some View {
        VStack(spacing: Spasi.s12) {
            Input("Cari app", contoh: "Cari app", nilai: $cari, tanpaLabel: true)
            DaftarAplikasi(lain: aplikasi.map(\.namaApp), cari: cari) { app in
                baris(app) != nil
            } keadaan: { app in
                (baris(app).map { $0.pocket?.nama ?? "Pilih tiap kali" }, true)
            } ketuk: { app in
                if baris(app) != nil {
                    setel(app, ke: .lepas)
                } else {
                    dipilih = app
                }
            }
        }
        .bottomSheet(tampil: Binding(get: { dipilih != nil }, set: { if !$0 { dipilih = nil } })) { lembar }
    }

    private var lembar: some View {
        let app = dipilih ?? ""
        let daftar = pocket.filter { $0.jenis != .tunai }
        return LembarDaftar(judul: "Pocket untuk \(app)") {
            BarisLembar { setel(app, ke: .pilihTiapKali) } isi: {
                VStack(alignment: .leading, spacing: Spasi.s8) {
                    Text("Pilih tiap kali").gaya(.body)
                    Text("Renzo menanyakan Pocket di setiap notifikasi.").gaya(.label, Warna.teksSecondary)
                }
            }
            ForEach(daftar) { p in
                BarisPocket(pocket: p) { setel(app, ke: .pocket(p)) }
            }
            BarisLembar(terakhir: true) { tambahPocket = true } isi: { Text("Tambah Pocket").gaya(.body) }
        }
        .fullScreenCover(isPresented: $tambahPocket) {
            TambahPocket(aplikasiAwal: [app]) { dipilih = nil }
        }
    }

    private func baris(_ app: String) -> AplikasiNotifikasi? { aplikasi.first { $0.namaApp == app } }

    private func setel(_ app: String, ke setelan: SetelanApp) {
        // Galat di sini hanya untuk Pocket tunai, yang tidak ditawarkan di lembar.
        try? KelolaPocket.setelAplikasi(app, ke: setelan, context)
        dipilih = nil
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
        HalamanIsian("Aplikasi Notifikasi", kembali: { tutup() }) {
            Input("Cari app", contoh: "Cari app", nilai: $cari, tanpaLabel: true)
            DaftarAplikasi(lain: aplikasi.map(\.namaApp), cari: cari) { pilihan.contains($0) } keadaan: { app in
                let baris = aplikasi.first { $0.namaApp == app }
                // Bisa dipilih: menyimpannya memindahkan app ke Pocket ini.
                if baris?.pilihTiapKali == true { return ("Pilih tiap kali", true) }
                guard let p = baris?.pocket, p !== milik else { return (nil, true) }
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

/// "App tidak ada di daftar": panduan menambah app ke "Catat Renzo".
struct PanduanAppLain: View {
    @Environment(\.dismiss) private var tutup

    var body: some View {
        HalamanIsian("Tambah App Lain", kembali: { tutup() }) {
            LangkahAppLain()
        } aksi: {
            Button("Selesai") { tutup() }.buttonStyle(.utama)
        }
    }
}
