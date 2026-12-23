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
        .sorted { ($0.terpakai, $1.kategori.urutan) > ($1.terpakai, $0.kategori.urutan) }
        let terpakai = baris.reduce(0) { $0 + $1.terpakai }
        let batas = baris.reduce(0) { $0 + $1.batas }
        HalamanIsian("Budget", kembali: { tutup() }) {
            PilPeriode(semua: semua, periode: periode, dipilih: $dipilih, lembar: $pilihPeriode)
            if baris.isEmpty {
                EmptyState(ikon: "budget", judul: "Belum ada Budget", isi: "Beri batas Pengeluaran per Kategori.")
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
                    pesan = nominal == 0 ? PesanToast("Budget dihapus", nada: .info) : PesanToast("Budget tersimpan")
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
                angka("Total budget", Rupiah.teks(batas))
                angka("Sisa", Rupiah.teks(batas - terpakai), terpakai > batas ? Warna.bahaya : Warna.pemasukan)
            }
            garisPakai(terpakai, batas)
        }
        .padding(Spasi.s12)
        .permukaan(Warna.card, elevasi: .satu)
    }

    private func daftar(_ baris: [(kategori: Kategori, batas: Int, terpakai: Int)]) -> some View {
        VStack(spacing: 0) {
            judul("Per Kategori", "\(baris.count) Budget")
            LazyVStack(spacing: 0) {
                ForEach(baris, id: \.kategori.id) { b in
                    let lewat = b.terpakai > b.batas
                    Button { diubah = b.kategori } label: {
                        VStack(spacing: Spasi.s8) {
                            HStack(spacing: Spasi.s12) {
                                Ubin(ikon: b.kategori.ikon, ukuran: .baris, warna: lewat ? Warna.bahaya : Warna.ikonPrimary)
                                VStack(alignment: .leading, spacing: Spasi.s2) {
                                    Text(b.kategori.nama).gaya(.body)
                                    Text(
                                        "Rp \(Rupiah.ringkas(b.terpakai, desimal: 2)) / \(Rupiah.ringkas(b.batas, desimal: 2)) · \(lewat ? "lebih" : "sisa") \(Rupiah.teks(abs(b.batas - b.terpakai)))"
                                            .rpUtuh
                                    )
                                    .gaya(.label, lewat ? Warna.bahaya : Warna.teksSecondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if lewat { Lencana(teks: "Lewat", nada: .bahaya, ikon: "danger") }
                            }
                            garisPakai(b.terpakai, b.batas)
                        }
                        .padding(.vertical, Spasi.s12)
                        .contentShape(.rect)
                        .accessibilityElement(children: .combine)
                    }
                    .buttonStyle(.baris)
                    .overlay(alignment: .bottom) { Warna.pemisah.frame(height: 1) }
                }
            }
        }
        .padding(Spasi.s12)
        .permukaan(Warna.card, elevasi: .satu)
    }

    private func judul(_ judul: String, _ keterangan: String) -> some View {
        HStack {
            Text(judul).gaya(.subtitle).accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spasi.s8)
            Text(keterangan).gaya(.body, Warna.teksSecondary)
        }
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
    let tersimpan: (PesanToast) -> Void

    var body: some View {
        let pengeluaran = semua.filter { $0.jenis == .pengeluaran }
        let berbatas = pengeluaran.filter { nilai($0) > 0 }.sorted { (nilai($0), $1.urutan) > (nilai($1), $0.urutan) }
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
                            BarisIsian(k.nama, nilai: Rupiah.teks(nilai(k)), pemisah: k !== berbatas.last)
                        }
                        .buttonStyle(.baris)
                    }
                }
            }
        } aksi: {
            if berbatas.count < pengeluaran.count {
                Button("Tambah Kategori") { pilih = true }.buttonStyle(.kedua)
            }
            Button("Simpan", action: simpan).buttonStyle(.utama)
        }
        .lembar(tampil: $pilih, selesai: { (diubah, dipilih) = (dipilih, nil) }) {
                VStack(alignment: .leading, spacing: Spasi.s12) {
                    Text("Tambah Kategori ke Budget").gaya(.subtitle).accessibilityAddTraits(.isHeader)
                    Alir(jarak: Spasi.s8) {
                        ForEach(pengeluaran.filter { nilai($0) == 0 }) { k in
                            ChipKategori(k.nama, ikon: k.ikon, terpilih: false) {
                                dipilih = k
                                pilih = false
                            }
                        }
                    }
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
            for k in semua where draf[k.id] != nil { try KelolaBudget.atur(k, nominal: nilai(k), context) }
            tersimpan(PesanToast("Budget tersimpan"))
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
            HeaderHalaman("Budget \(kategori.nama)", kembali: { tutup() }) {
                if awal != nil { TombolIkon(ikon: "trash", label: "Hapus Budget") { dialog = true } }
            }
            ScrollView {
                NominalBesar(nilai: nominal, galat: galat).padding(.vertical, Spasi.s12)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: Spasi.s12) {
                Keypad(nilai: $nominal)
                Button("Simpan") {
                    guard let nominal, nominal > 0 else { return galat = "Isi nominal dulu." }
                    simpan(nominal)
                    tutup()
                }
                .buttonStyle(.utama)
                .tunggu((nominal ?? 0) == 0 ? "Isi Nominal dulu." : nil)
            }
            .padding(.horizontal, Spasi.s16)
            .padding(.bottom, Spasi.s12)
        }
        .background(Warna.page)
        .onChange(of: nominal) { galat = nil }
        .onChange(of: galat) { if galat != nil { Getar.galat() } }
        .lapisan(dialog) {
            Dialog(
                "Hapus Budget \(kategori.nama)?", isi: "\(kategori.nama) tidak punya batas lagi. Transaksinya tetap ada.",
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
