import RenzoCore
import SwiftData
import SwiftUI

/// Splash, sapaan, tiga langkah setup, lalu app notifikasi, panduan Shortcuts, dan Back Tap.
/// Hasil permintaan "Aktifkan Face ID".
public enum HasilFaceID: Sendable {
    case aktif, batal, tanpaPasscode
}

extension PesanToast {
    /// Tanpa passcode tidak ada yang mengunci, jadi Face ID tidak boleh tampil aktif.
    static let tanpaPasscode = PesanToast("Aktifkan passcode iPhone dulu.", nada: .bahaya)
}

public struct Pembukaan: View {
    enum Langkah: Int { case splash, sapaan, pocket, periode, faceID, aplikasi, shortcuts, backTap }

    @Environment(\.modelContext) private var context
    @Query private var pocket: [Pocket]
    @Query private var aplikasi: [AplikasiNotifikasi]
    @Environment(\.openURL) private var buka
    @State private var langkah: Langkah
    @State private var isian = IsianPocket()
    @State private var pilihApp = false
    @State private var tanggalMulai = 1

    @State private var pesanToast: PesanToast?
    @State private var shortcutTerkirim = false
    @State private var backTapTerkirim = false

    let aktifkanFaceID: () async -> HasilFaceID

    /// `aktifkanFaceID`: meminta autentikasi.
    public init(aktifkanFaceID: @escaping () async -> HasilFaceID) {
        self.init(mulai: .splash, aktifkanFaceID: aktifkanFaceID)
    }

    init(mulai: Langkah, aktifkanFaceID: @escaping () async -> HasilFaceID) {
        _langkah = State(initialValue: mulai)
        self.aktifkanFaceID = aktifkanFaceID
    }

    #if DEBUG
    /// Membuka langkah tertentu untuk perbandingan dengan Figma.
    public init?(bagian: String) {
        let semua: [String: Langkah] = [
            "splash": .splash, "sapaan": .sapaan, "pocket": .pocket, "periode": .periode, "faceid": .faceID,
            "shortcuts": .shortcuts, "aplikasi": .aplikasi, "backtap": .backTap,
        ]
        guard let mulai = semua[bagian] else { return nil }
        self.init(mulai: mulai) { .batal }
    }
    #endif

    public var body: some View {
        layar
            .background(Warna.page)
            .animation(.default, value: langkah)
            .toast($pesanToast)
    }

    @ViewBuilder private var layar: some View {
        switch langkah {
        case .splash:
            susunan(tengah: true) {
                AnimasiOnboarding()
                Text("Renzo").gaya(.display)
                Text("Uangmu, tercatat tanpa ngetik.").gaya(.body, Warna.teksSecondary).multilineTextAlignment(.center)
            }
            .task {
                try? await Task.sleep(for: .seconds(1.5))
                if !Task.isCancelled, langkah == .splash { langkah = .sapaan }
            }
        case .sapaan:
            susunan(tengah: true) {
                AnimasiOnboarding()
                judul("Hai, Selamat Datang di Renzo",
                      "Renzo mencatat uang keluar dan masuk dari notifikasi, screenshot, dan foto struk. Datamu disimpan di HP ini.")
            } aksi: {
                Button("Mulai") { langkah = pocket.allSatisfy(\.dihapus) ? .pocket : .periode }.buttonStyle(.utama)
            }
        case .pocket:
            susunan(titik: 1) {
                AnimasiOnboarding()
                judul("Buat Pocket Pertama",
                      "Pocket adalah tempat kamu menyimpan uang. Saldo awal diisi sekali, setelah itu dihitung dari transaksi.")
                KartuBaris {
                    BarisPilih("Jenis", pilihan: JenisPocket.allCases, nilai: $isian.jenis, pemisah: true) { $0.label }
                    BarisPocketBaru(isian: $isian) { pilihApp = true }
                }
                if let pesan = isian.pesanGalat {
                    Text(pesan).gaya(.label, Warna.bahaya).transition(.opacity.animation(Gerak.pudar))
                }
            } aksi: {
                Button("Lanjut") { if isian.simpan(context) { langkah = .periode } }
                    .buttonStyle(.utama)
                    .tunggu(isian.lengkap ? nil : "Isi Nama dulu.")
            }
            .onChange(of: isian.nama) { isian.galat = nil }
            .onChange(of: isian.galat) { if isian.galat != nil { Getar.galat() } }
            .geserGalat(isian.galat)
            .navigationDestination(isPresented: $pilihApp) {
                PilihAplikasi(awal: isian.aplikasi) { isian.aplikasi = $0 }
            }
        case .periode:
            susunan(titik: 2) {
                AnimasiOnboarding()
                judul("Atur Periode",
                      "Periode dimulai di tanggal yang kamu pilih. Pilih tanggal gajianmu, atau biarkan tanggal 1.")
                KartuBaris {
                    BarisPilih("Mulai Tanggal", pilihan: Array(1...31), nilai: $tanggalMulai, pemisah: true) { "\($0)" }
                    BarisIsian("Periode Ini", nilai: Periode(tanggalMulai: tanggalMulai, memuat: .now).label, panah: false)
                }
            } aksi: {
                Button("Lanjut") {
                    langkah = .faceID
                }
                .buttonStyle(.utama)
            }
            // Disimpan tiap diganti, supaya pilihan tidak hilang bila app ditutup di tengah pembukaan.
            .onAppear { tanggalMulai = (try? RenzoStore.pengaturan(context))?.tanggalMulaiPeriode ?? 1 }
            .onChange(of: tanggalMulai) { simpan { $0.tanggalMulaiPeriode = tanggalMulai } }
        case .faceID:
            susunan(titik: 3) {
                AnimasiOnboarding()
                judul("Kunci Renzo dengan Face ID",
                      "Hanya kamu yang bisa membuka Renzo. Kalau Face ID tidak berhasil, Renzo meminta passcode iPhone.")
            } aksi: {
                Button("Nanti saja") { langkah = .aplikasi }.buttonStyle(.ketiga)
                Button("Aktifkan Face ID") {
                    Task {
                        switch await aktifkanFaceID() {
                        case .aktif:
                            simpan { $0.faceID = true }
                            langkah = .aplikasi
                        case .tanpaPasscode: pesanToast = .tanpaPasscode
                        case .batal: break
                        }
                    }
                }
                .buttonStyle(.utama)
            }
        case .aplikasi:
            susunan(titik: 4) {
                judul("Aplikasi Notifikasi", "Centang app yang kamu pakai, lalu pilih Pocket.")
                AplikasiLangsung()
            } aksi: {
                Button("Lewati") { langkah = .shortcuts }.buttonStyle(.ketiga)
                Button("Lanjut") { langkah = .shortcuts }.buttonStyle(.utama)
            }
        case .shortcuts:
            let daftar = aplikasi.berpocket
            susunan(titik: 4) {
                AnimasiOnboarding()
                judul("Sambungkan Shortcuts",
                      "Shortcuts meneruskan notifikasi bank dan e-wallet ke Renzo. Bisa dibuka lagi dari More.")
                if daftar.isEmpty {
                    Text("Belum ada app dipilih. Pilih nanti di More, Aplikasi Notifikasi.")
                        .gaya(.body, Warna.teksSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    JudulBagian("Pilih App Ini di Shortcuts")
                    KartuBaris {
                        ForEach(daftar, id: \.self) { app in
                            BarisIsian(app, nilai: "", pemisah: app != daftar.last, panah: false)
                        }
                    }
                }
                LangkahShortcuts(adaDaftar: !daftar.isEmpty).masuk(3)
            } aksi: {
                // Tetap di sini sesudah Shortcuts dipilih, supaya langkah "Enabled" masih terbaca saat kembali.
                if shortcutTerkirim {
                    Button("Buka Catat Renzo") {
                        buka(.catatRenzo) { if !$0 { pesanToast = .catatRenzoGagal } }
                    }.buttonStyle(.kedua)
                    Button("Lanjut") {
                        Task {
                            await KabarDiketuk.mintaIzin()
                            langkah = .backTap
                        }
                    }.buttonStyle(.utama)
                } else {
                    Button("Lewati") { langkah = .backTap }.buttonStyle(.ketiga)
                    Button("Tambah Shortcut", action: tambahShortcut).buttonStyle(.utama)
                }
            }
        case .backTap:
            susunan(titik: 4) {
                AnimasiOnboarding()
                judul("Aktifkan Back Tap", "Ketuk bagian belakang iPhone, Renzo langsung membaca bukti transfer di layar.")
                LangkahBackTap().masuk(3)
            } aksi: {
                // Tidak pindah sendiri, supaya langkah 2–5 masih terbaca saat kembali.
                if backTapTerkirim {
                    Button("Tambah Shortcut", action: tambahBackTap).buttonStyle(.kedua)
                    Button("Selesai") { selesai() }.buttonStyle(.utama)
                } else {
                    Button("Lewati") { selesai() }.buttonStyle(.ketiga)
                    Button("Tambah Shortcut", action: tambahBackTap).buttonStyle(.utama)
                }
            }
        }
    }

    private func tambahShortcut() {
        Task {
            // Ditanya dulu, supaya dialog izin tidak menimpa menu "Buka di…".
            await KabarDiketuk.mintaIzin()
            if !PasangShortcut.buka("Catat Renzo", terkirim: { shortcutTerkirim = true }) { pesanToast = .shortcutGagal }
        }
    }

    private func tambahBackTap() {
        if !PasangShortcut.buka("Baca Layar Renzo", terkirim: { backTapTerkirim = true }) { pesanToast = .shortcutGagal }
    }

    /// Titik langkah, isi yang bisa digulir, dan tombol yang menempel di bawah.
    private func susunan(
        titik: Int? = nil, tengah: Bool = false,
        @ViewBuilder _ isi: () -> some View, @ViewBuilder aksi: () -> some View = { EmptyView() }
    ) -> some View {
        let isi = isi(), aksi = aksi()
        return VStack(spacing: 0) {
            GeometryReader { ruang in
                ScrollView {
                    VStack(spacing: Spasi.s12) {
                        if let titik { TitikLangkah(aktif: titik) }
                        isi
                    }
                    .environment(\.ruangSempit, ruang.size.height < 600)
                    .padding(.horizontal, Spasi.s16)
                    .padding(.vertical, Spasi.s12)
                    .frame(maxWidth: .infinity, minHeight: ruang.size.height, alignment: tengah ? .center : .top)
                }
                .scrollBounceBehavior(.basedOnSize)
                // Isi yang digulir tidak boleh menimpa status bar.
                .clipped()
                .scrollDismissesKeyboard(.interactively)
                .ikutKetikan()
            }
            AreaBawah { aksi }
                // "Lewati" berganti "Lanjut" setelah Shortcuts dibuka.
                .animation(Gerak.pudar, value: [shortcutTerkirim, backTapTerkirim])
        }
        .sampaiDasar()
        .id(langkah)
    }

    @ViewBuilder private func judul(_ teks: String, _ isi: String) -> some View {
        Text(teks).gaya(.title).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader).masuk(1)
        Text(isi).gaya(.body, Warna.teksSecondary).multilineTextAlignment(.center).masuk(2)
    }

    private func simpan(_ ubah: (Pengaturan) -> Void) {
        guard let p = try? RenzoStore.pengaturan(context) else { return }
        ubah(p)
        try? context.save()
    }

    private func selesai() {
        simpan { $0.pembukaanSelesai = true }
    }
}

/// Tiga objek 3D yang melayang pelan; diam saat Reduce Motion aktif.
extension EnvironmentValues {
    @Entry fileprivate var ruangSempit = false
}

private struct AnimasiOnboarding: View {
    @Environment(\.ruangSempit) private var sempit
    @Environment(\.accessibilityReduceMotion) private var diam
    @State private var naik = false

    var body: some View {
        // Saat keyboard tampil, ilustrasi mengalah supaya isian tidak tertutup tombol.
        if !sempit { gambar.masuk(0) }
    }

    private var gambar: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            objek("obKartu", lebar: 190, tinggi: 171.7, x: 84, y: 32, geser: -5, putar: 1.5)
            objek("obUang", lebar: 118.3, tinggi: 116, x: 13.3, y: 96, geser: 5, putar: -2)
            objek("obDompet", lebar: 96, tinggi: 106, x: 238, y: 104, geser: 4, putar: 2)
        }
        .frame(width: 358, height: 240)
        .accessibilityHidden(true)
        .onAppear {
            guard !diam else { return }
            withAnimation(.easeInOut(duration: 1.5).repeatForever()) { naik = true }
        }
    }

    private func objek(
        _ nama: String, lebar: CGFloat, tinggi: CGFloat, x: CGFloat, y: CGFloat, geser: CGFloat, putar: Double
    ) -> some View {
        Image(decorative: nama, bundle: .module)
            .resizable()
            .frame(width: lebar, height: tinggi)
            // Gambarnya berlatar warna halaman; `darken` membuat yang bertumpuk tidak saling menutup.
            .blendMode(.darken)
            .rotationEffect(.degrees(naik ? putar : 0))
            .offset(x: x, y: y + (naik ? geser : 0))
    }
}
