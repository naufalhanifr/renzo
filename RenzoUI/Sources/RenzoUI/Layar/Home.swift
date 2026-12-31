import RenzoCore
import SwiftData
import SwiftUI

public struct Home: View {
    enum Tampilan: String, CaseIterable { case daily = "Daily", monthly = "Monthly", calendar = "Calendar" }

    // shortcut: semua Transaksi dimuat sekaligus, karena Refund bisa bertanggal di luar Periode.
    // Batasi per Periode bila Home terasa lambat (kira-kira di atas 10.000 Transaksi).
    @Query private var transaksi: [Transaksi]
    @Query private var perluDicek: [PerluDicek]
    @Query private var pengaturan: [Pengaturan]
    @Query private var pocket: [Pocket]
    @Query private var bagian: [BagianSplit]
    @State private var split = false
    @State private var tampilan = Tampilan.daily
    @State private var kategori = false
    @State private var budget = false
    @State private var cek = false
    @State private var bills = false
    @State private var cari = false
    @State private var pilihPeriode = false
    /// Awal Periode yang dipilih; `nil` berarti Periode berjalan.
    @State private var dipilih: Date?
    @State private var gulir = ScrollPosition()
    @State private var diketuk: Date?
    @State private var dilihat: Transaksi?
    @State private var buatPocket = false
    @State private var sambungkan = false
    @State private var pesan: PesanToast?
    @AppStorage(MulaiDiSini.kunci) private var mulaiSelesai = false

    @State private var arah: CGFloat = 0
    @Environment(\.menungguKunci) private var menungguKunci
    @Environment(\.ketukanTab) private var ketukanTab
    @Environment(\.accessibilityReduceMotion) private var diam
    let hariIni: Date
    let buka: (PerluDicek) -> Void
    /// Diisi Stats: tampilkan Calendar di tanggal ini.
    @Binding var tanggalKalender: Date?

    /// `buka`: baris Perlu dicek diketuk.
    public init(
        hariIni: Date = .now, tanggalKalender: Binding<Date?> = .constant(nil),
        buka: @escaping (PerluDicek) -> Void
    ) {
        self.hariIni = hariIni
        _tanggalKalender = tanggalKalender
        self.buka = buka
    }

    public var body: some View {
        let tanggalMulai = pengaturan.first?.tanggalMulaiPeriode ?? 1
        let periode = Periode(tanggalMulai: tanggalMulai, memuat: dipilih ?? hariIni)
        let semuaPeriode = Periode.daftar(transaksi, tanggalMulai: tanggalMulai, hariIni: hariIni)
        let belumLunas = SplitBill.daftar(transaksi, bagian).filter { !$0.lunas }
        VStack(spacing: 0) {
            HeaderLayar(sub: "Periode", judul: periode.label, terbuka: pilihPeriode, ketukJudul: { pilihPeriode = true }) {
                TombolIkon(ikon: "search20", label: "Cari") { cari = true }
                TombolNotifikasi()
            }
            ScrollView {
                LazyVStack(spacing: Spasi.s12) {
                    ringkasan(periode).masuk(0, sudah: Gerak.homeSudahMasuk)
                    pintasan(split: belumLunas.count)
                    if !mulaiSelesai {
                        MulaiDiSini(
                            adaPocket: pocket.contains { !$0.dihapus }, adaNotifikasi: transaksi.contains { $0.sumber == .notifikasi },
                            buatPocket: { buatPocket = true }, sambungkan: { sambungkan = true },
                            hilangkan: {
                                mulaiSelesai = true
                                pesan = PesanToast(
                                    "Mulai di Sini dihilangkan", nada: .info,
                                    aksi: AksiToast("Undo") {
                                        mulaiSelesai = false
                                        pesan = nil
                                    })
                            })
                    }
                    SegmentedControl(Tampilan.allCases, terpilih: $tampilan.berarah($arah))
                    switch tampilan {
                    case .daily: daily(periode)
                    case .monthly:
                        if transaksi.isEmpty {
                            kosong
                        } else {
                            RiwayatBulanan(transaksi: transaksi, daftar: semuaPeriode) {
                                dipilih = $0.mulai
                                tampilan = .daily
                            }
                            .transition(.geser(arah))
                        }
                    case .calendar:
                        RiwayatKalender(
                            periode: periode, riwayat: RiwayatHari.susun(transaksi, perluDicek, di: periode),
                            hariIni: hariIni, buka: buka
                        , lihat: { dilihat = $0 }, diketuk: $diketuk)
                        .transition(.geser(arah))
                    }
                }
                .padding(.horizontal, Spasi.s16)
                .padding(.top, Spasi.s12)
                .padding(.bottom, Spasi.s24)
                // Hanya saat ada yang ditambah, dikonfirmasi, atau dihapus, bukan saat ganti Periode.
                .animation(diam ? nil : Gerak.pindah, value: [transaksi.count, perluDicek.count])
            }
            .scrollPosition($gulir)
            // Posisi gulir lama bisa melewati ujung isi Periode baru, lalu layarnya berhenti setengah kosong.
            .onChange(of: dipilih) { gulir.scrollTo(edge: .top) }
            .onChange(of: ketukanTab) { gulir.scrollTo(edge: .top) }
            .geserTab()
        }
        .background(Warna.page)
        .environment(
            \.lencanaSplit,
            Dictionary(uniqueKeysWithValues: belumLunas.map {
                ($0.id, ("\($0.sudahBayar)/\($0.perluBayar) bayar", "\($0.sudahBayar) dari \($0.perluBayar) sudah bayar"))
            })
        )
        // Gerak masuk hanya sekali per proses: sesudah ini kartu baru langsung tampil.
        .task(id: menungguKunci) {
            guard !menungguKunci else { return }
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { Gerak.homeSudahMasuk = true }
        }
        .onChange(of: hariIni) { lama, _ in
            // Periode berjalan yang dipilih lewat ketukan ikut pindah, sama seperti yang belum dipilih.
            if let d = dipilih, Periode(tanggalMulai: tanggalMulai, memuat: d).memuat(lama) { dipilih = nil }
        }
        .onChange(of: tanggalKalender, initial: true) {
            guard let tanggal = tanggalKalender else { return }
            (tampilan, dipilih, diketuk) = (.calendar, tanggal, tanggal)
            tanggalKalender = nil
        }
        .navigationDestination(isPresented: $kategori) { DaftarKategori() }
        .navigationDestination(isPresented: $budget) { LayarBudget(hariIni: hariIni) }
        .navigationDestination(isPresented: $split) { LayarSplit() }
        .navigationDestination(isPresented: $cek) { DaftarPerluDicek() }
        .navigationDestination(isPresented: $cari) { Cari() }
        .navigationDestination(isPresented: $bills) { DaftarBills(hariIni: hariIni) }
        .bottomSheet(tampil: $pilihPeriode) {
            LembarPeriode(daftar: semuaPeriode, terpilih: periode) {
                dipilih = $0.mulai
                pilihPeriode = false
            }
        }
        .navigationDestination(isPresented: $buatPocket) { TambahPocket() }
        .navigationDestination(isPresented: $sambungkan) { PanduanShortcuts() }
        .detailTransaksi($dilihat)
        .toast($pesan)
    }

    private func ringkasan(_ periode: Periode) -> some View {
        let total = Hitung.total(transaksi, di: periode)
        let sembunyi = pengaturan.first?.saldoDisembunyikan ?? false
        return KartuRingkasan(
            total: sembunyi ? "Rp ••••••" : Rupiah.teks(Hitung.saldoTotal(pocket)), pemasukan: Rupiah.teks(total.pemasukan),
            pengeluaran: Rupiah.teks(total.pengeluaran))
    }

    private func pintasan(split jumlah: Int) -> some View {
        HStack(alignment: .top, spacing: 0) {
            TilePintasan(ikon: "bills", label: "Jadwal") { bills = true }
            Spacer(minLength: 0)
            TilePintasan(ikon: "budget", label: "Budget") { budget = true }
            Spacer(minLength: 0)
            TilePintasan(ikon: "kategori", label: "Kategori") { kategori = true }
            Spacer(minLength: 0)
            TilePintasan(ikon: "kat-users", label: "Split Bill", jumlah: jumlah) { split = true }
            Spacer(minLength: 0)
            TilePintasan(ikon: "warning", label: "Cek", jumlah: Pencatat.tampil(perluDicek).count) { cek = true }
        }
    }

    private var kosong: some View {
        EmptyState(ikon: "receipt", judul: "Belum Ada Transaksi", isi: "Transaksi Periode ini akan muncul di sini.")
    }

    @ViewBuilder private func daily(_ periode: Periode) -> some View {
        let riwayat = RiwayatHari.susun(transaksi, perluDicek, di: periode)
        if riwayat.isEmpty { kosong }
        ForEach(Array(riwayat.enumerated()), id: \.element.id) { i, hari in
            KartuHari(hari: hari, buka: buka) { dilihat = $0 }
                .masuk(min(i + 1, 3), sudah: Gerak.homeSudahMasuk)
                .transition(.asymmetric(insertion: .geser(arah), removal: .opacity))
        }
    }
}

#if DEBUG
#Preview("Daily") { pratinjauHome(contoh: true) }
#Preview("Kosong") { pratinjauHome(contoh: false) }

@MainActor private func pratinjauHome(contoh: Bool) -> some View {
    let wadah = try! RenzoStore.container(inMemory: true)
    if contoh { try! ContohData.isi(wadah.mainContext) }
    return Home(hariIni: ContohData.hariIni) { _ in }.modelContainer(wadah)
}
#endif
