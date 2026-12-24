import RenzoCore
import SwiftData
import SwiftUI

/// Transaksi satu sub di satu Periode. `kategori` adalah Kategori induknya sendiri untuk catatan tanpa sub.
struct KelompokSub: Identifiable {
    let kategori: Kategori
    let total: Int
    let transaksi: [Transaksi]
    var id: UUID { kategori.id }

    /// Tiap Transaksi yang dihitung Stats masuk tepat satu kelompok, jadi jumlah `total`-nya sama dengan Stats.
    /// Kelompok bertotal nol (habis di-Refund) tetap ada. Terbesar dulu, isinya terbaru dulu.
    static func susun(_ transaksi: [Transaksi], di induk: Kategori, periode: Periode) -> [KelompokSub] {
        let dihitung = Hitung.milik(induk, di: transaksi).filter { t in
            switch t.jenis {
            case .pengeluaran: induk.jenis == .pengeluaran && periode.memuat(t.tanggal)
            // Refund ikut Periode Pengeluaran asalnya.
            case .refund: induk.jenis == .pengeluaran && t.refundDari.map { periode.memuat($0.tanggal) } == true
            case .pemasukan: induk.jenis == .pemasukan && periode.memuat(t.tanggal)
            case .transfer, .penyesuaian: false
            }
        }
        // `milik` sudah urut terbaru dulu, dan pengelompokan mempertahankannya.
        return Dictionary(grouping: dihitung) { t in (t.jenis == .refund ? t.refundDari?.kategori : t.kategori)! }
            .map { kategori, isi in
                let total = Hitung.total(isi, di: periode)
                return KelompokSub(
                    kategori: kategori, total: induk.jenis == .pemasukan ? total.pemasukan : total.pengeluaran,
                    transaksi: isi)
            }
            .sorted { ($0.total, $1.kategori.urutan) > ($1.total, $0.kategori.urutan) }
    }
}

/// Satu Kategori di satu Periode, dibuka dari Stats: pembagian per sub di atas, Transaksinya di bawah.
struct DetailKategori: View {
    @Environment(\.dismiss) private var tutup
    @Query private var transaksi: [Transaksi]
    @State private var dipilih: UUID?
    @State private var dilihat: Transaksi?
    let induk: Kategori
    let periode: Periode

    var body: some View {
        let kelompok = KelompokSub.susun(transaksi.filter { !$0.terhapus }, di: induk, periode: periode)
        let jumlah = kelompok.reduce(0) { $0 + $1.total }
        let persen = { (nilai: Int) in Int((Double(nilai) / Double(max(1, jumlah)) * 100).rounded()) }
        // Sub yang dipilih bisa jadi kosong sesudah Transaksinya diubah atau dihapus: kembali ke semua.
        let pilihan = kelompok.first { $0.id == dipilih }
        // Dua warna pertama hampir sama: bila cukup tiga, dipakai yang berjauhan.
        let warna = kelompok.count <= 3 ? [warnaBagian[0], warnaBagian[3], warnaBagian[5]] : warnaBagian
        HalamanIsian(nama(induk), kembali: { tutup() }) {
            Text("\(periode.pendek) \(String(Calendar.renzo.component(.year, from: periode.selesai)))")
                .gaya(.label, Warna.teksSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: Spasi.s12) {
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(
                        pilihan.map { "\(nama($0.kategori)) · \(persen($0.total))%" }
                            ?? "Total \(induk.jenis == .pemasukan ? "Pemasukan" : "Pengeluaran")"
                    )
                    .gaya(.label, Warna.teksSecondary)
                    Text(Rupiah.teks(pilihan?.total ?? jumlah)).gaya(.title).lineLimit(1).minimumScaleFactor(0.5)
                }
                .accessibilityElement(children: .combine)
                if !kelompok.isEmpty {
                    BatangBagian(
                        nilai: kelompok.map(\.total),
                        terpilih: kelompok.firstIndex { $0.id == pilihan?.id }, warna: warna)
                    VStack(spacing: 0) {
                        ForEach(Array(kelompok.enumerated()), id: \.element.id) { i, k in
                            barisSub(k, warna: warna[min(i, warna.count - 1)], persen: persen(k.total), terpilih: k.id == pilihan?.id)
                                .overlay(alignment: .bottom) { if i < kelompok.count - 1 { Warna.pemisah.frame(height: 1) } }
                        }
                    }
                }
            }
            .padding(Spasi.s12)
            .permukaan(Warna.card, elevasi: .satu)
            ForEach(pilihan.map { [$0] } ?? kelompok) { k in
                Tumpuk {
                    Text(nama(k.kategori)).gaya(.bodyMedium).frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(k.transaksi.count) transaksi").gaya(.label, Warna.teksSecondary)
                }
                .padding(.top, Spasi.s8)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                LazyVStack(spacing: 0) {
                    ForEach(k.transaksi) { t in
                        if !t.terhapus {
                            Button { dilihat = t } label: {
                                BarisTransaksi(diSub: t, pemisah: t !== k.transaksi.last)
                            }
                            .buttonStyle(.baris)
                        }
                    }
                }
                .permukaan(Warna.card, elevasi: .satu)
            }
        }
        .detailTransaksi($dilihat)
        .onChange(of: pilihan == nil) { if pilihan == nil { dipilih = nil } }
    }

    private func nama(_ k: Kategori) -> String { k.dihapus ? "\(k.nama) · Dihapus" : k.nama }

    private func barisSub(_ k: KelompokSub, warna: Color, persen: Int, terpilih: Bool) -> some View {
        Button {
            Getar.pilih()
            dipilih = terpilih ? nil : k.id
        } label: {
            HStack(spacing: Spasi.s8) {
                Circle().fill(warna).frame(width: 8, height: 8).accessibilityHidden(true)
                Tumpuk {
                    Text(nama(k.kategori)).gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: Spasi.s8) {
                        Text(Rupiah.teks(k.total)).gaya(.body).nominalUtuh()
                        Group {
                            if terpilih {
                                Image(ikon: "close").foregroundStyle(Warna.ikonPrimary).accessibilityHidden(true)
                            } else {
                                Text("\(persen)%").gaya(.label, Warna.teksSecondary)
                            }
                        }
                        .frame(minWidth: 36, alignment: .trailing)
                    }
                    // Nominal dapat lebarnya dulu; nama yang turun baris, bukan angkanya.
                    .layoutPriority(1)
                }
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.baris)
        .accessibilityAddTraits(terpilih ? .isSelected : [])
    }
}
