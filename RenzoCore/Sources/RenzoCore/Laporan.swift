import Foundation

/// Dipakai Stats dan Cari.
extension Hitung {
    /// Total per Kategori di Periode itu, terbesar dulu. Aturan refund sama dengan `total`.
    /// Per Kategori; sub dijumlahkan ke Kategorinya.
    public static func perKategori(
        _ transaksi: [Transaksi], jenis: JenisKategori, di periode: Periode
    ) -> [(kategori: Kategori, total: Int)] {
        jumlahKategori(transaksi, jenis, periode) { $0.induk ?? $0 }
    }

    /// Rincian satu Kategori per sub. Catatan lama yang belum bersub muncul sebagai Kategori itu sendiri.
    public static func perSub(
        _ transaksi: [Transaksi], di induk: Kategori, periode: Periode
    ) -> [(kategori: Kategori, total: Int)] {
        jumlahKategori(transaksi, induk.jenis, periode) { ($0.induk ?? $0).id == induk.id ? $0 : nil }
    }

    private static func jumlahKategori(
        _ transaksi: [Transaksi], _ jenis: JenisKategori, _ periode: Periode, kunci: (Kategori) -> Kategori?
    ) -> [(kategori: Kategori, total: Int)] {
        var jumlah: [UUID: (kategori: Kategori, total: Int)] = [:]
        for t in transaksi {
            let asal = t.jenis == .refund ? t.refundDari?.kategori : t.kategori
            guard let asal, asal.jenis == jenis, let kategori = kunci(asal) else { continue }
            let hasil = total([t], di: periode)
            jumlah[kategori.id, default: (kategori, 0)].total +=
                jenis == .pemasukan ? hasil.pemasukan : hasil.pengeluaran
        }
        return jumlah.values.filter { $0.total > 0 }
            .sorted { ($0.total, $1.kategori.urutan) > ($1.total, $0.kategori.urutan) }
    }

    /// Transaksi satu Kategori (dengan sub-nya) atau satu sub, termasuk refund-nya. Terbaru dulu.
    public static func milik(_ kategori: Kategori, di transaksi: [Transaksi]) -> [Transaksi] {
        transaksi.filter { t in
            let asal = t.jenis == .refund ? t.refundDari?.kategori : t.kategori
            return asal?.id == kategori.id || asal?.induk?.id == kategori.id
        }
        .sorted { $0.tanggal > $1.tanggal }
    }

    /// Cari dari Judul, Kategori, Pocket, atau nominal, di semua Periode. Terbaru dulu.
    public static func cari(_ kata: String, di transaksi: [Transaksi]) -> [Transaksi] {
        let kata = kata.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kata.isEmpty else { return [] }
        // "Rp 45.000" dan "45000" sama-sama mencari nominal.
        let angka = kata.filter { !"Rp. ".contains($0) }
        let nominal = !angka.isEmpty && angka.allSatisfy(\.isNumber) ? angka : nil
        return transaksi.filter { t in
            [t.judul, t.kategori?.nama, t.kategori?.induk?.nama, t.pocket?.nama, t.pocketTujuan?.nama]
                .contains { $0?.localizedStandardContains(kata) == true }
                || nominal.map { String(t.nominal.magnitude).contains($0) } == true
        }
        .sorted { $0.tanggal > $1.tanggal }
    }
}
