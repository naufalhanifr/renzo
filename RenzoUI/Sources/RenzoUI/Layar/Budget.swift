import RenzoCore
import SwiftData
import SwiftUI

/// Halaman "Budget" dari pintasan Home.
struct LayarBudget: View {
    @Environment(\.dismiss) private var tutup
    @Query private var pengaturan: [Pengaturan]
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var diam
    @Query private var budget: [Budget]
    @Query private var transaksi: [Transaksi]
    @State private var atur = false
    @State private var diubah: Kategori?
    @State private var pesan: PesanToast?
    /// Awal Periode yang dipilih; `nil` berarti Periode berjalan.
    @State private var dipilih: Date?
    @State private var pilihPeriode = false

    let hariIni: Date

    var body: some View {
        let tanggalMulai = pengaturan.first?.tanggalMulaiPeriode ?? 1
        let semua = Periode.daftar(transaksi, tanggalMulai: tanggalMulai, hariIni: hariIni)
        let periode = Periode(tanggalMulai: tanggalMulai, memuat: dipilih ?? hariIni)
        let baris = budget.compactMap { b in
            b.kategori.map { (kategori: $0, batas: b.nominal, terpakai: Hitung.pemakaianBudget(b, transaksi, di: periode)) }
        }
        let (batas, terpakai) = Hitung.totalBudget(budget, transaksi, di: periode)
        HalamanIsian("Budget", kembali: { tutup() }) {
            PilPeriode(semua: semua, periode: periode, dipilih: $dipilih, lembar: $pilihPeriode)
            if baris.isEmpty {
                EmptyState(ikon: "budget", judul: "Belum Ada Budget", isi: "Beri batas Pengeluaran per Kategori.")
            } else {
                ringkasan(terpakai, batas, periode)
                daftar(baris)
            }
        } aksi: {
            Button(baris.isEmpty ? "Atur Budget" : "Tambah Budget") { atur = true }.buttonStyle(.utama)
        }
        .toast($pesan)
        .bottomSheet(tampil: $pilihPeriode) {
            LembarPeriode(daftar: semua, terpilih: periode) {
                dipilih = $0.mulai
                pilihPeriode = false
            }
        }
        .navigationDestination(isPresented: $atur) { AturBudget { pesan = $0 } }
        .navigationDestination(item: $diubah) { k in
            NominalBudget(kategori: k, awal: k.budget?.nominal) { nominal in
                do {
                    try KelolaBudget.atur(k, nominal: nominal, context)
                    pesan = nominal == 0
                        ? toastHapus("Budget dihapus", context, tampil: { pesan = $0 }) : PesanToast("Budget tersimpan")
                } catch {
                    pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
                }
            }
        }
    }

    private func ringkasan(_ terpakai: Int, _ batas: Int, _ periode: Periode) -> some View {
        let sisaHari = Calendar.renzo.dateComponents(
            [.day], from: Calendar.renzo.startOfDay(for: hariIni), to: periode.selesai).day!
        return VStack(spacing: Spasi.s12) {
            judul("Budget", periode.memuat(hariIni) ? "\(sisaHari) hari lagi" : periode.pendek)
            Tumpuk(sejajar: .top) {
                angka("Terpakai", Rupiah.teks(terpakai))
                angka("Total Budget", Rupiah.teks(batas))
                angka("Sisa", Rupiah.teks(batas - terpakai), terpakai > batas ? Warna.bahaya : Warna.pemasukan)
            }
            garisPakai(terpakai, batas)
        }
        .padding(Spasi.s12)
        .permukaan(Warna.card, elevasi: .satu)
    }

    private func daftar(_ baris: [(kategori: Kategori, batas: Int, terpakai: Int)]) -> some View {
        let susunan = susunBudget(baris, kategori: \.kategori) {
            ($0.terpakai, $1.kategori.urutan) > ($1.terpakai, $0.kategori.urutan)
        }
        return VStack(spacing: 0) {
            judul("Per Kategori", "\(baris.count) Budget")
            LazyVStack(spacing: 0) {
                ForEach(susunan, id: \.isi.kategori.id) { b, menjorok in
                    let lewat = b.terpakai > b.batas
                    Button { diubah = b.kategori } label: {
                        VStack(spacing: Spasi.s8) {
                            HStack(spacing: Spasi.s12) {
                                Ubin(ikon: b.kategori.ikon, ukuran: .baris, warna: lewat ? Warna.bahaya : Warna.ikonPrimary)
                                // Huruf sangat besar: lencananya turun, supaya nominal dan namanya tidak terbelah.
                                Tumpuk(jarak: Spasi.s12) {
                                    VStack(alignment: .leading, spacing: Spasi.s2) {
                                        Text(menjorok ? b.kategori.nama : b.kategori.jalur).gaya(.body)
                                        Text(
                                            "Rp \(Rupiah.ringkas(b.terpakai, desimal: 2)) / \(Rupiah.ringkas(b.batas, desimal: 2)) · \(lewat ? "lebih" : "sisa") \(Rupiah.teks(abs(b.batas - b.terpakai)))"
                                                .rpUtuh
                                        )
                                        .gaya(.label, lewat ? Warna.bahaya : Warna.teksSecondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    if lewat { Lencana(teks: "Lewat", nada: .bahaya, ikon: "danger") }
                                }
                            }
                            garisPakai(b.terpakai, b.batas)
                        }
                        .padding(.vertical, Spasi.s12)
                        .padding(.leading, menjorok ? Spasi.s24 * 2 : 0)
                        .contentShape(.rect)
                        .accessibilityElement(children: .combine)
                    }
                    .buttonStyle(.baris)
                    .overlay(alignment: .bottom) {
                        if b.kategori.id != susunan.last?.isi.kategori.id { Warna.pemisah.frame(height: 1) }
                    }
                }
            }
        }
        .padding(Spasi.s12)
        .permukaan(Warna.card, elevasi: .satu)
    }

    private func judul(_ judul: String, _ keterangan: String) -> some View {
        Tumpuk {
            Text(judul).gaya(.subtitle).accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spasi.s8)
            Text(keterangan).gaya(.body, Warna.teksSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func angka(_ label: String, _ nilai: String, _ warna: Color = Warna.teksPrimary) -> some View {
        VStack(alignment: .leading, spacing: Spasi.s2) {
            Text(label).gaya(.label, Warna.teksSecondary)
            Text(nilai).gaya(.body, warna).lineLimit(1).minimumScaleFactor(0.5).angkaBergerak(nilai)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func garisPakai(_ terpakai: Int, _ batas: Int) -> some View {
        let rasio = min(1, max(0, CGFloat(terpakai) / CGFloat(max(1, batas))))
        return Tumbuh("budget") { tumbuh in
            GeometryReader { ruang in
                (terpakai > batas ? Warna.bahaya : Warna.aksi)
                    .frame(width: ruang.size.width * (tumbuh ? rasio : 0))
                    .clipShape(.capsule)
                    .animation(diam ? nil : Gerak.pindah, value: rasio)
            }
        }
        .frame(height: 8)
        .background(Warna.subtle, in: .capsule)
        .accessibilityHidden(true)
    }
}

/// "Atur Budget": perubahannya baru disimpan lewat "Simpan".
private struct AturBudget: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @Query(sort: \Kategori.urutan) private var semua: [Kategori]
    @State private var draf: [UUID: Int] = [:]
    @State private var pilih = false
    @State private var dipilih: Kategori?
    @State private var diubah: Kategori?
    @State private var pesan: PesanToast?
    let tersimpan: @MainActor (PesanToast?) -> Void

    var body: some View {
        let pengeluaran = semua.filter { $0.jenis == .pengeluaran && !$0.dihapus }
        let berbatas = susunBudget(pengeluaran.filter { nilai($0) > 0 }, kategori: { $0 }) {
            (nilai($0), $1.urutan) > (nilai($1), $0.urutan)
        }.map(\.isi)
        HalamanIsian("Atur Budget", kembali: { tutup() }) {
            Text(
                "Batas Pengeluaran per Kategori dalam satu Periode. Saat Periode berganti, Budget berlaku lagi dengan nilai sama."
            )
            .gaya(.body, Warna.teksSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !berbatas.isEmpty {
                KartuBaris {
                    ForEach(berbatas) { k in
                        Button { diubah = k } label: {
                            BarisIsian(k.jalur, nilai: Rupiah.teks(nilai(k)), pemisah: k !== berbatas.last)
                        }
                        .buttonStyle(.baris)
                    }
                }
            }
        } aksi: {
            if berbatas.count < pengeluaran.count {
                Button("Tambah Budget") { pilih = true }.buttonStyle(.kedua)
            }
            Button("Simpan", action: simpan).buttonStyle(.utama)
        }
        .lembar(tampil: $pilih, selesai: { (diubah, dipilih) = (dipilih, nil) }) {
            LembarKategori(
                judul: "Tambah Kategori ke Budget", jenis: .pengeluaran, terpilih: nil,
                sertakan: { k in nilai(k) == 0 || k.subAktif.contains { nilai($0) == 0 } }, utuh: { nilai($0) == 0 }
            ) {
                dipilih = $0
                pilih = false
            }
        }
        .navigationDestination(item: $diubah) { k in
            NominalBudget(kategori: k, awal: nilai(k) > 0 ? nilai(k) : nil) { draf[k.id] = $0 }
        }
        .toast($pesan)
    }

    private func nilai(_ k: Kategori) -> Int { draf[k.id] ?? k.budget?.nominal ?? 0 }

    private func simpan() {
        do {
            let dihapus = semua.contains { draf[$0.id] == 0 && $0.budget != nil }
            for k in semua where draf[k.id] != nil { try KelolaBudget.atur(k, nominal: nilai(k), context) }
            // Undo hanya untuk penghapusan terakhir, seperti di layar lain.
            tersimpan(
                dihapus
                    ? toastHapus("Budget dihapus", context, tampil: tersimpan) : PesanToast("Budget tersimpan"))
            tutup()
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}

/// Nominal Budget satu Kategori. `simpan(0)` berarti dihapus.
private struct NominalBudget: View {
    @Environment(\.dismiss) private var tutup
    @State private var nominal: Int?
    @State private var dialog = false
    @State private var galat: String?
    let kategori: Kategori
    let awal: Int?
    let simpan: (Int) -> Void

    init(kategori: Kategori, awal: Int?, simpan: @escaping (Int) -> Void) {
        self.kategori = kategori
        self.awal = awal
        self.simpan = simpan
        _nominal = State(initialValue: awal)
    }

    var body: some View {
        VStack(spacing: 0) {
            HeaderHalaman("Budget \(kategori.namaBudget)", kembali: { tutup() }) {
                if awal != nil { TombolIkon(ikon: "trash", label: "Hapus Budget") { dialog = true } }
            }
            ScrollView {
                NominalBesar(nilai: nominal, galat: galat).padding(.vertical, Spasi.s12)
            }
            .scrollBounceBehavior(.basedOnSize)
            Keypad(nilai: $nominal)
                .padding(.horizontal, Spasi.s16)
                .padding(.bottom, Spasi.s12)
            AreaBawah {
                Button("Simpan") {
                    guard let nominal, nominal > 0 else { return galat = "Isi nominal dulu." }
                    simpan(nominal)
                    tutup()
                }
                .buttonStyle(.utama)
                .tunggu((nominal ?? 0) == 0 ? "Isi Nominal dulu." : nil)
            }
        }
        .sampaiDasar()
        .background(Warna.page)
        .onChange(of: nominal) { galat = nil }
        .onChange(of: galat) { if galat != nil { Getar.galat() } }
        .lapisan(dialog) {
            Dialog(
                "Hapus Budget \(kategori.namaBudget)?", isi: "\(kategori.namaBudget) tidak punya batas lagi. Transaksinya tetap ada.",
                bahaya: true
            ) {
                Button("Batal") { dialog = false }.buttonStyle(.kedua)
                Button("Hapus") {
                    Getar.hapus()
                    simpan(0)
                    tutup()
                }
                .buttonStyle(.utama)
            }
        }
    }
}

extension Kategori {
    /// Sub "Lainnya" memakai jalurnya, supaya tidak terbaca sebagai Budget Kategorinya.
    fileprivate var namaBudget: String { induk != nil && nama == "Lainnya" ? jalur : nama }
}

/// Budget sub tepat di bawah Budget Kategorinya; sub yang Kategorinya tanpa Budget berdiri sendiri.
private func susunBudget<T>(_ daftar: [T], kategori: (T) -> Kategori, urut: (T, T) -> Bool) -> [(isi: T, menjorok: Bool)] {
    let ada = Set(daftar.map { kategori($0).id })
    let urutan = daftar.sorted(by: urut)
    return urutan.filter { !(kategori($0).induk.map { ada.contains($0.id) } ?? false) }.flatMap { atas in
        [(atas, false)] + urutan.filter { kategori($0).induk?.id == kategori(atas).id }.map { ($0, true) }
    }
}
