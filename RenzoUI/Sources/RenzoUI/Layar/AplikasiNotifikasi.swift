import RenzoCore
import SwiftData
import SwiftUI

/// Daftar app per kelompok dengan kotak centang dan pencarian.
private struct DaftarAplikasi: View {
    /// App di luar daftar yang sudah tersambung lewat "Catat Renzo".
    let lain: [String]
    let cari: String
    let terpilih: (String) -> Bool
    /// Tulisan baris bila bukan nama app saja.
    var judul: (String) -> String = { $0 }
    /// Keterangan di kanan.
    var keterangan: (String) -> String? = { _ in nil }
    let ketuk: (String) -> Void
    @State private var panduanLain = false

    var body: some View {
        let semua =
            AplikasiDidukung.Kelompok.allCases.map {
                ($0 == .bankDigital ? "Bank Digital" : $0.rawValue, AplikasiDidukung.daftar($0))
            }
            + [("Lainnya", Set(lain).subtracting(AplikasiDidukung.semua).sorted())]
        let kelompok = semua.compactMap { judul, daftar in
            let app = daftar.filter { cari.isEmpty || $0.localizedCaseInsensitiveContains(cari) }
            return app.isEmpty ? nil : (judul, app)
        }
        if kelompok.isEmpty {
            EmptyState(
                ikon: "search32", judul: "App Tidak Ditemukan", isi: "Tambahkan lewat \"App Tidak Ada di Daftar\".")
        }
        ForEach(kelompok, id: \.0) { k, daftar in
            JudulBagian(k)
            VStack(spacing: 0) {
                ForEach(daftar, id: \.self) { app in
                    BarisCentang(judul(app), terpilih: terpilih(app), keterangan: keterangan(app)) { ketuk(app) }
                }
            }
            .padding(.horizontal, Spasi.s16)
            .padding(.vertical, Spasi.s4)
            .permukaan(Warna.card, elevasi: .satu)
        }
        KartuBaris {
            Button { panduanLain = true } label: { BarisIsian("App Tidak Ada di Daftar", nilai: "") }
                .buttonStyle(.baris)
        }
        .navigationDestination(isPresented: $panduanLain) { PanduanAppLain() }
    }
}

extension [AplikasiNotifikasi] {
    /// App yang punya Pocket, sekali per app, menurut urutan Pocket pertamanya.
    var berpocket: [String] {
        Dictionary(grouping: self, by: \.app)
            .compactMap { app, baris in baris.compactMap(\.pocket?.urutan).min().map { (urutan: $0, app: app) } }
            .sorted { ($0.urutan, $0.app) < ($1.urutan, $1.app) }
            .map(\.app)
    }

    /// Satu baris per pasangan app dan Pocket, jadi satu app bisa punya beberapa Pocket.
    func pocket(app: String, kecuali: Pocket? = nil) -> [Pocket] {
        filter { $0.app == app }.compactMap(\.pocket).filter { $0 !== kecuali }.sorted { $0.urutan < $1.urutan }
    }
}

/// Nama Pocket bila satu, jumlahnya bila lebih.
private func ringkas(_ pocket: [Pocket]) -> String? {
    pocket.count > 1 ? "\(pocket.count) Pocket" : pocket.first?.nama
}

/// Mengetuk app membuka lembar centang Pocket; berlaku setelah "Simpan". Dipakai pembukaan dan More.
struct AplikasiLangsung: View {
    @Environment(\.modelContext) private var context
    @Query private var aplikasi: [AplikasiNotifikasi]
    @Query(filter: #Predicate<Pocket> { !$0.disembunyikan && !$0.dihapus }, sort: \Pocket.urutan) private var pocket: [Pocket]
    @Query private var pengaturan: [Pengaturan]
    @State private var cari = ""
    @State private var dipilih: String?
    @State private var centang: Set<UUID> = []
    @State private var tambahPocket = false
    @State private var pesan: PesanToast?
    @Environment(\.dynamicTypeSize) private var ukuranHuruf
    var body: some View {
        VStack(spacing: Spasi.s12) {
            Input("Cari app", contoh: "Cari app", nilai: $cari, tanpaLabel: true)
            DaftarAplikasi(lain: aplikasi.map(\.app), cari: cari) { app in
                !aplikasi.pocket(app: app).isEmpty
            } keterangan: { app in
                ringkas(aplikasi.pocket(app: app))
            } ketuk: { app in
                centang = tersambung(app)
                dipilih = app
            }
        }
        .bottomSheet(tampil: Binding(get: { dipilih != nil }, set: { if !$0 { dipilih = nil } })) { lembar }
    }

    private var lembar: some View {
        let app = dipilih ?? ""
        let daftar = pocket.filter { $0.jenis != .tunai }
        let sembunyi = pengaturan.first?.saldoDisembunyikan ?? false
        return VStack(spacing: Spasi.s12) {
            // Lebih rendah dari biasa: ada tombol di bawahnya, dan lembarnya harus muat di layar 667 pt.
            LembarDaftar(
                judul: "Pocket untuk \(app)", batas: ukuranHuruf.isAccessibilitySize ? 260 : 400,
                judulIkutGulir: ukuranHuruf.isAccessibilitySize
            ) {
                Text("Centang lebih dari satu, dan Renzo menanyakan Pocket di setiap notifikasi.")
                    .gaya(.label, Warna.teksSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, Spasi.s8)
                ForEach(daftar) { p in
                    BarisCentang(
                        p.nama, terpilih: centang.contains(p.id),
                        keterangan: sembunyi ? "Rp ••••••" : Rupiah.teks(Hitung.saldo(p))
                    ) {
                        Getar.pilih()
                        if centang.remove(p.id) == nil { centang.insert(p.id) }
                    }
                }
            }
            AreaBawah(luber: Spasi.s16) {
                Button("Tambah Pocket") { tambahPocket = true }.buttonStyle(.kedua)
                Button("Simpan") { simpan(app) }.buttonStyle(.utama)
            }
        }
        // Pocket yang baru dibuat dari lembar ini langsung tercentang.
        .onChange(of: tersambung(app)) { lama, baru in centang.formUnion(baru.subtracting(lama)) }
        .toast($pesan)
        .halaman(tampil: $tambahPocket) { _ in TambahPocket(aplikasiAwal: [app]) }
        // Centang yang belum disimpan, atau Pocket baru yang sedang diisi.
        .preference(key: IsianBelumDisimpan.self, value: tambahPocket || centang != tersambung(app))
    }

    private func tersambung(_ app: String) -> Set<UUID> { Set(aplikasi.pocket(app: app).map(\.id)) }

    private func simpan(_ app: String) {
        for p in pocket where p.jenis != .tunai {
            var milik = Set(p.aplikasi.map(\.app))
            guard milik.contains(app) != centang.contains(p.id) else { continue }
            milik.formSymmetricDifference([app])
            do { try KelolaPocket.aturAplikasi(milik, untuk: p, context) } catch {
                // Lembarnya tetap terbuka, supaya tidak terlihat seperti tersimpan.
                pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
                return
            }
        }
        dipilih = nil
    }
}

/// Memilih app untuk satu Pocket. App milik Pocket lain tetap bisa dipilih.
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
            DaftarAplikasi(lain: aplikasi.map(\.app), cari: cari) { pilihan.contains($0) } judul: { app in
                ringkas(aplikasi.pocket(app: app, kecuali: milik)).map { "\(app) · juga di \($0)" } ?? app
            } ketuk: { app in
                if pilihan.remove(app) == nil { pilihan.insert(app) }
            }
        } aksi: {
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
