import RenzoCore
import SwiftData
import SwiftUI

/// Mencatat Pengeluaran, Pemasukan, atau Transfer dengan tangan.
struct CatatManual: View, @MainActor Equatable {
    /// Closure `tersimpan` tidak bisa dibandingkan; tanpa ini, membukanya dari layar turunan membuat
    /// NavigationStack menggambar ulang tanpa henti.
    static func == (a: Self, b: Self) -> Bool {
        a.milik === b.milik && a.transferDari === b.transferDari && a.dariGambar == b.dariGambar
    }

    private enum Jenis: String, CaseIterable {
        case pengeluaran = "Pengeluaran", pemasukan = "Pemasukan", transfer = "Transfer"
        var transaksi: JenisTransaksi {
            self == .pengeluaran ? .pengeluaran : self == .pemasukan ? .pemasukan : .transfer
        }
    }

    private enum Lembar: Identifiable {
        case pocket, tujuan, kategori, subKategori, tanggal
        var id: Self { self }
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @Query(filter: #Predicate<Pocket> { !$0.disembunyikan && !$0.dihapus }, sort: \Pocket.urutan) private var semuaPocket: [Pocket]
    @State private var jenis = Jenis.pengeluaran
    @State private var nominal: Int?
    @State private var pocket: Pocket?
    @State private var tujuan: Pocket?
    @State private var kategori: Kategori?
    @State private var judul = ""
    /// `nil` selama tidak diganti: yang disimpan jam saat tombol diketuk.
    @State private var tanggalDipilih: Date?
    @Environment(\.hariIni) private var hariIni
    @Environment(\.dynamicTypeSize) private var ukuranHuruf
    // `hariIni` ikut dibaca supaya baris Tanggal digambar ulang saat hari berganti.
    private var tanggal: Date { tanggalDipilih ?? max(hariIni, Jam.sekarang()) }
    @State private var lembar: Lembar?
    @State private var galat: String?
    @State private var pesan: PesanToast?
    /// Diisi bila dibuka dari satu Pocket: hanya Transfer, dengan Pocket itu sebagai asal.
    var transferDari: Pocket?
    /// Diisi untuk "Edit transaksi".
    var milik: Transaksi?
    /// Diisi dari gambar yang nominalnya tidak terbaca.
    var dariGambar = false
    /// Nominal baru Transaksi ber-split: bagiannya diatur dulu, lalu semuanya disimpan bersamaan.
    @State private var totalBaru: Int?
    @State private var terbagi = false
    let tersimpan: (PesanToast) -> Void

    init(ubah t: Transaksi, tersimpan: @escaping (PesanToast) -> Void) {
        milik = t
        self.tersimpan = tersimpan
        _jenis = State(
            initialValue: t.jenis == .pemasukan ? .pemasukan : t.jenis == .transfer ? .transfer : .pengeluaran)
        _nominal = State(initialValue: t.nominal)
        _pocket = State(initialValue: t.pocket)
        _tujuan = State(initialValue: t.pocketTujuan)
        _kategori = State(initialValue: t.kategori)
        _judul = State(initialValue: t.judul)
        _tanggalDipilih = State(initialValue: t.tanggal)
    }

    init(transferDari: Pocket? = nil, tersimpan: @escaping (PesanToast) -> Void) {
        self.transferDari = transferDari
        self.tersimpan = tersimpan
        _pocket = State(initialValue: transferDari)
        if transferDari != nil { _jenis = State(initialValue: .transfer) }
    }

    /// `isi`: hasil baca gambar yang nominalnya tidak terbaca.
    init(isi: IsiManual?, tersimpan: @escaping (PesanToast) -> Void) {
        self.init(tersimpan: tersimpan)
        guard let isi else { return }
        dariGambar = true
        _jenis = State(
            initialValue: isi.jenis == .pemasukan ? .pemasukan : isi.jenis == .transfer ? .transfer : .pengeluaran)
        _pocket = State(initialValue: isi.pocket)
        _kategori = State(initialValue: isi.kategori)
        _judul = State(initialValue: isi.judul)
        _tanggalDipilih = State(initialValue: isi.tanggal)
    }

    var body: some View { SelamaAda(data: milik) { formulir } }

    private var formulir: some View {
        VStack(spacing: 0) {
            HeaderHalaman(milik != nil ? "Edit Transaksi" : transferDari == nil ? "Catat Manual" : "Transfer", kembali: { tutup() }) { EmptyView() }
            ScrollView {
                VStack(spacing: Spasi.s12) {
                    if dariGambar {
                        Banner(
                            "Nominal Tidak Terbaca", pesan: "Isian lain sudah diisi. Tambahkan nominalnya.",
                            nada: .peringatan)
                    }
                    // Pengeluaran yang sudah di-Refund tidak boleh berganti jenis.
                    if transferDari == nil && milik?.refund.isEmpty != false { SegmentedControl(Jenis.allCases, terpilih: $jenis) }
                    if !ukuranHuruf.isAccessibilitySize { NominalBesar(nilai: nominal, galat: galat) }
                    KartuBaris { isian }
                    if transferDari != nil {
                        Text("Transfer tidak dihitung sebagai Pengeluaran atau Pemasukan.")
                            .gaya(.body, Warna.teksSecondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, Spasi.s16)
                .padding(.vertical, Spasi.s12)
            }
            .scrollBounceBehavior(.basedOnSize)
            // Isi yang digulir tidak boleh menimpa status bar.
            .clipped()
            .ikutKetikan()
            // Huruf sangat besar: di dalam gulir nominalnya tertutup keypad. Yang sedang diketik harus terlihat.
            if ukuranHuruf.isAccessibilitySize {
                NominalBesar(nilai: nominal, galat: galat)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .padding(.horizontal, Spasi.s16)
            }
            Keypad(nilai: $nominal)
                .padding(.horizontal, Spasi.s16)
                .padding(.bottom, Spasi.s12)
            AreaBawah { Button("Simpan", action: simpan).buttonStyle(.utama).tunggu(kurang) }
        }
        // Bila tidak muat (huruf sangat besar di layar pendek), yang lewat batas bagian bawah, bukan judul ke atas.
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        .sampaiDasar()
        .background(Warna.page)
        // Keyboard untuk Judul cukup menutupi keypad; keduanya tidak perlu bertumpuk.
        .ignoresSafeArea(.keyboard)
        .onAppear {
            if terbagi { return beres() }
            isiAwal()
        }
        .navigationDestination(item: $totalBaru) { total in
            if let milik {
                EditorSplit(transaksi: milik, total: total, sebelum: { terapkan(milik, nominal: nil) }) {
                    terbagi = true
                    totalBaru = nil
                }
                .equatable()
            }
        }
        .onChange(of: nominal) { galat = nil }
        .onChange(of: galat) { if galat != nil { Getar.galat() } }
        .onChange(of: jenis) {
            kategori = nil
            // Judul otomatis Transfer tidak dipakai untuk jenis lain.
            if let milik, milik.jenis == .transfer, judul == milik.judul { judul = "" }
        }
        .lembar(item: $lembar) { isiLembar($0) }
        .toast($pesan)
    }

    private var kurang: String? {
        if (nominal ?? 0) == 0 { return "Isi Nominal dulu." }
        if pocket == nil || jenis == .transfer && tujuan == nil { return "Pilih Pocket dulu." }
        return jenis != .transfer && kategori == nil ? "Pilih Kategori dulu." : nil
    }

    @ViewBuilder private var isian: some View {
        if jenis == .transfer {
            baris("Dari", pocket?.namaTampil ?? "Pilih Pocket", .pocket, kosong: pocket == nil)
            baris("Ke", tujuan?.namaTampil ?? "Pilih Pocket", .tujuan, kosong: tujuan == nil)
        } else {
            BarisTeks("Nama", contoh: "Otomatis bila kosong", teks: $judul, pemisah: true)
            baris("Pocket", pocket?.namaTampil ?? "Pilih Pocket", .pocket, kosong: pocket == nil)
            BarisKategori(kategori: kategori) { lembar = $0 ? .subKategori : .kategori }
        }
        baris("Tanggal", Tanggal.lengkap(tanggal), .tanggal, pemisah: false)
    }

    private func baris(_ label: String, _ nilai: String, _ buka: Lembar, pemisah: Bool = true, kosong: Bool = false) -> some View {
        Button { lembar = buka } label: { BarisIsian(label, nilai: nilai, pemisah: pemisah, kosong: kosong) }
            .buttonStyle(.baris)
    }

    @ViewBuilder private func isiLembar(_ lembarnya: Lembar) -> some View {
        switch lembarnya {
        case .pocket:
            LembarPocket(terpilih: pocket) {
                pocket = $0
                if tujuan === $0 { tujuan = nil }
                lembar = nil
            }
        case .tujuan:
            LembarPocket(terpilih: tujuan, kecuali: pocket) { tujuan = $0; lembar = nil }
        case .kategori, .subKategori:
            LembarKategori(
                jenis: jenis == .pemasukan ? .pemasukan : .pengeluaran, terpilih: kategori,
                induk: lembarnya == .subKategori ? kategori?.utama : nil
            ) {
                kategori = $0
                lembar = nil
            }
        case .tanggal:
            LembarTanggal(tanggal) { tanggalDipilih = $0; lembar = nil }
        }
    }

    private func isiAwal() {
        guard pocket == nil else { return }
        let terakhir = (try? RenzoStore.pengaturan(context))?.pocketTerakhir
        pocket = semuaPocket.first { $0.id == terakhir } ?? semuaPocket.first
    }

    private func simpan() {
        // Ketukan yang sudah jalan saat popup menghapusnya: tidak menulis ke catatan yang hilang.
        if milik?.terhapus == true { return }
        guard let nominal, nominal > 0 else {
            galat = "Isi nominal dulu."
            return
        }
        // Isian yang belum dipilih langsung dibuka pemilihnya.
        guard let pocket else { return lembar = .pocket }
        if jenis == .transfer, tujuan == nil { return lembar = .tujuan }
        if jenis != .transfer, kategori == nil { return lembar = .kategori }

        if let milik {
            do {
                try Pencatat.periksaUbah(milik, jenis: jenis.transaksi, nominal: nominal)
            } catch GalatCatat.splitBelumCocok {
                totalBaru = nominal
                return
            } catch GalatCatat.adaSplit {
                galat = "Hapus Split Bill dulu."
                return
            } catch {
                galat =
                    jenis.transaksi == .pengeluaran
                    ? "Minimal \(Rupiah.teks(Pencatat.totalRefund(milik))) karena sudah ada \(SplitBill.punyaSplit(milik) ? "uang yang kembali" : "Refund").".rpUtuh
                    : "Jenis tidak bisa diubah karena sudah ada Refund."
                return
            }
            terapkan(milik, nominal: nominal)
        } else {
            let isi = isianJadi(pocket)
            context.insert(
                Transaksi(
                    jenis: jenis.transaksi, nominal: nominal, judul: isi.judul, tanggal: isi.tanggal, pocket: pocket,
                    pocketTujuan: isi.ke, kategori: isi.golongan))
            (try? RenzoStore.pengaturan(context))?.pocketTerakhir = pocket.id
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
            return
        }
        beres()
    }

    private func beres() {
        terbagi = false
        tersimpan(PesanToast(jenis == .transfer && milik == nil ? "Transfer tersimpan" : "Transaksi tersimpan"))
        tutup()
    }

    private func isianJadi(_ pocket: Pocket) -> (judul: String, tanggal: Date, ke: Pocket?, golongan: Kategori?) {
        let ketik = JudulOtomatis.ketikan(judul.trimmingCharacters(in: .whitespacesAndNewlines), lama: milik?.judul)
        let judulAkhir =
            switch jenis {
            case .transfer: "\(pocket.nama) ke \(tujuan?.nama ?? "")"
            case .pemasukan: ketik.isEmpty ? "Pemasukan" : ketik
            case .pengeluaran: ketik.isEmpty ? JudulOtomatis.rapikan("Bayar \(kategori?.namaTampil ?? "")") : ketik
            }
        let tanggal = Pencatat.tanggalSah(self.tanggal)
        let ke = jenis == .transfer ? tujuan : nil
        let golongan = jenis == .transfer ? nil : kategori
        return (judulAkhir, tanggal, ke, golongan)
    }

    /// Menulis isian ke Transaksi yang diedit, belum disimpan. `nominal`: `nil` bila disimpan lewat Split Bill.
    private func terapkan(_ milik: Transaksi, nominal: Int?) {
        guard let pocket else { return }
        let isi = isianJadi(pocket)
        milik.jenis = jenis.transaksi
        if let nominal { milik.nominal = nominal }
        milik.judul = isi.judul
        milik.tanggal = isi.tanggal
        milik.pocket = pocket
        milik.pocketTujuan = isi.ke
        milik.kategori = isi.golongan
        for refund in milik.refund { refund.kategori = isi.golongan }
        Pencatat.samakanPenyeimbang(milik)
    }
}
