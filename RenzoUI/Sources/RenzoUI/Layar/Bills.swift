import RenzoCore
import SwiftData
import SwiftUI

extension EnvironmentValues {
    /// Diisi app: Pengingat Bills dijadwalkan ulang setelah Bills disimpan, dihapus, dibayar, atau Pengingatnya diubah.
    @Entry public var billsBerubah: @MainActor () -> Void = {}
}

extension Bills {
    var ikon: String { kategori?.ikon ?? "bills" }
    var pembayaranTerakhir: Date? { pembayaran.map(\.tanggal).max() }

    /// Jatuh tempo yang ditampilkan: milik Periode berjalan, atau yang berikutnya bila Periode ini tidak punya.
    func tempoTampil(_ periode: Periode, hariIni: Date) -> Date {
        Hitung.jatuhTempo(self, di: periode).first ?? Hitung.jatuhTempoBerikutnya(self, sejak: hariIni)
    }
}

extension StatusBills {
    fileprivate func lencana(_ pemasukan: Bool) -> Lencana {
        switch self {
        case .akanDatang: Lencana(teks: "Akan datang", nada: .info, ikon: "info")
        case .terlewat: Lencana(teks: pemasukan ? "Terlambat" : "Terlewat", nada: .bahaya, ikon: "danger")
        case .lunas: Lencana(teks: pemasukan ? "Sudah masuk" : "Lunas", nada: .sukses, ikon: "success")
        }
    }

    fileprivate var warna: Color {
        switch self {
        case .akanDatang: Warna.info
        case .terlewat: Warna.bahaya
        case .lunas: Warna.sukses
        }
    }

    fileprivate var urutan: Int { self == .terlewat ? 0 : self == .akanDatang ? 1 : 2 }
}

/// "Sekali" disimpan sebagai berakhir sesudah 1 kali.
private func sekali(_ bills: Bills) -> Bool { bills.berakhirSetelah == 1 }

/// "Sekali", "Tiap bulan", "Tiap 2 minggu".
private func teksUlang(_ bills: Bills) -> String { sekali(bills) ? "Sekali" : bills.ulang.nama(bills.setiap) }

/// "12 dari 36"; `nil` bila tidak berakhir atau "Sekali".
private func hitungan(_ bills: Bills) -> String? {
    sekali(bills) ? nil : bills.berakhirSetelah.map { "\(Hitung.jumlahDibayar(bills)) dari \($0)" }
}

/// Satu jatuh tempo satu Bills: baris daftar, sekaligus yang dibuka di Detail.
struct TempoBills: Identifiable, Hashable {
    let bills: Bills
    let tempo: Date
    /// Disimpan: SwiftUI masih membandingkannya sesudah Bills-nya dihapus.
    let id: String

    init(bills: Bills, tempo: Date) {
        (self.bills, self.tempo, id) = (bills, tempo, "\(bills.id) \(tempo.timeIntervalSince1970)")
    }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Baris daftar: `jumlah` jatuh tempo berstatus sama digabung; `item.tempo` yang mewakilinya.
typealias BarisTempo = (item: TempoBills, status: StatusBills, jumlah: Int, total: Int)

private func urut(_ semua: [BarisTempo]) -> [BarisTempo] {
    semua.sorted {
        ($0.status.urutan, $0.item.tempo, $0.item.bills.nama) < ($1.status.urutan, $1.item.tempo, $1.item.bills.nama)
    }
}

/// Paling banyak satu baris per Bills per status, urut status lalu jatuh tempo.
/// `berikutnya`: Bills tanpa jatuh tempo di Periode ini tetap tampil dengan yang berikutnya, supaya bisa dibuka.
func urutTagihan(_ semua: [Bills], periode: Periode, hariIni: Date, berikutnya: Bool) -> [BarisTempo] {
    urut(semua.flatMap { b in
        Hitung.ringkasBills(b, di: periode, hariIni: hariIni, berikutnya: berikutnya).map {
            (item: TempoBills(bills: b, tempo: $0.jatuhTempo), status: $0.status, jumlah: $0.jumlah, total: $0.total)
        }
    })
}

/// Pengingat Bills: satu baris per Bills, karena sakelarnya per Bills.
func urutBills(_ semua: [Bills], periode: Periode, hariIni: Date) -> [BarisTempo] {
    urut(semua.filter { !Hitung.selesai($0) }.map { b in
        let tempo = b.tempoTampil(periode, hariIni: hariIni)
        return (
            item: TempoBills(bills: b, tempo: tempo),
            status: Hitung.statusBills(b, jatuhTempo: tempo, hariIni: hariIni), jumlah: 1, total: b.nominal)
    })
}

/// "15 Des", dengan baris kedua "12 dari 36", "+12 lagi", atau "Tiap 2 minggu"; atau hanya "3 kali terlewat".
private func keteranganTempo(_ b: BarisTempo) -> String {
    let bills = b.item.bills
    let tanggal = Tanggal.pendek(b.item.tempo)
    if b.jumlah > 1 {
        switch b.status {
        case .terlewat: return "\(b.jumlah) kali \(bills.pemasukan ? "terlambat" : "terlewat")"
        case .akanDatang: return "\(tanggal)\n+\(b.jumlah - 1) lagi"
        case .lunas: return "\(b.jumlah) \(bills.pemasukan ? "sudah masuk" : "lunas")"
        }
    }
    if let hitungan = hitungan(bills) { return "\(tanggal)\n\(hitungan)" }
    if sekali(bills) || bills.pemasukan { return "\(tanggal) · \(teksUlang(bills))" }
    return bills.setiap > 1 ? "\(tanggal)\n\(bills.ulang.nama(bills.setiap))" : tanggal
}

/// Akan datang menampilkan nominal sekali bayar; Terlewat dan Lunas jumlahnya.
private func nominalBaris(_ b: BarisTempo) -> Int { b.status == .akanDatang ? b.item.bills.nominal : b.total }

private enum TabJadwal: String, CaseIterable { case bills = "Bills", pemasukan = "Pemasukan" }

/// "Jadwal": Bills (tagihan, cicilan, langganan) dan Pemasukan.
struct DaftarBills: View {
    @Environment(\.dismiss) private var tutup
    @Query(sort: \Bills.nama) private var semua: [Bills]
    /// Status Lunas dibaca `Hitung` lewat query sendiri; ini yang membuat layar digambar ulang.
    /// Tanpa `#Predicate`, seperti di `PocketSembunyi`: query bersaring di layar yang didorong membuat
    /// NavigationStack menggambar ulang tanpa henti, dan app membeku.
    @Query private var bayaran: [Transaksi]
    @Query private var pengaturan: [Pengaturan]
    @State private var dibuka: TempoBills?
    @State private var tambah = false
    @State private var pesan: PesanToast?
    @State private var tab = TabJadwal.bills

    var hariIni = Date.now

    var body: some View {
        let _ = bayaran.count
        let periode = Periode(tanggalMulai: pengaturan.first?.tanggalMulaiPeriode ?? 1, memuat: hariIni)
        let masuk = tab == .pemasukan
        let jadwal = masuk ? semua.jadwalPemasukan : semua.tagihan
        let baris = urutTagihan(jadwal, periode: periode, hariIni: hariIni, berikutnya: true)
        let selesai = jadwal.filter(Hitung.selesai)
        HalamanIsian("Jadwal", kembali: { tutup() }) {
            SegmentedControl(TabJadwal.allCases, terpilih: $tab)
            if jadwal.isEmpty {
                EmptyState(
                    ikon: "bills", judul: masuk ? "Belum Ada Pemasukan" : "Belum Ada Bills",
                    isi: masuk
                        ? "Tambahkan gaji atau pemasukan lain yang ditunggu supaya ditanya kalau belum masuk."
                        : "Tambahkan tagihan, cicilan, atau langganan supaya diingatkan sebelum jatuh tempo.")
                .setinggi(0.7)
            } else {
                KartuRingkasan(
                    label: masuk ? "Belum Masuk Periode Ini" : "Belum Dibayar Periode Ini",
                    nilai: Rupiah.teks(
                        masuk
                            ? Hitung.belumMasuk(semua, di: periode, hariIni: hariIni)
                            : Hitung.billsBelumLunas(semua, di: periode, hariIni: hariIni)),
                    keterangan: periode.label)
                if !baris.isEmpty {
                    LazyVStack(spacing: 0) {
                        ForEach(baris, id: \.item.id) { b in
                            if !b.item.bills.terhapus {
                                Button { dibuka = b.item } label: { kartu(b, pemisah: b.item.id != baris.last?.item.id) }
                                    .buttonStyle(.baris)
                            }
                        }
                    }
                    .permukaan(Warna.card, elevasi: .satu)
                }
                if !selesai.isEmpty { bagianSelesai(selesai) }
            }
        } aksi: {
            Button("Tambah \(tab.rawValue)") { tambah = true }.buttonStyle(.utama)
        }
        .detailBills($dibuka, hariIni: hariIni)
        .navigationDestination(isPresented: $tambah) {
            FormBills(pemasukan: tab == .pemasukan, hariIni: hariIni) { pesan = $0 }
        }
        .toast($pesan)
    }

    @ViewBuilder private func bagianSelesai(_ selesai: [Bills]) -> some View {
        JudulBagian("Selesai")
        LazyVStack(spacing: 0) {
            ForEach(selesai) { b in
                if !b.terhapus {
                    let terakhir = b.pembayaranTerakhir ?? b.jatuhTempoPertama
                    Button { dibuka = TempoBills(bills: b, tempo: terakhir) } label: {
                        baris(
                            b,
                            sekali(b)
                                ? "\(Tanggal.pendek(terakhir)) · Sekali"
                                : [Tanggal.pendek(terakhir), hitungan(b)].compactMap(\.self).joined(separator: "\n"),
                            nominal: b.nominal, status: .lunas, pemisah: b !== selesai.last)
                    }
                    .buttonStyle(.baris)
                }
            }
        }
        .permukaan(Warna.card, elevasi: .satu)
    }

    private func kartu(_ b: BarisTempo, pemisah: Bool) -> BarisTransaksi {
        baris(b.item.bills, keteranganTempo(b), nominal: nominalBaris(b), status: b.status, pemisah: pemisah)
    }

    private func baris(_ bills: Bills, _ keterangan: String, nominal: Int, status: StatusBills, pemisah: Bool)
        -> BarisTransaksi
    {
        var baris = BarisTransaksi(
            ikon: bills.ikon, judul: bills.nama, subjudul: keterangan, nominal: Rupiah.teks(nominal),
            warna: Warna.teksPrimary, pemisah: pemisah)
        baris.lencana = status.lencana(bills.pemasukan)
        return baris
    }
}

extension View {
    /// Membuka "Detail Bills" atau "Detail Subs". Penghapusan dilakukan setelah layarnya tertutup.
    func detailBills(_ dibuka: Binding<TempoBills?>, hariIni: Date = .now) -> some View {
        modifier(AlurBills(dibuka: dibuka, hariIni: hariIni))
    }
}

private struct AlurBills: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(\.billsBerubah) private var billsBerubah
    @Binding var dibuka: TempoBills?
    let hariIni: Date
    @State private var dibuang: Bills?
    @State private var pesan: PesanToast?

    func body(content: Content) -> some View {
        content
            .navigationDestination(item: $dibuka) { d in
                DetailBills(bills: d.bills, tempoDibuka: d.tempo, hariIni: hariIni) {
                    dibuang = d.bills
                    dibuka = nil
                }
                // Baru dihapus setelah layarnya benar-benar tertutup.
                .onDisappear(perform: hapus)
            }
            .toast($pesan)
    }

    private func hapus() {
        guard let b = dibuang else { return }
        dibuang = nil
        pesan = hapusBills(b, context, billsBerubah) { pesan = $0 }
    }
}

@MainActor func hapusBills(
    _ bills: Bills, _ context: ModelContext, _ billsBerubah: @escaping @MainActor () -> Void,
    tampil: @escaping @MainActor (PesanToast?) -> Void
) -> PesanToast {
    let judul = bills.pemasukan ? "Pemasukan dihapus" : "Bills dihapus"
    do {
        try KelolaBills.hapus(bills, context)
        billsBerubah()
        return toastHapus(judul, context, tampil: tampil, sesudah: billsBerubah)
    } catch {
        return PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
    }
}

struct DetailBills: View {
    @Environment(\.dismiss) private var tutup
    @Environment(\.modelContext) private var context
    @Environment(\.billsBerubah) private var billsBerubah
    @Query private var pengaturan: [Pengaturan]
    @Query private var semua: [Transaksi]
    @State private var edit = false
    @State private var dialog = false
    @State private var dilihat: Transaksi?
    @State private var pesan: PesanToast?
    @State private var terakhirLunas = Date.distantPast
    @State private var tanya: TanyaLunas?
    /// Menunggu jawaban "Udah Termasuk di Saldo?".
    @State private var tanyaSaldo: TanyaSaldo?
    let bills: Bills
    let tempoDibuka: Date
    let hariIni: Date
    let hapus: () -> Void
    /// Dari notifikasi susulan "Sudah": "mirip" atau "saldo" langsung membuka pertanyaannya.
    var lanjut: String?
    @State private var dilanjutkan = false

    var body: some View { SelamaAda(data: bills) { rincian } }

    @ViewBuilder private var rincian: some View {
        let periode = Periode(tanggalMulai: pengaturan.first?.tanggalMulaiPeriode ?? 1, memuat: hariIni)
        // Tetap di tempo yang diketuk; tanggalnya mengikuti bila Bills-nya diubah.
        let tempo = Hitung.jatuhTempo(bills, sepadan: tempoDibuka) ?? bills.tempoTampil(periode, hariIni: hariIni)
        let status = Hitung.statusBills(bills, jatuhTempo: tempo, hariIni: hariIni)
        // Lebih dari satu jatuh tempo ditagih: semuanya didaftar, dan "Tandai lunas" membayar yang terlama.
        let ditagih = Hitung.jatuhTempoDitagih(bills, di: periode, hariIni: hariIni)
        let banyak = ditagih.count > 1
        let daftar = ditagih
            .map { (tempo: $0, status: Hitung.statusBills(bills, jatuhTempo: $0, hariIni: hariIni)) }
            .sorted { ($0.status.urutan, $0.tempo) < ($1.status.urutan, $1.tempo) }
        let terlama = ditagih.first { Hitung.statusBills(bills, jatuhTempo: $0, hariIni: hariIni) != .lunas }
        let selesai = Hitung.selesai(bills)
        let bayar = selesai ? nil : banyak ? terlama : status == .lunas ? nil : tempo
        let riwayat = bills.pembayaran
            .filter { t in
                guard banyak, let dibayar = t.jatuhTempoDibayar else { return true }
                return !ditagih.contains { Calendar.renzo.isDate($0, inSameDayAs: dibayar) }
            }
            .sorted { $0.tanggal > $1.tanggal }
        let masuk = bills.pemasukan
        let jenis = masuk ? "Pemasukan" : "Bills"
        HalamanIsian("Detail \(jenis)", kembali: { tutup() }) {
            VStack(spacing: Spasi.s2) {
                Text(bills.nama).gaya(.label, Warna.teksSecondary).multilineTextAlignment(.center)
                Text(Rupiah.teks(bills.nominal)).gaya(.display, masuk ? Warna.pemasukan : Warna.pengeluaran)
                    .lineLimit(1).minimumScaleFactor(0.4)
            }
            .frame(maxWidth: .infinity)
            // Di atas jarak wadah 12: nominal ke kartu jadi 24.
            .padding(.bottom, Spasi.s12)
            .accessibilityElement(children: .combine)
            KartuBaris {
                if selesai {
                    baris(masuk ? "Terakhir Masuk" : "Terakhir Dibayar", bills.pembayaranTerakhir.map(Tanggal.tanpaHari))
                } else if banyak {
                    baris("Mulai Tanggal", Tanggal.tanpaHari(bills.jatuhTempoPertama))
                } else {
                    baris(masuk ? "Tanggal Masuk" : "Jatuh Tempo", Tanggal.tanpaHari(tempo))
                }
                baris("Ulang", teksUlang(bills))
                if let hitungan = hitungan(bills) { baris(masuk ? "Sudah Masuk" : "Sudah Dibayar", hitungan) }
                baris(masuk ? "Masuk ke Pocket" : "Pocket Pembayar", bills.pocket?.nama)
                baris("Kategori", bills.kategori?.utama.nama)
                if let sub = bills.kategori, sub.induk != nil { baris("Sub Kategori", sub.nama) }
                if selesai {
                    baris("Status", "Selesai")
                } else {
                    if !banyak { baris("Status", status.lencana(masuk).teks) }
                    BarisSakelar(masuk ? "Tanya Kalau Belum Masuk" : "Pengingat H-1", nyala: Binding(get: { bills.pengingat }, set: ingatkan))
                }
            }
            if banyak, !selesai { jatuhTempoPeriode(daftar, periode) }
            // Disembunyikan bila semua pembayarannya sudah tampil di daftar jatuh tempo.
            if !riwayat.isEmpty || bills.pembayaran.isEmpty {
                Text(masuk ? "Riwayat Masuk" : "Riwayat Pembayaran").gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                LazyVStack(spacing: 0) {
                    if riwayat.isEmpty {
                        Text(masuk ? "Belum Ada yang Masuk" : "Belum Ada Pembayaran").gaya(.body, Warna.teksSecondary)
                            .frame(maxWidth: .infinity, minHeight: 62)
                    }
                    ForEach(riwayat) { t in
                        if !t.terhapus {
                            Button { dilihat = t } label: {
                                // Tanpa Kategori: sudah tertulis di atas.
                                BarisTransaksi(
                                    ikon: t.kategori?.ikon ?? "katLainnya", judul: t.judul,
                                    subjudul: t.pocket?.nama ?? "", nominal: t.jenis.teks(t.nominal), warna: t.jenis.warna,
                                    pemisah: t !== riwayat.last, jam: Tanggal.tanpaHari(t.tanggal))
                            }
                            .buttonStyle(.baris)
                        }
                    }
                }
                .permukaan(Warna.card, elevasi: .satu)
            }
        } kanan: {
            TombolIkon(ikon: "edit", label: "Edit \(jenis)") { edit = true }
            TombolIkon(ikon: "trash", label: "Hapus \(jenis)") { dialog = true }
        } aksi: {
            if let bayar {
                let label = masuk ? "Tandai Sudah Masuk" : "Tandai lunas"
                Button(banyak ? "\(label) \(Tanggal.pendek(bayar))" : label) { lunas(bayar) }
                    .buttonStyle(.utama)
            }
        }
        .lapisan(dialog) {
            Dialog(
                "Hapus \(bills.nama)?",
                isi: "\(jenis) ini tidak \(masuk ? "ditanyakan" : "diingatkan") lagi. Transaksi yang sudah tercatat tetap ada.",
                bahaya: true
            ) {
                Button("Batal") { dialog = false }.buttonStyle(.kedua)
                Button("Hapus") {
                    Getar.hapus()
                    hapus()
                }.buttonStyle(.utama)
            }
        }
        .onAppear(perform: lanjutkan)
        .navigationDestination(isPresented: $edit) {
            FormBills(ubah: bills, tempo: tempo, hariIni: hariIni) { pesan = $0 }
        }
        .detailTransaksi($dilihat)
        .lembar(item: $tanya) { t in
            LembarSudahTercatat(calon: t.calon, pemasukan: masuk, dariKabar: t.dariKabar) {
                tanya = nil
                // Lembarnya ditutup dulu; dialog saldo tampil di layar ini.
                bayarkan(t.tempo)
            } pakai: {
                tanya = nil
                hubungkan($0, t.tempo)
            }
        }
        .lapisan(tanyaSaldo != nil) {
            if let t = tanyaSaldo {
                Dialog(
                    "Udah Termasuk di Saldo?",
                    isi: "Saldo \(bills.pocket?.nama ?? "") disesuaikan \(Tanggal.pendek(t.disesuaikan)), sesudah \(masuk ? "tanggal masuknya" : "tagihan ini jatuh tempo"). Kalau udah termasuk, Saldo ga \(masuk ? "ditambah" : "dikurangi") lagi."
                ) {
                    Button("Belum") {
                        tanyaSaldo = nil
                        catat(t.tempo)
                    }.buttonStyle(.kedua)
                    Button("Udah termasuk") {
                        tanyaSaldo = nil
                        catat(t.tempo, termasukDiSaldo: true)
                    }.buttonStyle(.utama)
                }
            }
        }
        .toast($pesan)
    }

    @ViewBuilder private func jatuhTempoPeriode(_ daftar: [(tempo: Date, status: StatusBills)], _ periode: Periode) -> some View {
        // Ada tanggal dari Periode lalu: tanpa "Periode Ini".
        let ini = daftar.allSatisfy { $0.tempo >= periode.mulai } ? " Periode Ini" : ""
        Text((bills.pemasukan ? "Tanggal Masuk" : "Jatuh Tempo") + ini).gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
        LazyVStack(spacing: 0) {
            ForEach(daftar, id: \.tempo) { d in
                Tumpuk {
                    Text(Tanggal.tanpaHari(d.tempo)).gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
                    Text(d.status.lencana(bills.pemasukan).teks).gaya(.labelMedium, d.status.warna)
                }
                .frame(minHeight: 48)
                .overlay(alignment: .bottom) {
                    if d.tempo != daftar.last?.tempo { Garis() }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, Spasi.s12)
        .permukaan(Warna.card, elevasi: .satu)
    }

    private func baris(_ label: String, _ nilai: String?) -> some View {
        BarisIsian(label, nilai: nilai ?? "–", pemisah: true, panah: false)
    }

    private func ingatkan(_ nyala: Bool) {
        bills.pengingat = nyala
        do {
            try context.save()
            billsBerubah()
        } catch {
            context.rollback()
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }

    /// Ada Pengeluaran yang mungkin sudah membayarnya: tanya dulu supaya tidak tercatat dua kali.
    private func lunas(_ tempo: Date) {
        do {
            let calon = try KelolaBills.calonPembayaran(bills, jatuhTempo: tempo, context)
            if calon.isEmpty { bayarkan(tempo) } else { tanya = TanyaLunas(tempo: tempo, calon: calon) }
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }

    /// Sekali saja, dan tidak pernah mencatat tanpa pertanyaan: kalau pertanyaannya sudah tidak berlaku, cukup Detail.
    private func lanjutkan() {
        guard !dilanjutkan else { return }
        dilanjutkan = true
        if lanjut == "mirip",
            let calon = try? KelolaBills.calonPembayaran(bills, jatuhTempo: tempoDibuka, context), !calon.isEmpty
        {
            tanya = TanyaLunas(tempo: tempoDibuka, calon: calon, dariKabar: true)
        } else if lanjut == "saldo",
            (try? KelolaBills.perluTanyaSaldo(bills, jatuhTempo: tempoDibuka, context)) == true
        {
            bayarkan(tempoDibuka)
        }
    }

    /// Saldo yang disesuaikan sesudah jatuh tempo mungkin sudah memuat pembayaran ini.
    private func bayarkan(_ tempo: Date) {
        do {
            guard try KelolaBills.perluTanyaSaldo(bills, jatuhTempo: tempo, context), let pocket = bills.pocket else {
                return catat(tempo)
            }
            let penyeimbang = Set(semua.compactMap(\.kompensasi))
            let disesuaikan = semua
                .filter { $0.jenis == .penyesuaian && $0.pocket === pocket && !penyeimbang.contains($0.id) }
                .map(\.tanggal).max()
            tanyaSaldo = TanyaSaldo(tempo: tempo, disesuaikan: disesuaikan ?? tempo)
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }

    private func hubungkan(_ transaksi: Transaksi, _ tempo: Date) {
        do {
            guard try KelolaBills.hubungkanPembayaran(transaksi, ke: bills, jatuhTempo: tempo, context) else {
                pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
                return
            }
            terakhirLunas = .now
            billsBerubah()
            pesan = PesanToast(teksTercatat)
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }

    private var teksTercatat: String { bills.pemasukan ? "Pemasukan ditandai masuk" : "Bills ditandai lunas" }

    private func catat(_ tempo: Date, termasukDiSaldo: Bool = false) {
        // Sesudah berhasil, tombolnya langsung berganti ke tempo berikutnya; ketukan ganda tidak boleh ikut membayarnya.
        guard Date.now.timeIntervalSince(terakhirLunas) > 1 else { return }
        do {
            let tanggal = bills.pemasukan ? Kabar.tanggalSudah(bills, tempo: tempo, sekarang: Jam.sekarang()) : Jam.sekarang()
            try KelolaBills.tandaiLunas(
                bills, jatuhTempo: tempo, tanggal: tanggal, termasukDiSaldo: termasukDiSaldo, context)
            terakhirLunas = .now
            billsBerubah()
            // Pocket tersembunyi tetap dicatati, sama seperti "Sudah" di notifikasi: uangnya tidak terlihat di Total Saldo.
            if let pocket = bills.pocket, pocket.disembunyikan {
                pesan = PesanToast("\(teksTercatat) · \(pocket.nama) disembunyikan, tidak masuk Total Saldo")
            } else {
                pesan = PesanToast(teksTercatat)
            }
        } catch {
            // Pocket atau Kategori-nya sudah dihapus: isi lagi lewat Edit.
            if error is GalatBills { edit = true } else {
                pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
            }
        }
    }
}

private struct TanyaSaldo {
    let tempo, disesuaikan: Date
}

private struct TanyaLunas: Equatable {
    let tempo: Date
    let calon: [Transaksi]
    var dariKabar = false
}

/// "Sudah Tercatat?": satu calon tanpa radio; beberapa calon harus dipilih dulu.
private struct LembarSudahTercatat: View {
    let calon: [Transaksi]
    let pemasukan: Bool
    var dariKabar = false
    let baru: () -> Void
    let pakai: (Transaksi) -> Void
    @State private var dipilih: Transaksi?
    @Environment(\.dynamicTypeSize) private var ukuranHuruf
    @Environment(\.tinggiLayarLembar) private var tinggiLayar

    var body: some View {
        // Popup bisa menghapus salah satu calon selagi lembar ini terbuka.
        let calon = calon.filter { !$0.terhapus }
        let terpilih = calon.count == 1 ? calon.first : dipilih.flatMap { $0.terhapus ? nil : $0 }
        // Layar pendek dengan huruf sangat besar: daftarnya direndahkan dan judulnya ikut digulir, supaya
        // kedua tombolnya utuh. 700: di atas tinggi SE (±650), di bawah layar 844 (±760).
        let pendek = ukuranHuruf.isAccessibilitySize && tinggiLayar < 700
        VStack(spacing: Spasi.s12) {
            LembarDaftar(
                judul: "Sudah Tercatat?", batas: pendek ? 260 : ukuranHuruf.isAccessibilitySize ? 300 : 400,
                judulIkutGulir: pendek
            ) {
                Text((dariKabar ? "Belum ada yang dicatat. " : "") + "\"Pakai yang ini\" menandai \(pemasukan ? "sudah masuk" : "lunas") tanpa mencatat \(pemasukan ? "pemasukan" : "pengeluaran") baru.")
                    .gaya(.label, Warna.teksSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, Spasi.s12)
                ForEach(calon) { t in
                    if calon.count == 1 {
                        baris(t)
                    } else {
                        let ini = t === dipilih
                        Button {
                            Getar.pilih()
                            dipilih = t
                        } label: {
                            HStack(spacing: 0) {
                                Circle()
                                    .strokeBorder(ini ? Warna.aksi : Warna.garisStrong, lineWidth: 2)
                                    .overlay {
                                        if ini {
                                            Circle().fill(Warna.aksi).frame(width: 12, height: 12)
                                                .transition(.muncul(dari: 0.5))
                                        }
                                    }
                                    .animation(Gerak.pudar, value: ini)
                                    .frame(width: 24, height: 24)
                                baris(t)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.baris)
                        .accessibilityAddTraits(ini ? .isSelected : [])
                    }
                }
            }
            AreaBawah(luber: Spasi.s16) {
                Button("Catat baru", action: baru).buttonStyle(.kedua)
                Button("Pakai yang ini") { terpilih.map(pakai) }.buttonStyle(.utama).disabled(terpilih == nil)
            }
        }
    }

    private func baris(_ t: Transaksi) -> BarisTransaksi {
        BarisTransaksi(
            ikon: t.kategori?.ikon ?? "katLainnya", judul: t.judul, subjudul: Tanggal.pendek(t.tanggal),
            nominal: t.jenis.teks(t.nominal), warna: t.jenis.warna, pemisah: t !== calon.last, jam: t.pocket?.nama)
        // Diketuk untuk memilih, bukan untuk melihat Judul lengkapnya.
        .utuh()
    }
}

extension Ulang {
    fileprivate var satuan: String {
        switch self {
        case .harian: "hari"
        case .mingguan: "minggu"
        case .bulanan: "bulan"
        case .tahunan: "tahun"
        }
    }

    /// "Tiap bulan", "Tiap 2 minggu".
    fileprivate func nama(_ setiap: Int) -> String { setiap == 1 ? "Tiap \(satuan)" : "Tiap \(setiap) \(satuan)" }
}

struct FormBills: View {
    private enum PilihUlang: Hashable { case sekali, tiap(Ulang), custom }

    private enum Lembar: Int, Identifiable {
        case tanggal, pocket, kategori, subKategori
        var id: Int { rawValue }
    }

    @Environment(\.dismiss) private var tutup
    @Environment(\.modelContext) private var context
    @Environment(\.billsBerubah) private var billsBerubah
    @State private var nama: String
    @State private var nominal: Int?
    @State private var tempo: Date
    @State private var ulang: Ulang
    /// "Custom": `setiap` angka kali satuan `ulang`.
    @State private var custom: Bool
    @State private var sekali: Bool
    @State private var setiap: String
    /// Sakelar yang sudah diketuk tidak diubah lagi oleh pilihan Ulang.
    @State private var pengingatDipilih = false
    @FocusState private var fokusSetiap: Bool
    /// Kotak angka tumbuh bersama hurufnya, supaya digit terbanyak tetap muat.
    @ScaledMetric(relativeTo: .callout) private var lebarKotak: CGFloat = 56
    @State private var pocket: Pocket?
    @State private var kategori: Kategori?
    @State private var pengingat: Bool
    @State private var lembar: Lembar?
    @State private var galat: GalatBills?
    @State private var pesan: PesanToast?
    @State private var berakhir: Bool
    @State private var jumlahBayar: String
    @State private var sudahDibayar: String

    let ubah: Bills?
    let pemasukan: Bool
    /// Disimpan sebagai state: hari atau Periode bisa berganti selagi form terbuka.
    @State private var tempoAwal: Date
    let tersimpan: (PesanToast) -> Void

    init(
        ubah: Bills? = nil, pemasukan: Bool = false, tempo: Date? = nil, hariIni: Date,
        tersimpan: @escaping (PesanToast) -> Void
    ) {
        self.ubah = ubah
        self.pemasukan = ubah?.pemasukan ?? pemasukan
        let sekali = ubah?.berakhirSetelah == 1
        _sekali = State(initialValue: sekali)
        _berakhir = State(initialValue: !sekali && ubah?.berakhirSetelah != nil)
        _jumlahBayar = State(initialValue: sekali ? "" : ubah?.berakhirSetelah.map(String.init) ?? "")
        _sudahDibayar = State(initialValue: ubah.map { String($0.sudahDibayarAwal) } ?? "0")
        _tempoAwal = State(initialValue: tempo ?? hariIni)
        self.tersimpan = tersimpan
        _nama = State(initialValue: ubah?.nama ?? "")
        _nominal = State(initialValue: ubah?.nominal)
        _tempo = State(initialValue: tempo ?? hariIni)
        _ulang = State(initialValue: ubah?.ulang ?? .bulanan)
        _custom = State(initialValue: !sekali && (ubah?.setiap ?? 1) > 1)
        _setiap = State(initialValue: String(ubah?.setiap ?? 1))
        _pocket = State(initialValue: ubah?.pocket)
        _kategori = State(initialValue: ubah?.kategori)
        _pengingat = State(initialValue: ubah?.pengingat ?? true)
    }

    var body: some View { SelamaAda(data: ubah) { formulir } }

    private var formulir: some View {
        let jenis = pemasukan ? "Pemasukan" : "Bills"
        return HalamanIsian(ubah == nil ? "Tambah \(jenis)" : "Edit \(jenis)", kembali: { tutup() }) {
            JudulBagian(pemasukan ? "Pemasukan" : "Tagihan")
            KartuBaris {
                BarisTeks("Nama", contoh: "Nama", teks: $nama, pemisah: true, galat: galat == .namaKosong)
                BarisNominal(pemasukan ? "Perkiraan Nominal" : "Nominal", nilai: $nominal, pemisah: true)
                BarisKategori(kategori: kategori) { lembar = $0 ? .subKategori : .kategori }
                tombol(pemasukan ? "Masuk ke Pocket" : "Pocket Pembayar", pocket?.nama ?? "Pilih Pocket", .pocket, pemisah: false, kosong: pocket == nil)
            }
            JudulBagian("Jadwal")
            KartuBaris {
                tombol(
                    custom ? "Mulai Tanggal" : pemasukan ? "Tanggal Masuk" : "Jatuh Tempo", Tanggal.tanpaHari(tempo),
                    .tanggal)
                BarisPilih(
                    "Ulang", pilihan: [.sekali] + Ulang.allCases.map(PilihUlang.tiap) + [.custom],
                    nilai: Binding(
                        get: { sekali ? .sekali : custom ? .custom : .tiap(ulang) },
                        set: {
                            (sekali, custom) = ($0 == .sekali, $0 == .custom)
                            if case .tiap(let baru) = $0 { ulang = baru }
                            // Satuannya tidak dipakai "Sekali"; bulanan supaya bawaan sakelarnya menyala.
                            if sekali { ulang = .bulanan }
                        }),
                    pemisah: true
                ) {
                    switch $0 {
                    case .sekali: "Sekali"
                    case .tiap(let u): u.nama(1)
                    case .custom: "Custom"
                    }
                }
                if custom { barisSetiap }
                if !sekali {
                    BarisPilih("Berakhir", pilihan: [false, true], nilai: $berakhir, pemisah: true) {
                        $0 ? "Setelah Sekian Kali" : "Ga Ada"
                    }
                    if berakhir {
                        barisKali(pemasukan ? "Jumlah Masuk" : "Jumlah Bayar", $jumlahBayar)
                        barisKali(pemasukan ? "Sudah Masuk" : "Sudah Dibayar", $sudahDibayar)
                    }
                }
                BarisSakelar(
                    pemasukan ? "Tanya Kalau Belum Masuk" : "Pengingat H-1",
                    nyala: Binding(get: { pengingat }, set: { (pengingat, pengingatDipilih) = ($0, true) }))
            }
        } aksi: {
            Button("Simpan", action: simpan).buttonStyle(.utama).tunggu(kurang)
        }
        .lembar(item: $lembar) { isiLembar($0) }
        .onChange(of: nama) { galat = nil }
        // Bills baru yang harian mulai dengan Pengingat mati.
        .onChange(of: ulang) {
            if ubah == nil && !pengingatDipilih { pengingat = ulang != .harian }
        }
        .onChange(of: galat) { if galat != nil { Getar.galat() } }
        .toast($pesan)
    }

    private var barisSetiap: some View {
        // Huruf sangat besar: label di atas isiannya, supaya katanya tidak patah.
        Tumpuk {
            Text("Setiap").gaya(.body, Warna.teksSecondary).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            TextField("", text: $setiap)
                .gaya(.body)
                .multilineTextAlignment(.center)
                .keyboardType(.numberPad)
                .focused($fokusSetiap)
                .frame(width: lebarKotak)
                .frame(minHeight: 44)
                .background(Warna.subtle, in: .rect(cornerRadius: Radius.isi))
                .onChange(of: setiap) { setiap = String(setiap.filter(\.isWholeNumber).prefix(3)) }
                .accessibilityLabel("Setiap")
            BarisPilih("", pilihan: Ulang.allCases, nilai: $ulang) { $0.satuan }
                .fixedSize()
        }
        .padding(.leading, Spasi.s12)
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) { Garis() }
    }

    private func barisKali(_ label: String, _ teks: Binding<String>) -> some View {
        Tumpuk {
            Text(label).gaya(.body, Warna.teksSecondary).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            HStack(spacing: Spasi.s8) {
                TextField("", text: teks)
                    .gaya(.body)
                    .multilineTextAlignment(.center)
                    .keyboardType(.numberPad)
                    .frame(width: lebarKotak)
                    .frame(minHeight: 44)
                    .background(Warna.subtle, in: .rect(cornerRadius: Radius.isi))
                    .onChange(of: teks.wrappedValue) {
                        teks.wrappedValue = String(teks.wrappedValue.filter(\.isWholeNumber).prefix(5))
                    }
                    .accessibilityLabel(label)
                Text("kali").gaya(.body)
            }
        }
        .padding(.horizontal, Spasi.s12)
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) { Garis() }
    }

    /// Jarak ulang yang akan disimpan; `nil` bila isian Custom di luar 1–365.
    private var jarak: Int? {
        guard custom else { return 1 }
        return Int(setiap).flatMap { (1...IsianBills.setiapMaksimum).contains($0) ? $0 : nil }
    }

    private func tombol(_ label: String, _ nilai: String, _ buka: Lembar, pemisah: Bool = true, kosong: Bool = false) -> some View {
        Button { lembar = buka } label: { BarisIsian(label, nilai: nilai, pemisah: pemisah, kosong: kosong) }
            .buttonStyle(.baris)
    }

    @ViewBuilder private func isiLembar(_ lembarnya: Lembar) -> some View {
        switch lembarnya {
        case .tanggal:
            LembarTanggal(tempo, hanyaTanggal: true) { tempo = $0; lembar = nil }
        case .pocket:
            LembarPocket(terpilih: pocket) { pocket = $0; lembar = nil }
        case .kategori, .subKategori:
            LembarKategori(
                jenis: pemasukan ? .pemasukan : .pengeluaran, terpilih: kategori, induk: lembarnya == .subKategori ? kategori?.utama : nil
            ) { kategori = $0; lembar = nil }
        }
    }

    private var kurang: String? {
        if nama.trimmingCharacters(in: .whitespaces).isEmpty { return "Isi Nama dulu." }
        if (nominal ?? 0) == 0 { return pemasukan ? "Isi Perkiraan Nominal dulu." : "Isi Nominal dulu." }
        if kategori == nil { return "Pilih Kategori dulu." }
        if pocket == nil { return "Pilih Pocket dulu." }
        if jarak == nil { return "Setiap harus 1 sampai 365." }
        guard !sekali, berakhir, (Int(jumlahBayar) ?? 0) == 0 else { return nil }
        return pemasukan ? "Isi Jumlah Masuk dulu." : "Isi Jumlah Bayar dulu."
    }

    private func simpan() {
        let berhitung = berakhir && !sekali
        let isian = IsianBills(
            jenis: ubah?.jenis ?? (pemasukan ? .pemasukan : .bills), nama: nama, nominal: nominal ?? 0, jatuhTempoPertama: tempo, ulang: ulang,
            setiap: jarak ?? 0, pocket: pocket, kategori: kategori, pengingat: pengingat,
            berakhirSetelah: sekali ? 1 : berhitung ? Int(jumlahBayar) : nil,
            sudahDibayarAwal: berhitung ? Int(sudahDibayar) ?? 0 : 0)
        do {
            try KelolaBills.simpan(isian, ke: ubah, tempoDiedit: tempoAwal, context)
            billsBerubah()
            tersimpan(PesanToast(pemasukan ? "Pemasukan tersimpan" : "Bills tersimpan"))
            tutup()
        } catch let salah as GalatBills {
            galat = salah
            switch salah {
            case .namaKosong: pesan = PesanToast("Isi nama dulu.", nada: .bahaya)
            case .nominalKosong: pesan = PesanToast("Isi nominal dulu.", nada: .bahaya)
            case .pocketKosong: lembar = .pocket
            case .kategoriKosong: lembar = .kategori
            case .setiapTidakSah: pesan = PesanToast("Setiap harus 1 sampai 365.", nada: .bahaya)
            case .jumlahBayarTidakSah:
                pesan = PesanToast(
                    sekali
                        ? "Sudah pernah \(pemasukan ? "masuk" : "dibayar"), jadi tidak bisa Sekali."
                        : pemasukan
                            ? "Jumlah Masuk kurang dari yang sudah masuk." : "Jumlah Bayar kurang dari yang sudah dibayar.",
                    nada: .bahaya)
            case .sudahDibayarTidakSah:
                pesan = PesanToast(
                    pemasukan
                        ? "Sudah Masuk harus kurang dari Jumlah Masuk." : "Sudah Dibayar harus kurang dari Jumlah Bayar.",
                    nada: .bahaya)
            }
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}

/// Tab "Jadwal" di Stats: Bills saja.
struct BillsStats: View {
    @Query private var semua: [Bills]
    /// Status Lunas dibaca `Hitung` lewat query sendiri; ini yang membuat layar digambar ulang.
    /// Tanpa `#Predicate`, seperti di `PocketSembunyi`: query bersaring di layar yang didorong membuat
    /// NavigationStack menggambar ulang tanpa henti, dan app membeku.
    @Query private var bayaran: [Transaksi]
    @State private var tambah = false
    @Binding var dibuka: TempoBills?
    @Binding var pesan: PesanToast?
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    let periode: Periode
    let hariIni: Date

    var body: some View {
        let _ = bayaran.count
        let tagihan = semua.tagihan
        let baris = urutTagihan(tagihan, periode: periode, hariIni: hariIni, berikutnya: false)
        VStack(spacing: Spasi.s8) {
            Text("Bills").gaya(.subtitle).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if baris.isEmpty {
                EmptyState(
                    ikon: "bills", judul: tagihan.isEmpty ? "Belum Ada Bills" : "Tidak Ada Bills",
                    isi: tagihan.isEmpty
                        ? "Tambahkan tagihan rutin supaya diingatkan sehari sebelum jatuh tempo."
                        : "Tidak ada yang jatuh tempo di Periode ini.")
            }
            LazyVStack(spacing: 0) {
                ForEach(baris, id: \.item.id) { b in
                    if !b.item.bills.terhapus {
                        Button { dibuka = b.item } label: { kartu(b) }.buttonStyle(.baris)
                            .overlay(alignment: .bottom) {
                                if b.item.id != baris.last?.item.id { Warna.pemisah.frame(height: 1) }
                            }
                    }
                }
            }
            Button("Tambah") { tambah = true }.buttonStyle(.kedua).accessibilityLabel("Tambah Bills")
        }
        .padding(Spasi.s12)
        .permukaan(Warna.card, elevasi: .satu)
        .navigationDestination(isPresented: $tambah) { FormBills(hariIni: hariIni) { pesan = $0 } }
    }

    private func kartu(_ b: BarisTempo) -> some View {
        let item = b.item
        let hari = Calendar.renzo.dateComponents(
            [.day], from: Calendar.renzo.startOfDay(for: hariIni), to: Calendar.renzo.startOfDay(for: item.tempo)).day!
        let keterangan = switch b.status {
        case .akanDatang: hari == 0 ? "Hari ini" : "\(hari) hari lagi"
        case .terlewat: "Terlewat"
        case .lunas: "Lunas"
        }
        let bertumpuk = ukuranHuruf.isAccessibilitySize
        return HStack(spacing: Spasi.s12) {
            Ubin(ikon: item.bills.ikon, ukuran: .baris)
            Tumpuk(jarak: Spasi.s12) {
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(item.bills.nama).gaya(.body)
                    Text(keteranganTempo(b)).gaya(.label, Warna.teksSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Lebar nominal didahulukan: angkanya tidak boleh patah, nama yang turun baris.
                VStack(alignment: bertumpuk ? .leading : .trailing, spacing: Spasi.s2) {
                    Text(JenisTransaksi.pengeluaran.teks(nominalBaris(b))).gaya(.body, Warna.pengeluaran).nominalUtuh()
                    Text(keterangan).gaya(.label, Warna.teksSecondary)
                }
                .fixedSize(horizontal: !bertumpuk, vertical: false)
            }
        }
        .padding(.vertical, Spasi.s8)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
