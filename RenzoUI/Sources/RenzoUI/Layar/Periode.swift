import RenzoCore
import SwiftUI

extension Periode {
    /// Dari Periode yang memuat `hariIni` mundur sampai Transaksi paling lama; terbaru dulu.
    static func daftar(_ transaksi: [Transaksi], tanggalMulai: Int, hariIni: Date) -> [Periode] {
        var daftar = [Periode(tanggalMulai: tanggalMulai, memuat: hariIni)]
        // Batas bawah: tanggal ngawur dari file cadangan tidak boleh membuat app macet.
        let paling = max(transaksi.map(\.tanggal).min() ?? hariIni, Pencatat.tanggalAwal)
        while paling < daftar.last!.mulai {
            daftar.append(Periode(tanggalMulai: tanggalMulai, memuat: daftar.last!.mulai.addingTimeInterval(-1)))
        }
        return daftar
    }
}

/// Lembar "Pilih Periode".
struct LembarPeriode: View {
    let daftar: [Periode]
    let terpilih: Periode
    let pilih: (Periode) -> Void

    var body: some View {
        LembarDaftar(judul: "Pilih Periode", sasaran: terpilih) {
            ForEach(daftar, id: \.self) { p in
                BarisLembar(terpilih: p == terpilih, terakhir: p == daftar.last) { pilih(p) } isi: {
                    Text(p.label).gaya(p == terpilih ? .bodyMedium : .body)
                }
                .id(p)
            }
        }
    }
}

/// Tampilan "Monthly": satu baris per Periode.
struct RiwayatBulanan: View {
    let transaksi: [Transaksi]
    let daftar: [Periode]
    let pilih: (Periode) -> Void

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(daftar, id: \.self) { p in
                let total = Hitung.total(transaksi, di: p)
                Button { Getar.pilih(); pilih(p) } label: {
                    HStack(spacing: Spasi.s12) {
                        VStack(alignment: .leading, spacing: Spasi.s2) {
                            Text(p.label).gaya(.bodyMedium)
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: Spasi.s8) { nominal(total) }
                                VStack(alignment: .leading, spacing: Spasi.s2) { nominal(total) }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary)
                    }
                    .padding(Spasi.s12)
                    .overlay(alignment: .bottom) {
                        if p != daftar.last { Garis() }
                    }
                    .contentShape(.rect)
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(.baris)
            }
        }
        .permukaan(Warna.card, elevasi: .satu)
    }

    @ViewBuilder private func nominal(_ total: Hitung.Total) -> some View {
        Text(JenisTransaksi.pemasukan.teks(total.pemasukan)).gaya(.label, Warna.pemasukan)
        Text(JenisTransaksi.pengeluaran.teks(total.pengeluaran)).gaya(.label, Warna.pengeluaran)
    }
}

/// Tampilan "Calendar": hari-hari satu Periode, dan riwayat tanggal yang diketuk di bawahnya.
struct RiwayatKalender: View {
    let periode: Periode
    let riwayat: [RiwayatHari]
    let hariIni: Date
    let buka: (PerluDicek) -> Void
    let lihat: (Transaksi) -> Void
    @Binding var diketuk: Date?
    @Environment(\.accessibilityReduceMotion) private var diam

    private let kalender = Calendar.renzo

    var body: some View {
        let awal = kalender.startOfDay(for: periode.memuat(hariIni) ? hariIni : periode.selesai)
        // Pilihan dari Periode lain tidak dipakai lagi.
        let terpilih = diketuk.flatMap { periode.memuat($0) ? $0 : nil } ?? awal
        let perHari = Dictionary(uniqueKeysWithValues: riwayat.map { ($0.id, $0) })
        VStack(spacing: Spasi.s12) {
            KisiKalender(periode: periode, perHari: perHari, terpilih: terpilih) { diketuk = $0 }
                .padding(Spasi.s16)
                .permukaan(Warna.card, elevasi: .satu)
            // Isi hari yang baru pudar masuk.
            Group {
                if let hari = perHari[terpilih] {
                    KartuHari(hari: hari, buka: buka, lihat: lihat)
                } else {
                    HeaderHari(hari: Tanggal.hari(terpilih), masuk: nil, keluar: nil)
                        .permukaan(Warna.card, elevasi: .satu)
                }
            }
            .id(terpilih)
            .transition(.ganti)
            // Baris yang dihapus memudar dan sisanya menutup celah.
            .animation(diam ? nil : Gerak.pindah, value: perHari[terpilih]?.baris.map(\.id))
        }
    }

}

/// Hari-hari satu Periode dengan Pemasukan dan Pengeluarannya.
struct KisiKalender: View {
    let periode: Periode
    let perHari: [Date: RiwayatHari]
    let terpilih: Date?
    let pilih: (Date) -> Void

    private let kalender = Calendar.renzo

    var body: some View {
        // Minggu dimulai hari Senin.
        let geser = (kalender.component(.weekday, from: periode.mulai) + 5) % 7
        let jumlah = kalender.dateComponents([.day], from: periode.mulai, to: periode.batas).day!
        let sel = (-geser..<(geser + jumlah + 6) / 7 * 7 - geser).map {
            kalender.date(byAdding: .day, value: $0, to: periode.mulai)!
        }
        // 7 × 44 + 6 × 3 = 326 pada layar 390.
        let kolom = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)
        return VStack(spacing: Spasi.s8) {
            LazyVGrid(columns: kolom) {
                ForEach(["Sen", "Sel", "Rab", "Kam", "Jum", "Sab", "Min"], id: \.self) { nama in
                    Text(nama).gaya(.label, Warna.teksSecondary).lineLimit(1).minimumScaleFactor(0.5)
                }
            }
            .accessibilityHidden(true)
            LazyVGrid(columns: kolom, spacing: Spasi.s4) {
                ForEach(sel, id: \.self) { tanggal in
                    tombol(tanggal, perHari[tanggal], terpilih: tanggal == terpilih)
                }
            }
        }
        // Tujuh kolom tidak muat di ukuran huruf terbesar; nominal terpotong lebih buruk daripada huruf dibatasi.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func tombol(_ tanggal: Date, _ hari: RiwayatHari?, terpilih: Bool) -> some View {
        let didalam = periode.memuat(tanggal)
        let masuk = hari.flatMap { $0.masuk == 0 ? nil : "+" + Rupiah.ringkas($0.masuk) }
        let keluar = hari.flatMap { $0.keluar == 0 ? nil : Rupiah.ringkas(-$0.keluar) }
        return Button { pilih(tanggal) } label: {
            VStack(spacing: 0) {
                Text("\(kalender.component(.day, from: tanggal))")
                    .gaya(.label, didalam ? Warna.teksPrimary : Warna.teksTertiary)
                if let masuk { Text(masuk).gaya(.kecil, Warna.pemasukan) }
                if let keluar { Text(keluar).gaya(.kecil, Warna.pengeluaran) }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity, alignment: .top)
            .background {
                if terpilih {
                    Color.clear.permukaan(Warna.subtle, radius: Radius.isi, garis: Warna.aksi)
                        .transition(.opacity.animation(Gerak.pudar))
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.baris)
        .disabled(!didalam)
        .accessibilityLabel(
            [Tanggal.hari(tanggal), masuk.map { "masuk \($0)" }, keluar.map { "keluar \($0)" }]
                .compactMap(\.self).joined(separator: ", "))
        .accessibilityAddTraits(terpilih ? .isSelected : [])
    }
}
