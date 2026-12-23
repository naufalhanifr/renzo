import RenzoCore
import SwiftData
import SwiftUI

extension EnvironmentValues {
    /// Diisi app: Pengingat Bills dijadwalkan ulang setelah Bills disimpan, dihapus, dibayar, atau Pengingatnya diubah.
    @Entry public var billsBerubah: @MainActor () -> Void = {}
}

extension JenisBills: @retroactive Identifiable {
    public var id: Self { self }

    var nama: String { self == .bills ? "Bills" : "Subs" }
    var ikon: String { self == .bills ? "bills" : "subs" }
}

extension Bills {
    /// Jatuh tempo yang ditampilkan: milik Periode berjalan, atau yang berikutnya bila Periode ini tidak punya.
    func tempoTampil(_ periode: Periode, hariIni: Date) -> Date {
        Hitung.jatuhTempo(self, di: periode).first ?? Hitung.jatuhTempoBerikutnya(self, sejak: hariIni)
    }
}

extension StatusBills {
    fileprivate var lencana: Lencana {
        switch self {
        case .akanDatang: Lencana(teks: "Akan datang", nada: .info, ikon: "info")
        case .terlewat: Lencana(teks: "Terlewat", nada: .bahaya, ikon: "danger")
        case .lunas: Lencana(teks: "Lunas", nada: .sukses, ikon: "success")
        }
    }

    fileprivate var urutan: Int { self == .terlewat ? 0 : self == .akanDatang ? 1 : 2 }
}

/// Satu jatuh tempo satu Bills: baris daftar, sekaligus yang dibuka di Detail.
struct TempoBills: Identifiable, Hashable {
    let bills: Bills
    let tempo: Date
    var id: String { "\(bills.id) \(tempo.timeIntervalSince1970)" }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

typealias BarisTempo = (item: TempoBills, status: StatusBills)

private func urut(_ semua: [TempoBills], hariIni: Date) -> [BarisTempo] {
    semua.map { (item: $0, status: Hitung.statusBills($0.bills, jatuhTempo: $0.tempo, hariIni: hariIni)) }
        .sorted {
            ($0.status.urutan, $0.item.tempo, $0.item.bills.nama) < ($1.status.urutan, $1.item.tempo, $1.item.bills.nama)
        }
}

/// Satu baris per jatuh tempo, urut status lalu jatuh tempo.
/// `berikutnya`: Bills tanpa jatuh tempo di Periode ini tetap tampil dengan yang berikutnya, supaya bisa dibuka.
func urutTagihan(_ semua: [Bills], periode: Periode, hariIni: Date, berikutnya: Bool) -> [BarisTempo] {
    urut(semua.flatMap { b in
        var tempo = Hitung.jatuhTempoDitagih(b, di: periode, hariIni: hariIni)
        if berikutnya && Hitung.jatuhTempo(b, di: periode).isEmpty {
            tempo.append(Hitung.jatuhTempoBerikutnya(b, sejak: hariIni))
        }
        return tempo.map { TempoBills(bills: b, tempo: $0) }
    }, hariIni: hariIni)
}

/// Pengingat Bills: satu baris per Bills, karena sakelarnya per Bills.
func urutBills(_ semua: [Bills], periode: Periode, hariIni: Date) -> [BarisTempo] {
    urut(semua.map { TempoBills(bills: $0, tempo: $0.tempoTampil(periode, hariIni: hariIni)) }, hariIni: hariIni)
}

/// "Bills" dan "Subs": sama, beda jenis dan ringkasannya.
struct DaftarBills: View {
    @Environment(\.dismiss) private var tutup
    @Query private var semua: [Bills]
    /// Status Lunas dibaca `Hitung` lewat query sendiri; ini yang membuat layar digambar ulang.
    @Query(Hitung.pembayaranTerbaru()) private var bayaran: [Transaksi]
    @Query private var pengaturan: [Pengaturan]
    @State private var dibuka: TempoBills?
    @State private var tambah = false
    @State private var pesan: PesanToast?

    let jenis: JenisBills
    var hariIni = Date.now

    var body: some View {
        let _ = bayaran.count
        let periode = Periode(tanggalMulai: pengaturan.first?.tanggalMulaiPeriode ?? 1, memuat: hariIni)
        let daftar = semua.filter { $0.jenis == jenis }
        let baris = urutTagihan(daftar, periode: periode, hariIni: hariIni, berikutnya: true)
        HalamanIsian(jenis.nama, kembali: { tutup() }) {
            if daftar.isEmpty {
                EmptyState(
                    ikon: jenis.ikon, judul: "Belum ada \(jenis.nama)",
                    isi: "Tambahkan \(jenis == .bills ? "tagihan rutin" : "langganan") supaya diingatkan sehari sebelum jatuh tempo.")
                .containerRelativeFrame(.vertical) { tinggi, _ in tinggi * 0.8 }
            } else {
                ringkasan(daftar, periode)
                LazyVStack(spacing: 0) {
                    ForEach(baris, id: \.item.id) { b in
                        Button { dibuka = b.item } label: { kartu(b, pemisah: b.item.id != baris.last?.item.id) }
                            .buttonStyle(.baris)
                    }
                }
                .permukaan(Warna.card, elevasi: .satu)
            }
        } aksi: {
            Button("Tambah \(jenis.nama)") { tambah = true }.buttonStyle(.utama)
        }
        .detailBills($dibuka, hariIni: hariIni)
        .navigationDestination(isPresented: $tambah) { FormBills(jenis: jenis, hariIni: hariIni) { pesan = $0 } }
        .toast($pesan)
    }

    private func ringkasan(_ daftar: [Bills], _ periode: Periode) -> KartuRingkasan {
        if jenis == .bills {
            return KartuRingkasan(
                label: "Belum dibayar Periode ini",
                nilai: Rupiah.teks(Hitung.billsBelumLunas(daftar, di: periode, hariIni: hariIni)), keterangan: periode.label)
        }
        let perBulan = daftar.reduce(0) { $0 + ($1.ulang == .tahunan ? $1.nominal / 12 : $1.nominal) }
        return KartuRingkasan(
            label: "Total per bulan", nilai: Rupiah.teks(perBulan), keterangan: "\(daftar.count) langganan")
    }

    private func kartu(_ b: BarisTempo, pemisah: Bool) -> BarisTransaksi {
        let item = b.item
        var baris = BarisTransaksi(
            ikon: item.bills.jenis.ikon, judul: item.bills.nama, subjudul: Tanggal.tanpaHari(item.tempo),
            nominal: Rupiah.teks(item.bills.nominal), warna: Warna.teksPrimary, pemisah: pemisah)
        baris.lencana = b.status.lencana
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
        let nama = b.jenis.nama
        do {
            try KelolaBills.hapus(b, context)
            billsBerubah()
            pesan = PesanToast("\(nama) dihapus", nada: .info)
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}

private struct DetailBills: View {
    @Environment(\.dismiss) private var tutup
    @Environment(\.modelContext) private var context
    @Environment(\.billsBerubah) private var billsBerubah
    @Query private var pengaturan: [Pengaturan]
    @State private var edit = false
    @State private var dialog = false
    @State private var dilihat: Transaksi?
    @State private var pesan: PesanToast?
    let bills: Bills
    let tempoDibuka: Date
    let hariIni: Date
    let hapus: () -> Void

    var body: some View {
        let periode = Periode(tanggalMulai: pengaturan.first?.tanggalMulaiPeriode ?? 1, memuat: hariIni)
        // Tetap di bulan tempo yang diketuk; tanggalnya mengikuti bila Bills-nya diubah.
        let tempo = Hitung.jatuhTempo(bills, di: Periode(tanggalMulai: 1, memuat: tempoDibuka)).first
            ?? bills.tempoTampil(periode, hariIni: hariIni)
        let status = Hitung.statusBills(bills, jatuhTempo: tempo, hariIni: hariIni)
        let riwayat = bills.pembayaran.sorted { $0.tanggal > $1.tanggal }
        HalamanIsian("Detail \(bills.jenis.nama)", kembali: { tutup() }) {
            VStack(alignment: .leading, spacing: Spasi.s2) {
                Text(bills.nama).gaya(.label, Warna.teksSecondary)
                Text(Rupiah.teks(bills.nominal)).gaya(.display, Warna.pengeluaran)
                    .lineLimit(1).minimumScaleFactor(0.4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            KartuBaris {
                baris("Jatuh tempo", Tanggal.tanpaHari(tempo))
                baris("Ulang", bills.ulang.nama)
                baris("Pocket pembayar", bills.pocket?.nama)
                baris("Kategori", bills.kategori?.nama)
                baris("Status", status.lencana.teks)
                BarisSakelar("Pengingat H-1", nyala: Binding(get: { bills.pengingat }, set: ingatkan))
            }
            Text("Riwayat pembayaran").gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 0) {
                if riwayat.isEmpty {
                    Text("Belum ada pembayaran").gaya(.body, Warna.teksSecondary)
                        .frame(maxWidth: .infinity, minHeight: 62)
                }
                ForEach(riwayat) { t in
                    Button { dilihat = t } label: {
                        BarisTransaksi(t, denganTanggal: true, pemisah: t !== riwayat.last)
                    }
                    .buttonStyle(.baris)
                }
            }
            .permukaan(Warna.card, elevasi: .satu)
        } kanan: {
            TombolIkon(ikon: "edit", label: "Edit \(bills.jenis.nama)") { edit = true }
            TombolIkon(ikon: "trash", label: "Hapus \(bills.jenis.nama)") { dialog = true }
        } aksi: {
            if status != .lunas {
                Button("Tandai lunas") { lunas(tempo) }.buttonStyle(.utama)
            }
        }
        .lapisan(dialog) {
            Dialog(
                "Hapus \(bills.nama)?",
                isi: "\(bills.jenis.nama) ini tidak diingatkan lagi. Transaksi yang sudah tercatat tetap ada.",
                bahaya: true
            ) {
                Button("Batal") { dialog = false }.buttonStyle(.kedua)
                Button("Hapus") {
                    Getar.hapus()
                    hapus()
                }.buttonStyle(.utama)
            }
        }
        .navigationDestination(isPresented: $edit) {
            FormBills(jenis: bills.jenis, ubah: bills, tempo: tempo, hariIni: hariIni) { pesan = $0 }
        }
        .detailTransaksi($dilihat)
        .toast($pesan)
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

    private func lunas(_ tempo: Date) {
        do {
            try KelolaBills.tandaiLunas(bills, jatuhTempo: tempo, tanggal: Jam.sekarang(), context)
            billsBerubah()
            pesan = PesanToast("\(bills.jenis.nama) ditandai lunas")
        } catch {
            // Pocket atau Kategori-nya sudah dihapus: isi lagi lewat Edit.
            if error is GalatBills { edit = true } else {
                pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
            }
        }
    }
}

extension Ulang {
    fileprivate var nama: String {
        switch self {
        case .harian: "Tiap hari"
        case .mingguan: "Tiap minggu"
        case .bulanan: "Tiap bulan"
        case .tahunan: "Tiap tahun"
        }
    }
}

struct FormBills: View {
    private enum Lembar: Int, Identifiable {
        case tanggal, pocket, kategori
        var id: Int { rawValue }
    }

    @Environment(\.dismiss) private var tutup
    @Environment(\.modelContext) private var context
    @Environment(\.billsBerubah) private var billsBerubah
    @State private var nama: String
    @State private var nominal: Int?
    @State private var tempo: Date
    @State private var ulang: Ulang
    @State private var pocket: Pocket?
    @State private var kategori: Kategori?
    @State private var pengingat: Bool
    @State private var lembar: Lembar?
    @State private var galat: GalatBills?
    @State private var pesan: PesanToast?

    let jenis: JenisBills
    let ubah: Bills?
    /// Disimpan sebagai state: hari atau Periode bisa berganti selagi form terbuka.
    @State private var tempoAwal: Date
    let tersimpan: (PesanToast) -> Void

    init(
        jenis: JenisBills, ubah: Bills? = nil, tempo: Date? = nil, hariIni: Date,
        tersimpan: @escaping (PesanToast) -> Void
    ) {
        self.jenis = jenis
        self.ubah = ubah
        _tempoAwal = State(initialValue: tempo ?? hariIni)
        self.tersimpan = tersimpan
        _nama = State(initialValue: ubah?.nama ?? "")
        _nominal = State(initialValue: ubah?.nominal)
        _tempo = State(initialValue: tempo ?? hariIni)
        _ulang = State(initialValue: ubah?.ulang ?? .bulanan)
        _pocket = State(initialValue: ubah?.pocket)
        _kategori = State(initialValue: ubah?.kategori)
        _pengingat = State(initialValue: ubah?.pengingat ?? true)
    }

    var body: some View {
        HalamanIsian("\(ubah == nil ? "Tambah" : "Edit") \(jenis.nama)", kembali: { tutup() }) {
            KartuBaris {
                BarisTeks("Nama", contoh: "Nama", teks: $nama, pemisah: true, galat: galat == .namaKosong)
                BarisNominal("Nominal", nilai: $nominal, pemisah: true)
                tombol("Jatuh tempo", Tanggal.tanpaHari(tempo), .tanggal)
                BarisPilih("Ulang", pilihan: Ulang.allCases, nilai: $ulang, pemisah: true) { $0.nama }
                tombol("Pocket pembayar", pocket?.nama ?? "Pilih Pocket", .pocket)
                tombol("Kategori", kategori?.nama ?? "Pilih Kategori", .kategori)
                BarisSakelar("Ingatkan H-1", nyala: $pengingat)
            }
        } aksi: {
            Button("Simpan", action: simpan).buttonStyle(.utama).tunggu(kurang)
        }
        .lembar(item: $lembar) { isiLembar($0) }
        .onChange(of: nama) { galat = nil }
        .onChange(of: galat) { if galat != nil { Getar.galat() } }
        .toast($pesan)
    }

    private func tombol(_ label: String, _ nilai: String, _ buka: Lembar) -> some View {
        Button { lembar = buka } label: { BarisIsian(label, nilai: nilai, pemisah: true) }
            .buttonStyle(.baris)
    }

    @ViewBuilder private func isiLembar(_ lembarnya: Lembar) -> some View {
        switch lembarnya {
        case .tanggal:
            LembarTanggal(tempo, hanyaTanggal: true) { tempo = $0; lembar = nil }
        case .pocket:
            LembarPocket(terpilih: pocket) { pocket = $0; lembar = nil }
        case .kategori:
            LembarKategori(jenis: .pengeluaran, terpilih: kategori) { kategori = $0; lembar = nil }
        }
    }

    private var kurang: String? {
        if nama.trimmingCharacters(in: .whitespaces).isEmpty { return "Isi Nama dulu." }
        if (nominal ?? 0) == 0 { return "Isi Nominal dulu." }
        if pocket == nil { return "Pilih Pocket dulu." }
        return kategori == nil ? "Pilih Kategori dulu." : nil
    }

    private func simpan() {
        let isian = IsianBills(
            jenis: jenis, nama: nama, nominal: nominal ?? 0, jatuhTempoPertama: tempo, ulang: ulang,
            pocket: pocket, kategori: kategori, pengingat: pengingat)
        do {
            try KelolaBills.simpan(isian, ke: ubah, tempoDiedit: tempoAwal, context)
            billsBerubah()
            tersimpan(PesanToast("\(jenis.nama) tersimpan"))
            tutup()
        } catch let salah as GalatBills {
            galat = salah
            switch salah {
            case .namaKosong: pesan = PesanToast("Isi nama dulu.", nada: .bahaya)
            case .nominalKosong: pesan = PesanToast("Isi nominal dulu.", nada: .bahaya)
            case .pocketKosong: lembar = .pocket
            case .kategoriKosong: lembar = .kategori
            case .setiapTidakSah: pesan = PesanToast("Setiap harus 1 sampai 365.", nada: .bahaya)
            }
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}

/// Tab "Bills" di Stats.
struct BillsStats: View {
    @Query private var semua: [Bills]
    /// Status Lunas dibaca `Hitung` lewat query sendiri; ini yang membuat layar digambar ulang.
    @Query(Hitung.pembayaranTerbaru()) private var bayaran: [Transaksi]
    @State private var tambah = false
    @Binding var dibuka: TempoBills?
    @Binding var pesan: PesanToast?

    let periode: Periode
    let hariIni: Date

    var body: some View {
        let _ = bayaran.count
        let baris = urutTagihan(semua, periode: periode, hariIni: hariIni, berikutnya: false)
        VStack(spacing: Spasi.s8) {
            Text("Bills").gaya(.subtitle).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if baris.isEmpty {
                EmptyState(
                    ikon: "bills", judul: semua.isEmpty ? "Belum ada Bills" : "Tidak ada Bills",
                    isi: semua.isEmpty
                        ? "Tambahkan tagihan rutin supaya diingatkan sehari sebelum jatuh tempo."
                        : "Tidak ada yang jatuh tempo di Periode ini.")
            }
            LazyVStack(spacing: 0) {
                ForEach(baris, id: \.item.id) { b in
                    Button { dibuka = b.item } label: { kartu(b) }.buttonStyle(.baris)
                        .overlay(alignment: .bottom) {
                            if b.item.id != baris.last?.item.id { Warna.pemisah.frame(height: 1) }
                        }
                }
            }
            Button("Tambah") { tambah = true }.buttonStyle(.kedua).accessibilityLabel("Tambah Bills")
        }
        .padding(Spasi.s12)
        .permukaan(Warna.card, elevasi: .satu)
        .navigationDestination(isPresented: $tambah) { FormBills(jenis: .bills, hariIni: hariIni) { pesan = $0 } }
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
        return HStack(spacing: Spasi.s12) {
            Ubin(ikon: item.bills.jenis.ikon, ukuran: .baris)
            VStack(alignment: .leading, spacing: Spasi.s2) {
                Text(item.bills.nama).gaya(.body)
                Text(Tanggal.tanpaHari(item.tempo)).gaya(.label, Warna.teksSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: Spasi.s2) {
                Text(JenisTransaksi.pengeluaran.teks(item.bills.nominal)).gaya(.body, Warna.pengeluaran)
                Text(keterangan).gaya(.label, Warna.teksSecondary)
            }
        }
        .padding(.vertical, Spasi.s8)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
