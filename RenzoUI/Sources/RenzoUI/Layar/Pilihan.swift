import RenzoCore
import SwiftData
import SwiftUI

/// "Pilih Pocket": dipakai kartu konfirmasi dan form.
struct LembarPocket: View {
    @Query(filter: #Predicate<Pocket> { !$0.disembunyikan }, sort: \Pocket.urutan) private var pocket: [Pocket]
    var judul = "Pilih Pocket"
    var kecuali: Pocket?
    let pilih: (Pocket) -> Void
    @State private var tambah = false

    var body: some View {
        let daftar = pocket.filter { $0 !== kecuali }
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text(judul).gaya(.subtitle).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(daftar) { p in
                    Button { Getar.pilih(); pilih(p) } label: { BarisIsian(p.nama, nilai: Rupiah.teks(Hitung.saldo(p))) }
                        .buttonStyle(.baris)
                }
                // Tanpa pilihan lain (misalnya Transfer dengan satu Pocket), lembarnya tidak boleh buntu.
                if daftar.isEmpty {
                    Button { tambah = true } label: { BarisIsian("Tambah Pocket", nilai: "") }
                        .buttonStyle(.baris)
                }
            }
        }
        .fullScreenCover(isPresented: $tambah) { TambahPocket() }
    }
}

/// "Pilih Kategori" dengan saran di urutan pertama.
struct LembarKategori: View {
    @Query(sort: \Kategori.urutan) private var semua: [Kategori]
    let jenis: JenisKategori
    let terpilih: Kategori?
    let pilih: (Kategori) -> Void

    var body: some View {
        var daftar = semua.filter { $0.jenis == jenis }
        if let i = daftar.firstIndex(where: { $0 === terpilih }) { daftar.insert(daftar.remove(at: i), at: 0) }
        return VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("Pilih Kategori").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            if terpilih != nil { Text("Disarankan").gaya(.label, Warna.teksSecondary) }
            Alir(jarak: Spasi.s8) {
                ForEach(daftar) { k in
                    ChipKategori(k.nama, ikon: k.ikon, terpilih: k === terpilih) { pilih(k) }
                }
            }
        }
    }
}

/// Pemilih tanggal dan jam bawaan iOS.
struct LembarTanggal: View {
    @State private var tanggal: Date
    let simpan: (Date) -> Void

    var komponen: DatePickerComponents = [.date, .hourAndMinute]

    init(_ tanggal: Date, hanyaTanggal: Bool = false, simpan: @escaping (Date) -> Void) {
        if hanyaTanggal { komponen = .date }
        _tanggal = State(initialValue: tanggal)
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
            Button("Simpan") { simpan(tanggal) }.buttonStyle(.utama)
        }
    }
}

/// Pengeluaran yang di-Refund.
struct LembarPengeluaranAsal: View {
    @Query(sort: \Transaksi.tanggal, order: .reverse) private var semua: [Transaksi]
    let pilih: (Transaksi) -> Void

    var body: some View {
        let daftar = semua.filter { $0.jenis == .pengeluaran }.prefix(20)
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("Pengeluaran asal").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            if daftar.isEmpty {
                Text("Belum ada Pengeluaran.").gaya(.body, Warna.teksSecondary)
            }
            VStack(spacing: 0) {
                ForEach(daftar) { t in
                    Button { Getar.pilih(); pilih(t) } label: {
                        BarisTransaksi(
                            ikon: t.kategori?.ikon ?? "katLainnya", judul: t.judul, subjudul: Tanggal.lengkap(t.tanggal),
                            nominal: t.jenis.teks(t.nominal), warna: t.jenis.warna)
                    }
                    .buttonStyle(.baris)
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
