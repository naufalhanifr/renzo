import RenzoCore
import SwiftData
import SwiftUI
import UserNotifications

extension EnvironmentValues {
    /// Meminta Face ID atau passcode. App yang mengisinya.
    @Entry public var autentikasi: @MainActor () async -> HasilFaceID = { .batal }
}

/// Tab "More": pengaturan Transaksi, app, data, dan tentang app.
public struct More: View {
    private enum Tujuan: String, Identifiable {
        case periode, shortcuts, aplikasi, backTap, pengingat, faceID, cadangan, tentang, yangBaru, privasi
        var id: Self { self }
    }

    @Query private var pengaturan: [Pengaturan]
    @Query private var semuaBills: [Bills]
    @State private var tujuan: Tujuan?
    let hariIni: Date

    public init(hariIni: Date = .now) { self.hariIni = hariIni }

    public var body: some View {
        let periode = Periode(tanggalMulai: pengaturan.first?.tanggalMulaiPeriode ?? 1, memuat: hariIni)
        VStack(spacing: 0) {
            HeaderLayar(judul: "More", kanan: { TombolNotifikasi() })
            ScrollView {
                VStack(spacing: Spasi.s12) {
                    JudulBagian("Transaksi")
                    KartuMenu {
                        baris(
                            "calendar", "Periode",
                            "\(Calendar.renzo.component(.day, from: periode.mulai)) – \(Calendar.renzo.component(.day, from: periode.selesai))",
                            .periode)
                        baris("info", "Setup Shortcuts", nil, .shortcuts)
                        baris("kategori", "Aplikasi Notifikasi", nil, .aplikasi)
                        baris("backtap", "Back Tap", nil, .backTap, pemisah: false)
                    }
                    JudulBagian("Pengaturan")
                    KartuMenu {
                        baris(
                            "bell", "Pengingat Bills",
                            semuaBills.tagihan.isEmpty ? nil : "\(semuaBills.tagihan.filter(\.pengingat).count) dari \(semuaBills.tagihan.count) aktif", .pengingat)
                        baris(
                            "faceid20", "Face ID", pengaturan.first?.faceID == true ? "Aktif" : "Nonaktif", .faceID,
                            pemisah: false)
                    }
                    JudulBagian("Data")
                    KartuMenu {
                        baris("export", "Cadangan Data", "Ekspor, impor, CSV", .cadangan, pemisah: false)
                    }
                    JudulBagian("Tentang")
                    KartuMenu {
                        baris("info", "Tentang Renzo", nil, .tentang)
                        baris("note", "Yang Baru", versiApp, .yangBaru)
                        baris("lock", "Privasi", "Di mana data disimpan", .privasi)
                        ShareLink(
                            item: "Aku pakai Renzo buat mencatat keuangan dari notifikasi bank, screenshot, dan foto struk."
                        ) { isiBaris("export", "Bagikan Renzo", nil, pemisah: false) }
                            .buttonStyle(.baris)
                    }
                }
                .padding(.horizontal, Spasi.s16)
                .padding(.top, Spasi.s12)
                .padding(.bottom, Spasi.s24)
            }
            .keAtasSaatDiketuk()
            .scrollBounceBehavior(.basedOnSize)
            .geserTab()
        }
        .background(Warna.page)
        .navigationDestination(item: $tujuan) { layar($0) }
    }

    @ViewBuilder private func layar(_ tujuan: Tujuan) -> some View {
        switch tujuan {
        case .periode: AturPeriode(hariIni: hariIni)
        case .shortcuts: PanduanShortcuts()
        case .aplikasi: HalamanAplikasi()
        case .backTap: PanduanBackTap()
        case .pengingat: PengaturanPengingat(hariIni: hariIni)
        case .faceID: PengaturanFaceID()
        case .cadangan: CadanganData()
        case .tentang: TentangRenzo()
        case .yangBaru: LayarYangBaru()
        case .privasi: Privasi()
        }
    }

    private func baris(
        _ ikon: String, _ judul: String, _ keterangan: String?, _ ke: Tujuan, pemisah: Bool = true
    ) -> some View {
        Button { tujuan = ke } label: { isiBaris(ikon, judul, keterangan, pemisah: pemisah) }
            .buttonStyle(.baris)
    }

    private func isiBaris(_ ikon: String, _ judul: String, _ keterangan: String?, pemisah: Bool) -> some View {
        HStack(spacing: Spasi.s12) {
            Ubin(ikon: ikon, ukuran: .baris)
            VStack(alignment: .leading, spacing: Spasi.s2) {
                Text(judul).gaya(.body)
                if let keterangan { Text(keterangan).gaya(.label, Warna.teksSecondary) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary)
        }
        .padding(.vertical, Spasi.s12)
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) { if pemisah { Warna.pemisah.frame(height: 1) } }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct KartuMenu<Isi: View>: View {
    @ViewBuilder let isi: Isi

    var body: some View {
        VStack(spacing: 0) { isi }
            .padding(.horizontal, Spasi.s12)
            .permukaan(Warna.card, elevasi: .satu)
    }
}

private struct Privasi: View {
    @Environment(\.dismiss) private var tutup

    private let bagian = [
        ("Data di iPhone Ini", "Catatanmu disimpan di iPhone ini dan tidak dikirim ke Renzo."),
        ("Cadangan iCloud", "Kalau Cadangan iCloud menyala, data Renzo ikut tersimpan di sana."),
        ("File Cadangan dan CSV", "Siapa pun yang memegang filenya bisa membaca isinya. Simpan dan kirim dengan hati-hati."),
        ("Catat Renzo", "Pasang hanya dari dalam Renzo. Shortcut dari orang lain bisa meneruskan notifikasi bank, termasuk kode OTP."),
        ("Potret Layar", "Secara otomatis, layar dipotret hanya saat ada notifikasi pembayaran tanpa nama toko. Gambarnya dibaca di iPhone ini dan hanya nama tokonya yang diambil. Gambar dan teksnya tidak disimpan atau dikirim."),
        ("Kunci Face ID", "Ini pilihan. Nyalakan di More bila mau."),
    ]

    var body: some View {
        HalamanIsian("Privasi", kembali: { tutup() }) {
            VStack(alignment: .leading, spacing: Spasi.s24) {
                ForEach(bagian, id: \.0) { judul, isi in
                    VStack(alignment: .leading, spacing: Spasi.s4) {
                        Text(judul).gaya(.bodyMedium).accessibilityAddTraits(.isHeader)
                        Text(isi).gaya(.body, Warna.teksSecondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct AturPeriode: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @Environment(\.billsBerubah) private var billsBerubah
    @State private var tanggalMulai = 1
    @State private var pesan: PesanToast?
    let hariIni: Date

    var body: some View {
        HalamanIsian("Periode", kembali: { tutup() }) {
            KartuBaris {
                BarisPilih("Mulai Tanggal", pilihan: Array(1...31), nilai: $tanggalMulai, pemisah: true) { "\($0)" }
                BarisIsian("Periode Ini", nilai: Periode(tanggalMulai: tanggalMulai, memuat: hariIni).label, panah: false)
            }
            Text("Berlaku untuk semua Pocket. Bila tanggalnya tidak ada di bulan itu, Periode mulai di hari terakhir.")
                .gaya(.body, Warna.teksSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } aksi: {
            Button("Simpan", action: simpan).buttonStyle(.utama)
        }
        .onAppear { tanggalMulai = (try? RenzoStore.pengaturan(context))?.tanggalMulaiPeriode ?? 1 }
        .toast($pesan)
    }

    private func simpan() {
        do {
            try RenzoStore.pengaturan(context).tanggalMulaiPeriode = tanggalMulai
            try context.save()
            billsBerubah()
            tutup()
        } catch {
            context.rollback()
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}

/// Baris status app: "Tersambung · Terakhir …" bila notifikasinya sudah pernah sampai.
func tulisanSambungan(_ terakhir: Date?, hariIni: Date) -> (status: String, kapan: String?) {
    guard let terakhir else { return ("Belum ada notifikasi masuk", nil) }
    return ("Tersambung", "Terakhir \(waktuNotifikasi(terakhir, hariIni: hariIni))")
}

/// "hari ini, 14.05", "kemarin, 19.40", "20 Des, 12.30", atau "23 Des 2025, 12.30".
func waktuNotifikasi(_ terakhir: Date, hariIni: Date) -> String {
    let kalender = Calendar.renzo
    let selisih = kalender.dateComponents(
        [.day], from: kalender.startOfDay(for: terakhir), to: kalender.startOfDay(for: hariIni)).day ?? 0
    let kapan = switch selisih {
    case ...0: "hari ini"
    case 1: "kemarin"
    default: kalender.isDate(terakhir, equalTo: hariIni, toGranularity: .year)
        ? Tanggal.pendek(terakhir) : Tanggal.tanpaHari(terakhir)
    }
    return "\(kapan), \(Tanggal.jam(terakhir))"
}

struct PanduanShortcuts: View {
    @Environment(\.dismiss) private var tutup
    @Query private var aplikasi: [AplikasiNotifikasi]
    @State private var pesan: PesanToast?
    @State private var ditolak = false
    @State private var terakhir: [String: Date] = [:]
    @State private var pilihApp = false
    @State private var belumMasuk = false
    @Environment(\.openURL) private var buka
    @Environment(\.scenePhase) private var fase

    var body: some View {
        let daftar = aplikasi.berpocket
        HalamanIsian("Setup Shortcuts", kembali: { tutup() }) {
            if ditolak {
                Banner("Notifikasi Belum Diizinkan", pesan: "Transaksi tetap menunggu konfirmasimu, hanya tanpa kabar dari Renzo.", nada: .peringatan)
            }
            JudulBagian("App Kamu")
            if daftar.isEmpty {
                KartuBaris {
                    Button { pilihApp = true } label: { BarisIsian("Pilih App Notifikasi", nilai: "") }
                        .buttonStyle(.baris)
                }
            } else {
                KartuBaris {
                    ForEach(daftar, id: \.self) { app in
                        let tulisan = tulisanSambungan(terakhir[app], hariIni: .now)
                        BarisTransaksi(
                            ikon: terakhir[app] == nil ? "kat-clock" : "success20", judul: app,
                            subjudul: tulisan.status, nominal: "", warna: Warna.teksPrimary,
                            pemisah: app != daftar.last, jam: tulisan.kapan)
                        .utuh()
                    }
                }
                if daftar.contains(where: { terakhir[$0] == nil }) {
                    Text("Cek app itu di Catat Renzo dan Automation-nya, lalu tunggu notifikasi berikutnya.")
                        .gaya(.body, Warna.teksSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Button("Buka Catat Renzo") {
                buka(.catatRenzo) { if !$0 { pesan = .catatRenzoGagal } }
            }
            .buttonStyle(.kedua)
            if !daftar.isEmpty {
                Button("Notifikasi Belum Masuk?") { belumMasuk = true }.buttonStyle(.ketiga)
            }
            JudulBagian("Sudah Punya Catat Renzo Lama?")
            Text("Hapus dulu di app Shortcuts, baru tambah yang baru, pilih app bank lagi, dan nyalakan Automation. Kalau dua-duanya nyala, satu notifikasi diproses dua kali.")
                .gaya(.body, Warna.teksSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            JudulBagian("Cara Menyambungkan")
            LangkahShortcuts(adaDaftar: !daftar.isEmpty)
        } aksi: {
            if ditolak {
                Button("Buka Settings") { buka(URL(string: UIApplication.openSettingsURLString)!) }
                    .buttonStyle(.kedua)
            } else {
                Button("Selesai") { tutup() }.buttonStyle(.kedua)
            }
            Button("Tambah Shortcut") {
                Task {
                    await KabarDiketuk.mintaIzin()
                    await periksaIzin()
                    if !PasangShortcut.buka("Catat Renzo") { pesan = .shortcutGagal }
                }
            }
            .buttonStyle(.utama)
        }
        // Dibaca lagi saat app kembali aktif: `StatusSambungan` tidak observable, dan izin bisa diubah di Settings.
        .task(id: fase) {
            baca()
            await periksaIzin()
        }
        .onChange(of: daftar) { baca() }
        .navigationDestination(isPresented: $pilihApp) { HalamanAplikasi() }
        .navigationDestination(isPresented: $belumMasuk) { NotifikasiBelumMasuk() }
        .toast($pesan)
    }

    private func baca() {
        terakhir = Dictionary(
            uniqueKeysWithValues: aplikasi.berpocket.compactMap { app in
                StatusSambungan.terakhir(app: app).map { (app, $0) }
            })
    }

    private func periksaIzin() async {
        ditolak = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }
}

private struct PanduanBackTap: View {
    @Environment(\.dismiss) private var tutup
    @State private var pesan: PesanToast?

    var body: some View {
        HalamanIsian("Back Tap", kembali: { tutup() }) {
            LangkahBackTap()
        } aksi: {
            Button("Selesai") { tutup() }.buttonStyle(.kedua)
            Button("Tambah Shortcut") {
                if !PasangShortcut.buka("Baca Layar Renzo") { pesan = .shortcutGagal }
            }
            .buttonStyle(.utama)
        }
        .toast($pesan)
    }
}

private struct NotifikasiBelumMasuk: View {
    @Environment(\.dismiss) private var tutup
    @Environment(\.openURL) private var buka
    @State private var pesan: PesanToast?

    var body: some View {
        HalamanIsian("Notifikasi Belum Masuk?", kembali: { tutup() }) {
            JudulBagian("Nyalakan Automation")
            LangkahAutomation()
            Text("Sesudah itu tunggu notifikasi bank berikutnya.")
                .gaya(.body, Warna.teksSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } aksi: {
            Button("Buka Catat Renzo") {
                buka(.catatRenzo) { if !$0 { pesan = .catatRenzoGagal } }
            }
            .buttonStyle(.utama)
        }
        .toast($pesan)
    }
}

private struct HalamanAplikasi: View {
    @Environment(\.dismiss) private var tutup

    /// Di `UserDefaults`, tidak teramati: disalin ke sini supaya pilihannya ikut bergerak.
    @State private var popup = PopupKonfirmasi.menyala
    @State private var dilewati: [(app: String, pengenal: String)] = []
    @State private var diingat: [Ingatan] = []
    @Environment(\.modelContext) private var context
    @State private var pesan: PesanToast?
    @Environment(\.scenePhase) private var fase

    var body: some View {
        HalamanIsian("Aplikasi Notifikasi", kembali: { tutup() }) {
            // Hanya di More; pembukaan memakai `AplikasiLangsung` tanpa pilihan ini.
            VStack(alignment: .leading, spacing: Spasi.s8) {
                JudulBagian("Popup Konfirmasi")
                VStack(spacing: 0) {
                    // `PopupKonfirmasi.menyala` true: Tiap Transaksi.
                    ForEach([true, false], id: \.self) { tiap in
                        BarisRadio(tiap ? "Tiap Transaksi" : "Hanya Back Tap", terpilih: popup == tiap) {
                            (popup, PopupKonfirmasi.menyala) = (tiap, tiap)
                        }
                    }
                }
                .padding(.horizontal, Spasi.s16)
                .padding(.vertical, Spasi.s4)
                .permukaan(Warna.card, elevasi: .satu)
                Text(
                    popup
                        ? "Popup muncul tiap ada transaksi dari notifikasi bank atau e-wallet. Transaksi tercatat sesudah Konfirmasi."
                        : "Transaksi dari notifikasi menunggu di Perlu Dicek dan belum tercatat. Popup hanya muncul dari Back Tap atau screenshot yang dibagikan. Belum menyiapkan Back Tap? Siapkan di halaman Back Tap di More."
                )
                .gaya(.label, Warna.teksSecondary)
                .padding(.horizontal, Spasi.s12)
            }
            if !dilewati.isEmpty { tidakDicatat }
            AplikasiLangsung()
            if !diingat.isEmpty { yangDiingat }
        }
        .toast($pesan)
        // Kantong bisa dilewati dari popup iOS selagi layar ini terbuka.
        .onAppear(perform: baca)
        .onChange(of: fase) { if fase == .active { baca() } }
    }

    private func baca() {
        dilewati = PengenalPocket.daftarDilewati()
        diingat = (try? Kebiasaan.diingat(context)) ?? []
    }

    @ViewBuilder private var yangDiingat: some View {
        JudulBagian("Yang Diingat Renzo")
        KartuBaris {
            ForEach(diingat) { item in
                let keterangan = item.sendiri
                    ? "Nama kamu sendiri · Transfer"
                    : "\(item.masuk == true ? "Uang masuk" : "Uang keluar") · \(item.jenis.nama)"
                Tumpuk(jarak: Spasi.s12) {
                    VStack(alignment: .leading, spacing: Spasi.s2) {
                        Text(item.nama).gaya(.body)
                        Text(keterangan).gaya(.label, Warna.teksSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    Button {
                        do { try Kebiasaan.lupakan(item.id, context) } catch {
                            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
                        }
                        baca()
                    } label: {
                        Text("Hapus").gaya(.bodyMedium).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.kartu)
                    .padding(.trailing, Spasi.s4)
                    .accessibilityLabel("Hapus, \(item.nama), \(keterangan)")
                }
                .padding(Spasi.s12)
                if item != diingat.last { Garis() }
            }
        }
    }

    @ViewBuilder private var tidakDicatat: some View {
        JudulBagian("Tidak Dicatat")
        KartuBaris {
            ForEach(Array(dilewati.enumerated()), id: \.offset) { i, item in
                Tumpuk(jarak: Spasi.s12) {
                    VStack(alignment: .leading, spacing: Spasi.s2) {
                        Text(item.pengenal).gaya(.body)
                        Text(item.app).gaya(.label, Warna.teksSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    Button {
                        PengenalPocket.catatLagi(item.pengenal, app: item.app)
                        baca()
                        pesan = PesanToast("Transaksi berikutnya akan ditanyakan lagi")
                    } label: {
                        // Bukan `.ketiga`: gaya itu selebar wadahnya, dan teksnya harus sejajar tepi isi kartu.
                        Text("Catat Lagi").gaya(.bodyMedium).frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.kartu)
                    // Tepi kanan teksnya sejajar nama Pocket di daftar app di bawah (16, bukan 12).
                    .padding(.trailing, Spasi.s4)
                    .accessibilityLabel("Catat lagi, \(item.pengenal), \(item.app)")
                }
                .padding(Spasi.s12)
                if i < dilewati.count - 1 { Garis() }
            }
        }
    }
}

private struct PengaturanPengingat: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @Environment(\.openURL) private var buka
    @Environment(\.scenePhase) private var fase
    @Environment(\.billsBerubah) private var billsBerubah
    @Query(sort: \Bills.nama) private var semua: [Bills]
    /// Status Lunas dibaca `Hitung` lewat query sendiri; ini yang membuat layar digambar ulang.
    /// Tanpa `#Predicate`, seperti di `PocketSembunyi`: query bersaring di layar yang didorong membuat
    /// NavigationStack menggambar ulang tanpa henti, dan app membeku.
    @Query private var bayaran: [Transaksi]
    @Query private var pengaturan: [Pengaturan]
    @State private var ditolak = false
    @State private var pesan: PesanToast?
    let hariIni: Date

    var body: some View {
        let _ = bayaran.count
        let periode = Periode(tanggalMulai: pengaturan.first?.tanggalMulaiPeriode ?? 1, memuat: hariIni)
        let daftar = urutBills(semua.tagihan, periode: periode, hariIni: hariIni)
        HalamanIsian("Pengingat Bills", kembali: { tutup() }) {
            if ditolak {
                Banner("Notifikasi Belum Diizinkan", pesan: "Pengingat tidak bisa dikirim.", nada: .peringatan)
            }
            if daftar.isEmpty {
                EmptyState(
                    ikon: "bills", judul: "Belum Ada Bills",
                    isi: "Tambahkan tagihan rutin supaya diingatkan sehari sebelum jatuh tempo.")
            } else {
                KartuMenu {
                    ForEach(daftar, id: \.item.id) { b in
                        if !b.item.bills.terhapus {
                            let d = b.item
                            Toggle(isOn: Binding(get: { d.bills.pengingat }, set: { atur(d.bills, $0) })) {
                                HStack(spacing: Spasi.s12) {
                                    Ubin(ikon: d.bills.ikon, ukuran: .baris)
                                    VStack(alignment: .leading, spacing: Spasi.s2) {
                                        Text(d.bills.nama).gaya(.body).kataUtuh(d.bills.nama)
                                        // Tidak muat sebaris: nominalnya turun utuh, "Rp" tidak terpisah dari angkanya.
                                        ViewThatFits(in: .horizontal) {
                                            Text("\(Tanggal.tanpaHari(d.tempo)) · \(Rupiah.teks(d.bills.nominal))").lineLimit(1)
                                            VStack(alignment: .leading, spacing: 0) {
                                                Text(Tanggal.tanpaHari(d.tempo))
                                                Text(Rupiah.teks(d.bills.nominal)).nominalUtuh()
                                            }
                                            .fixedSize(horizontal: false, vertical: true)
                                        }
                                        .gaya(.label, Warna.teksSecondary)
                                    }
                                }
                            }
                            .tint(Warna.aksi)
                            .padding(.vertical, Spasi.s12)
                            .overlay(alignment: .bottom) {
                                if b.item.id != daftar.last?.item.id { Warna.pemisah.frame(height: 1) }
                            }
                        }
                    }
                }
                Text("Pengingat dikirim sehari sebelum jatuh tempo.")
                    .gaya(.label, Warna.teksSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } aksi: {
            if ditolak {
                Button("Buka Settings") { buka(URL(string: UIApplication.openSettingsURLString)!) }
                    .buttonStyle(.utama)
            }
        }
        // Diperiksa lagi sepulang dari Settings.
        .task(id: fase) {
            ditolak = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
        }
        .toast($pesan)
    }

    private func atur(_ bills: Bills, _ nyala: Bool) {
        bills.pengingat = nyala
        do {
            try context.save()
            billsBerubah()
        } catch {
            context.rollback()
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}

private struct PengaturanFaceID: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @Environment(\.autentikasi) private var autentikasi
    @Query private var pengaturan: [Pengaturan]
    @State private var menunggu = false
    @State private var pesan: PesanToast?

    var body: some View {
        HalamanIsian("Face ID", kembali: { tutup() }) {
            KartuBaris {
                BarisSakelar(
                    "Kunci dengan Face ID",
                    nyala: Binding(get: { pengaturan.first?.faceID == true }, set: { atur($0) }))
                Garis()
                BarisIsian("Cadangan", nilai: "Passcode iPhone", panah: false)
            }
        }
        .toast($pesan)
    }

    /// Menyalakan maupun mematikan sama-sama meminta Face ID; batal berarti sakelarnya tetap.
    private func atur(_ nyala: Bool) {
        guard !menunggu else { return }
        menunggu = true
        Task {
            defer { menunggu = false }
            switch await autentikasi() {
            case .batal: return
            // Tanpa passcode tidak ada yang bisa diminta: boleh dimatikan, tidak bisa dinyalakan.
            case .tanpaPasscode where nyala: return pesan = .tanpaPasscode
            default: break
            }
            do {
                try RenzoStore.pengaturan(context).faceID = nyala
                try context.save()
            } catch {
                context.rollback()
                pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
            }
        }
    }
}
