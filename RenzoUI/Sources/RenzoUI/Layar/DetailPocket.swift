import RenzoCore
import SwiftData
import SwiftUI

/// Saldo, ringkasan Periode, app notifikasi, dan riwayat satu Pocket.
struct DetailPocket: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @Query private var semua: [Transaksi]
    @Query private var pengaturan: [Pengaturan]
    @State private var transfer = false
    @State private var pilihApp = false
    @State private var sesuaikan = false
    @State private var edit = false
    @State private var dialog: CaraBuang?
    @State private var dilihat: Transaksi?
    @State private var pesan: PesanToast?
    @State private var notifikasi: Date?
    @State private var pengenal: [Pengenal] = []
    @State private var lupakan: Pengenal?
    @Environment(\.scenePhase) private var fase
    @Environment(\.hariIni) private var hariIni
    let pocket: Pocket
    /// Disembunyikan atau dihapus dilakukan setelah layar ini tertutup.
    let buang: (CaraBuang) -> Void

    var body: some View {
        SelamaAda(data: pocket) { rincian }
    }

    @ViewBuilder private var rincian: some View {
        let periode = Periode(tanggalMulai: pengaturan.first?.tanggalMulaiPeriode ?? 1, memuat: hariIni)
        let sembunyi = pengaturan.first?.saldoDisembunyikan ?? false
        let milik = semua.filter { $0.pocket === pocket || $0.pocketTujuan === pocket }
        let riwayat = RiwayatHari.susun(milik, [], di: periode)
        HalamanIsian(pocket.nama, kembali: { tutup() }) {
            KartuRingkasan(
                label: "\(pocket.nama) · \(pocket.jenis.label)",
                nilai: sembunyi ? "Rp ••••••" : Rupiah.teks(Hitung.saldo(pocket)), keterangan: "Saldo saat ini")
            BarisTombol {
                Button("Transfer") { transfer = true }.buttonStyle(.kedua)
                Button("Sesuaikan saldo") { sesuaikan = true }.buttonStyle(.kedua)
            }
            if !milik.isEmpty { ringkasan(periode) }
            if pocket.jenis != .tunai {
                KartuBaris {
                    Button { pilihApp = true } label: {
                        BarisIsian(
                            "Aplikasi Notifikasi",
                            nilai: pocket.aplikasi.isEmpty ? "Pilih app" : "\(pocket.aplikasi.count) terhubung",
                            pemisah: !pocket.aplikasi.isEmpty, kosong: pocket.aplikasi.isEmpty)
                    }
                    .buttonStyle(.baris)
                    if !pocket.aplikasi.isEmpty {
                        BarisIsian("Notifikasi Terakhir", nilai: tulisanNotifikasi, panah: false)
                    }
                }
            }
            if !pengenal.isEmpty { dikenali }
            if !pocket.disembunyikan {
                Button("Sembunyikan Pocket") { dialog = .sembunyikan }.buttonStyle(.kedua)
            }
            if !milik.isEmpty { JudulBagian("Riwayat Pocket Ini") }
            if !milik.isEmpty, riwayat.isEmpty {
                EmptyState(
                    ikon: "receipt", judul: "Belum Ada Transaksi", isi: "Transaksi Periode ini akan muncul di sini.")
            }
            ForEach(riwayat) { KartuHari(hari: $0) { dilihat = $0 } }
        } kanan: {
            TombolIkon(ikon: "edit", label: "Edit Pocket") { edit = true }
            TombolIkon(ikon: "trash", label: "Hapus Pocket") { dialog = .hapus }
        }
        .lapisan(dialog != nil) {
            if let cara = dialog {
                DialogBuang(pocket: pocket, cara: cara, batal: { dialog = nil }) { buang(cara) }
            }
        }
        .lapisan(lupakan != nil) {
            if let item = lupakan {
                Dialog(
                    "Hapus \(item.teks)?", isi: "Notifikasi berikutnya yang menyebutnya akan menanyakan Pocket lagi.",
                    bahaya: true
                ) {
                    Button("Batal") { lupakan = nil }.buttonStyle(.kedua)
                    Button("Hapus") {
                        Getar.hapus()
                        PengenalPocket.hapus(item.teks, app: item.app, pocket)
                        // Daftarnya tidak observable: dibaca lagi sesudah Undo.
                        pesan = toastHapus("Pengenal Pocket dihapus", context, tampil: {
                            pesan = $0
                            bacaPengenal()
                        })
                        lupakan = nil
                        bacaPengenal()
                    }.buttonStyle(.utama)
                }
            }
        }
        .detailTransaksi($dilihat)
        .navigationDestination(isPresented: $edit) { TambahPocket(ubah: pocket) {} }
        .navigationDestination(isPresented: $sesuaikan) { SesuaikanSaldo(pocket) { pesan = $0 } }
        .navigationDestination(isPresented: $transfer) { CatatManual(transferDari: pocket) { pesan = $0 } }
        .navigationDestination(isPresented: $pilihApp) {
            PilihAplikasi(awal: Set(pocket.aplikasi.map(\.app)), milik: pocket) { pilihan in
                do { try KelolaPocket.aturAplikasi(pilihan, untuk: pocket, context) } catch {
                    pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
                }
            }
        }
        .toast($pesan)
        // `StatusSambungan` tidak observable: dibaca lagi saat app kembali aktif dan saat app-nya diganti.
        .task(id: fase) {
            bacaNotifikasi()
            bacaPengenal()
        }
        .onChange(of: pocket.aplikasi.map(\.app)) { bacaNotifikasi() }
    }

    /// Waktunya per app, jadi yang terbaru dari semua app Pocket ini.
    private var tulisanNotifikasi: String {
        guard let notifikasi else { return tulisanSambungan(nil, hariIni: .now).status }
        let waktu = waktuNotifikasi(notifikasi, hariIni: .now)
        return waktu.prefix(1).uppercased() + waktu.dropFirst()
    }

    private func bacaNotifikasi() {
        notifikasi = pocket.aplikasi.compactMap { StatusSambungan.terakhir(app: $0.app) }.max()
    }

    private struct Pengenal: Equatable {
        let app, teks: String
    }

    /// Disimpan di `UserDefaults`, jadi dibaca ulang sendiri.
    private func bacaPengenal() {
        pengenal = PengenalPocket.daftar(pocket).map { Pengenal(app: $0.app, teks: $0.pengenal) }
    }

    private var dikenali: some View {
        VStack(spacing: 0) {
            Text("Dikenali dari Notifikasi").gaya(.bodyMedium).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            ForEach(Array(pengenal.enumerated()), id: \.offset) { i, item in
                HStack(spacing: Spasi.s12) {
                    Tumpuk {
                        Text(item.teks).gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
                        Text(item.teks.hasPrefix("••") ? "4 angka terakhir" : "Nama kantong").gaya(.body, Warna.teksSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    Button { lupakan = item } label: {
                        Image(ikon: "trash").foregroundStyle(Warna.ikonSecondary)
                            .frame(width: 44, height: 44, alignment: .trailing)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hapus \(item.teks)")
                }
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) { if i < pengenal.count - 1 { Warna.pemisah.frame(height: 1) } }
            }
        }
        .padding(.horizontal, Spasi.s12)
        .padding(.vertical, Spasi.s8)
        .permukaan(Warna.card, elevasi: .satu)
    }

    private func ringkasan(_ periode: Periode) -> some View {
        // Refund milik Pengeluaran Pocket ini ikut dihitung walaupun masuk ke Pocket lain.
        let total = Hitung.total(semua.filter { ($0.refundDari?.pocket ?? $0.pocket) === pocket }, di: periode)
        let bagian = porsi(periode)
        let jumlah = bagian.reduce(0) { $0 + $1.nilai }
        return VStack(spacing: 0) {
            JudulBagian("Ringkasan Pocket Ini", keterangan: (Calendar.renzo.isDate(periode.mulai, equalTo: periode.selesai, toGranularity: .month)
                    ? "\(Calendar.renzo.component(.day, from: periode.mulai))" : Tanggal.pendek(periode.mulai))
                    + " – " + Tanggal.pendek(periode.selesai))
            baris("Pemasukan", Rupiah.teks(total.pemasukan), Warna.pemasukan)
            baris("Pengeluaran", Rupiah.teks(total.pengeluaran), Warna.pengeluaran)
            baris("Total", (total.total > 0 ? "+" : "") + Rupiah.teks(total.total), Warna.teksPrimary, garis: !bagian.isEmpty)
            if !bagian.isEmpty {
                GeometryReader { ruang in
                    HStack(spacing: 0) {
                        ForEach(Array(bagian.enumerated()), id: \.element.nama) { i, b in
                            warnaPorsi(i).frame(width: ruang.size.width * CGFloat(b.nilai) / CGFloat(jumlah))
                        }
                    }
                }
                .frame(height: 8)
                .clipShape(.capsule)
                .accessibilityHidden(true)
                ForEach(Array(bagian.enumerated()), id: \.element.nama) { i, b in
                    HStack(spacing: Spasi.s8) {
                        Circle().fill(warnaPorsi(i)).frame(width: 8, height: 8).accessibilityHidden(true)
                        Tumpuk {
                            Text(b.nama).gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
                            HStack(spacing: Spasi.s8) {
                                Text(Rupiah.teks(b.nilai)).gaya(.body).nominalUtuh()
                                Text("\(Int((Double(b.nilai) / Double(jumlah) * 100).rounded()))%")
                                    .gaya(.label, Warna.teksSecondary).frame(minWidth: 32, alignment: .trailing)
                            }
                        }
                    }
                    .padding(.vertical, Spasi.s12)
                    .overlay(alignment: .bottom) { if i < bagian.count - 1 { Warna.pemisah.frame(height: 1) } }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(.horizontal, Spasi.s12)
        .padding(.vertical, Spasi.s8)
        .permukaan(Warna.card, elevasi: .satu)
    }

    private func baris(_ label: String, _ nilai: String, _ warna: Color, garis: Bool = true) -> some View {
        Tumpuk {
            Text(label).gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
            Text(nilai).gaya(.body, warna).nominalUtuh()
        }
        .padding(.vertical, Spasi.s12)
        .overlay(alignment: .bottom) { if garis { Warna.pemisah.frame(height: 1) } }
        .accessibilityElement(children: .combine)
    }

    /// Pengeluaran per Kategori Periode ini, sudah dikurangi Refund. Empat terbesar, sisanya "Lainnya".
    private func porsi(_ periode: Periode) -> [(nama: String, nilai: Int)] {
        var per: [String: Int] = [:]
        for t in semua where t.jenis == .pengeluaran && t.pocket === pocket && periode.memuat(t.tanggal) {
            // Yang sudah dihapus tidak digabung dengan Kategori baru bernama sama.
            let nama = t.kategori.map { $0.utama.dihapus ? "\($0.utama.nama) · Dihapus" : $0.utama.nama }
            per[nama ?? "Lainnya", default: 0] += t.nominal - Pencatat.totalRefund(t)
        }
        return porsiTeratas(per.map { ($0.key, $0.value) }, banyak: 4)
    }

    private func warnaPorsi(_ i: Int) -> Color {
        let nilai = [0x3A3D45, 0x6B6F7A, 0x9A9EA8, 0xC9CCD3, 0xE4E6EA][min(i, 4)]
        return Color(
            red: Double(nilai >> 16) / 255, green: Double(nilai >> 8 & 0xFF) / 255, blue: Double(nilai & 0xFF) / 255)
    }
}

enum CaraBuang { case hapus, sembunyikan }

/// Konfirmasi hapus atau sembunyikan, dari Detail Pocket dan Pocket Disembunyikan.
struct DialogBuang: View {
    let pocket: Pocket
    let cara: CaraBuang
    let batal: () -> Void
    let lanjut: () -> Void

    var body: some View {
        let hapus = cara == .hapus
        // Termasuk Transfer masuk: semuanya tetap tersimpan.
        let jumlah = pocket.transaksi.count + pocket.transferMasuk.count
        Dialog(
            hapus ? "Hapus \(pocket.nama)?" : "Sembunyikan \(pocket.nama)?",
            isi: !hapus
                ? "Pocket hilang dari daftar dan Saldo total, app notifikasinya dilepas. Transaksinya tetap ada di Riwayat dan Stats."
                : jumlah == 0
                ? "Pocket ini belum punya Transaksi dan akan dihapus permanen."
                : "\(jumlah) Transaksi tetap tersimpan di Riwayat dan Stats, dan Total Saldo tidak berubah. Pocket ini tidak bisa ditampilkan lagi.",
            bahaya: true
        ) {
            Button("Batal", action: batal).buttonStyle(.kedua)
            Button {
                if hapus { Getar.hapus() }
                lanjut()
            } label: {
                // Satu kata: mengecil, tidak patah.
                Text(hapus ? "Hapus" : "Sembunyikan").lineLimit(1).minimumScaleFactor(0.5)
            }
            .buttonStyle(.utama)
        }
    }
}

/// Yang terbesar sebanyak `banyak`, lalu "Lainnya" (beserta sisanya) selalu paling bawah.
func porsiTeratas(_ per: [(String, Int)], banyak: Int) -> [(nama: String, nilai: Int)] {
    let ada = per.filter { $0.1 > 0 }.map { (nama: $0.0, nilai: $0.1) }
    let urut = ada.filter { $0.nama != "Lainnya" }.sorted { ($0.nilai, $1.nama) > ($1.nilai, $0.nama) }
    let lainnya = (ada.filter { $0.nama == "Lainnya" } + urut.dropFirst(banyak)).reduce(0) { $0 + $1.nilai }
    return Array(urut.prefix(banyak)) + (lainnya > 0 ? [("Lainnya", lainnya)] : [])
}
