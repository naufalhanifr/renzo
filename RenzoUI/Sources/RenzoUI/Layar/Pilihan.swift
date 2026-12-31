import RenzoCore
import SwiftData
import SwiftUI

/// "Pilih Pocket": dipakai kartu konfirmasi dan form.
struct LembarPocket: View {
    @Query(filter: #Predicate<Pocket> { !$0.disembunyikan && !$0.dihapus }, sort: \Pocket.urutan) private var pocket: [Pocket]
    var judul = "Pilih Pocket"
    var terpilih: Pocket?
    var kecuali: Pocket?
    /// Pocket milik app untuk kartu dari app dengan beberapa Pocket; `nil` berarti semua.
    var boleh: [Pocket]?
    /// Diisi bila kantong di notifikasinya boleh dilewati: menambah baris paling bawah "Tidak Ada di Renzo".
    var tidakAda: (() -> Void)?
    let pilih: (Pocket) -> Void
    @State private var tambah = false

    var body: some View {
        let daftar = pocket.filter { $0 !== kecuali && boleh?.contains($0) != false }
        LembarDaftar(judul: judul, sasaran: terpilih?.id) {
            ForEach(daftar) { p in
                BarisPocket(pocket: p, terpilih: p === terpilih, terakhir: p === daftar.last && tidakAda == nil) { pilih(p) }
                    .id(p.id)
            }
            // Tanpa pilihan lain (misalnya Transfer dengan satu Pocket), lembarnya tidak boleh buntu.
            if daftar.isEmpty {
                BarisLembar(terakhir: tidakAda == nil) { tambah = true } isi: { Text("Tambah Pocket").gaya(.body) }
            }
            if let tidakAda {
                BarisLembar(terakhir: true, aksi: tidakAda) { Text("Tidak Ada di Renzo").gaya(.body) }
            }
        }
        .halaman(tampil: $tambah) { _ in TambahPocket() }
        // Pocket baru sedang diisi di atas lembar ini.
        .preference(key: IsianBelumDisimpan.self, value: tambah)
    }
}

/// Nama Pocket dan saldonya; saldo ikut tersembunyi bila disembunyikan di tab Pocket.
struct BarisPocket: View {
    @Query private var pengaturan: [Pengaturan]
    let pocket: Pocket
    var terpilih = false
    var terakhir = false
    let aksi: () -> Void

    var body: some View {
        let sembunyi = pengaturan.first?.saldoDisembunyikan ?? false
        let saldo = sembunyi ? "Rp ••••••" : Rupiah.teks(Hitung.saldo(pocket))
        BarisLembar(terpilih: terpilih, terakhir: terakhir, aksi: aksi) {
            Tumpuk(jarak: Spasi.s12) {
                Text(pocket.nama).gaya(terpilih ? .bodyMedium : .body).frame(maxWidth: .infinity, alignment: .leading)
                Text(saldo).gaya(.bodyMedium).nominalUtuh()
            }
        }
        .accessibilityLabel("\(pocket.nama), \(sembunyi ? "saldo disembunyikan" : saldo)")
    }
}

extension Kategori {
    /// Kategori-nya sendiri, atau induk dari sub.
    var utama: Kategori { induk ?? self }
    fileprivate var palingBawah: Bool { bawaan || nama.caseInsensitiveCompare("Lainnya") == .orderedSame }
}

extension [Kategori] {
    /// Urutan daftar Kategori dan sub: A–Z, "Lainnya" selalu paling bawah.
    var urutPilihan: [Kategori] {
        sorted {
            let (a, b) = ($0.palingBawah, $1.palingBawah)
            if a != b { return b }
            return $0.nama.compare($1.nama, options: .caseInsensitive, locale: Locale(identifier: "id_ID"))
                == .orderedAscending
        }
    }
}

/// Baris "Kategori" dan "Sub Kategori" di form, sama seperti popup dan Detail. Baris sub hanya ada bila Kategorinya
/// punya sub aktif. `buka(true)`: lembarnya langsung di daftar sub.
struct BarisKategori: View {
    let kategori: Kategori?
    let buka: (_ sub: Bool) -> Void

    var body: some View {
        baris("Kategori", kategori?.utama.nama ?? "Pilih Kategori", sub: false, kosong: kategori == nil)
        if let kategori, !kategori.utama.subAktif.isEmpty {
            baris("Sub Kategori", kategori.induk == nil ? "Pilih Sub Kategori" : kategori.nama, sub: true, kosong: kategori.induk == nil)
        }
    }

    private func baris(_ label: String, _ nilai: String, sub: Bool, kosong: Bool) -> some View {
        Button { buka(sub) } label: { BarisIsian(label, nilai: nilai, pemisah: true, kosong: kosong) }
            .buttonStyle(.baris)
    }
}

/// "Pilih Kategori": urut nama, yang disarankan ditandai di ujung kanan. Kategori yang punya sub membuka
/// daftar sub-nya, kecuali bila sub-nya hanya satu (langsung terisi).
struct LembarKategori: View {
    @Query private var semua: [Kategori]
    var judul = "Pilih Kategori"
    let jenis: JenisKategori
    let terpilih: Kategori?
    /// Tebakan untuk transaksi ini, bukan pilihan user sendiri.
    var saran: Kategori?
    /// Ditaruh paling atas; tidak mengisi apa pun.
    var atas: [Kategori] = []
    var sertakan: (Kategori) -> Bool = { _ in true }
    /// Mode Budget: Kategori bersub selalu membuka daftarnya, dengan "Semua <Kategori>" bila ini `true`.
    var utuh: ((Kategori) -> Bool)?
    /// Kategori yang daftar sub-nya sedang terbuka.
    @State var induk: Kategori?
    let pilih: (Kategori) -> Void

    var body: some View {
        let urut = (induk?.subAktif.filter(sertakan) ?? semua.filter { $0.jenis == jenis && $0.induk == nil && !$0.dihapus && sertakan($0) })
            .urutPilihan
        let depan = atas.filter { a in urut.contains { $0 === a } }
        let daftar = depan + urut.filter { k in !depan.contains { $0 === k } }
        LembarDaftar(judul: induk?.nama ?? judul, sasaran: (induk == nil ? terpilih?.utama : terpilih)?.id) {
            if let induk, utuh?(induk) == true {
                BarisLembar(terakhir: daftar.isEmpty) { pilih(induk) } isi: { Text("Semua \(induk.nama)").gaya(.body) }
            }
            ForEach(daftar) { k in
                let dipilih = k === terpilih || induk == nil && k === terpilih?.utama
                BarisLembar(terpilih: dipilih, terakhir: k === daftar.last) { buka(k) } isi: {
                    HStack(spacing: Spasi.s12) {
                        Ubin(ikon: k.ikon, ukuran: .baris).accessibilityHidden(true)
                        // Huruf sangat besar: labelnya turun ke bawah nama, tidak mendesaknya.
                        Tumpuk(jarak: Spasi.s12) {
                            Text(k.nama).gaya(dipilih ? .bodyMedium : .body)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if k === saran || induk == nil && k === saran?.utama {
                                Text("Rekomendasi").gaya(.label, Warna.teksSecondary)
                                    .nominalUtuh().layoutPriority(1)
                            }
                        }
                    }
                }
                .id(k.id)
            }
            if induk != nil {
                Button("Kembali") { induk = nil }.buttonStyle(.kedua).padding(.top, Spasi.s12)
            }
        }
        .id(induk?.id)
    }

    private func buka(_ k: Kategori) {
        let sub = k.subAktif
        if induk != nil || sub.isEmpty { return pilih(k) }
        if sub.count == 1, utuh == nil { return pilih(sub[0]) }
        induk = k
    }
}

/// Pemilih tanggal dan jam bawaan iOS.
struct LembarTanggal: View {
    @State private var tanggal: Date
    @State private var awal: Date
    let simpan: (Date) -> Void

    var komponen: DatePickerComponents = [.date, .hourAndMinute]

    init(_ tanggal: Date, hanyaTanggal: Bool = false, simpan: @escaping (Date) -> Void) {
        if hanyaTanggal { komponen = .date }
        _tanggal = State(initialValue: tanggal)
        _awal = State(initialValue: tanggal)
        self.simpan = simpan
    }

    var body: some View {
        VStack(spacing: Spasi.s12) {
            // Transaksi tidak boleh di masa depan; jatuh tempo Bills (tanggal saja) boleh.
            DatePicker(
                "Tanggal", selection: $tanggal,
                in: komponen == .date ? .distantPast ... .distantFuture : Pencatat.tanggalAwal ... Date.now,
                displayedComponents: komponen)
                .datePickerStyle(.graphical)
                .tint(Warna.aksi)
                .environment(\.calendar, .renzo)
                .environment(\.locale, Locale(identifier: "id_ID"))
            AreaBawah(luber: Spasi.s16) { Button("Simpan") { simpan(tanggal) }.buttonStyle(.utama) }
        }
        .preference(key: IsianBelumDisimpan.self, value: tanggal != awal)
    }
}

/// Pengeluaran yang di-Refund.
struct LembarPengeluaranAsal: View {
    @Query(sort: \Transaksi.tanggal, order: .reverse) private var semua: [Transaksi]
    let pilih: (Transaksi) -> Void

    var body: some View {
        let daftar = semua.filter { $0.jenis == .pengeluaran }.prefix(20)
        LembarDaftar(judul: "Pengeluaran Asal") {
            if daftar.isEmpty {
                Text("Belum ada Pengeluaran.").gaya(.body, Warna.teksSecondary)
            }
            ForEach(daftar) { t in
                BarisLembar(terakhir: t === daftar.last) { pilih(t) } isi: {
                    Tumpuk(jarak: Spasi.s12) {
                        VStack(alignment: .leading, spacing: Spasi.s2) {
                            Text(t.judul).gaya(.body).kataUtuh(t.judul)
                            Text(Tanggal.lengkap(t.tanggal)).gaya(.label, Warna.teksSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(t.jenis.teks(t.nominal)).gaya(.bodyMedium, t.jenis.warna).nominalUtuh()
                    }
                }
            }
        }
    }
}

/// Susunan yang turun ke baris baru bila lebarnya habis.
struct Alir: Layout {
    let jarak: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lebar = proposal.width ?? .infinity
        return CGSize(width: proposal.width ?? 0, height: susun(subviews, lebar).tinggi)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, titik) in zip(subviews, susun(subviews, bounds.width).titik) {
            view.place(
                at: CGPoint(x: bounds.minX + titik.x, y: bounds.minY + titik.y),
                proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func susun(_ subviews: Subviews, _ lebar: CGFloat) -> (titik: [CGPoint], tinggi: CGFloat) {
        var titik: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, baris: CGFloat = 0
        for view in subviews {
            let ukuran = view.sizeThatFits(ProposedViewSize(width: lebar, height: nil))
            if x > 0, x + ukuran.width > lebar {
                x = 0
                y += baris + jarak
                baris = 0
            }
            titik.append(CGPoint(x: x, y: y))
            x += ukuran.width + jarak
            baris = max(baris, ukuran.height)
        }
        return (titik, y + baris)
    }
}
