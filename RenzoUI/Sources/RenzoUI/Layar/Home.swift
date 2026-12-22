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
    @Query(filter: #Predicate<Pemberitahuan> { !$0.dibaca }) private var belumDibaca: [Pemberitahuan]
    @State private var tampilan = Tampilan.daily

    let hariIni: Date
    let buka: (PerluDicek) -> Void

    /// `buka`: baris Perlu dicek diketuk.
    public init(hariIni: Date = .now, buka: @escaping (PerluDicek) -> Void) {
        self.hariIni = hariIni
        self.buka = buka
    }

    public var body: some View {
        let periode = Periode(tanggalMulai: pengaturan.first?.tanggalMulaiPeriode ?? 1, memuat: hariIni)
        VStack(spacing: 0) {
            // Tujuan tombol di header dan pintasan dibuat di M2.
            HeaderLayar(sub: "Periode", judul: periode.label, ketukJudul: {}) {
                TombolIkon(ikon: "search20", label: "Cari") {}
                TombolIkon(ikon: "bell", label: "Notifikasi", titik: !belumDibaca.isEmpty) {}
            }
            ScrollView {
                LazyVStack(spacing: Spasi.s12) {
                    ringkasan(periode)
                    pintasan
                    SegmentedControl(Tampilan.allCases, terpilih: $tampilan)
                    if tampilan == .daily { daily(periode) }
                }
                .padding(.horizontal, Spasi.s16)
                .padding(.top, Spasi.s12)
                .padding(.bottom, Spasi.s24)
            }
        }
        .background(Warna.page)
    }

    private func ringkasan(_ periode: Periode) -> some View {
        let total = Hitung.total(transaksi, di: periode)
        return KartuRingkasan(
            total: Rupiah.teks(total.total), pemasukan: Rupiah.teks(total.pemasukan),
            pengeluaran: Rupiah.teks(total.pengeluaran))
    }

    private var pintasan: some View {
        HStack(alignment: .top, spacing: 0) {
            TilePintasan(ikon: "bills", label: "Bills") {}
            Spacer(minLength: 0)
            TilePintasan(ikon: "subs", label: "Subs") {}
            Spacer(minLength: 0)
            TilePintasan(ikon: "budget", label: "Budget") {}
            Spacer(minLength: 0)
            TilePintasan(ikon: "kategori", label: "Kategori") {}
            Spacer(minLength: 0)
            TilePintasan(ikon: "warning", label: "Cek", jumlah: perluDicek.count) {}
        }
    }

    @ViewBuilder private func daily(_ periode: Periode) -> some View {
        let riwayat = RiwayatHari.susun(transaksi, perluDicek, di: periode)
        if riwayat.isEmpty {
            EmptyState(
                ikon: "receipt", judul: "Belum ada transaksi", isi: "Transaksi Periode ini akan muncul di sini.")
        }
        ForEach(riwayat) { hari in
            VStack(spacing: 0) {
                HeaderHari(
                    hari: Tanggal.hari(hari.id),
                    masuk: hari.masuk == 0 ? nil : JenisTransaksi.pemasukan.teks(hari.masuk),
                    keluar: hari.keluar == 0 ? nil : JenisTransaksi.pengeluaran.teks(hari.keluar))
                ForEach(hari.baris) { item in
                    let terakhir = item.id == hari.baris.last?.id
                    switch item {
                    case .transaksi(let t): baris(t, pemisah: !terakhir)
                    case .perluDicek(let p):
                        Button { buka(p) } label: { baris(p, pemisah: !terakhir) }.buttonStyle(.plain)
                    }
                }
            }
            .permukaan(Warna.card, elevasi: .satu)
        }
    }

    private func baris(_ t: Transaksi, pemisah: Bool) -> some View {
        let golongan: String? = switch t.jenis {
        case .pengeluaran: t.kategori?.nama
        case .pemasukan: "Pemasukan"
        case .transfer: "Transfer"
        case .penyesuaian: "Penyesuaian"
        case .refund: "Refund"
        }
        let pocket = t.jenis == .transfer ? nil : t.pocket?.nama
        return BarisTransaksi(
            ikon: t.kategori?.ikon ?? "katLainnya", judul: t.judul,
            subjudul: [golongan, pocket, Tanggal.jam(t.tanggal)].compactMap(\.self).joined(separator: " · "),
            nominal: t.jenis.teks(t.nominal), warna: t.jenis.warna, pemisah: pemisah)
    }

    private func baris(_ p: PerluDicek, pemisah: Bool) -> some View {
        let sumber = switch p.sumber {
        case .notifikasi: "Notifikasi"
        case .screenshot: "Dari screenshot"
        case .struk: "Dari struk"
        case .manual: "Manual"
        }
        return BarisTransaksi(
            ikon: p.kategori?.ikon ?? "katLainnya", judul: p.judul,
            subjudul: "\(sumber) · \(Tanggal.jam(p.tanggal))",
            nominal: p.nominal.map(Rupiah.teks) ?? "Rp –", warna: Warna.teksSecondary,
            perluDicek: true, pemisah: pemisah)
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
