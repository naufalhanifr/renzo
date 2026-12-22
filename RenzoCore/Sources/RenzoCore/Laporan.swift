import Foundation

/// Dipakai Stats dan Cari.
extension Hitung {
    /// Total per Kategori di Periode itu, terbesar dulu. Aturan refund sama dengan `total`.
    public static func perKategori(
        _ transaksi: [Transaksi], jenis: JenisKategori, di periode: Periode
    ) -> [(kategori: Kategori, total: Int)] {
        var jumlah: [UUID: (kategori: Kategori, total: Int)] = [:]
        for t in transaksi {
            let kategori = t.jenis == .refund ? t.refundDari?.kategori : t.kategori
            guard let kategori, kategori.jenis == jenis else { continue }
            let hasil = total([t], di: periode)
            jumlah[kategori.id, default: (kategori, 0)].total +=
                jenis == .pemasukan ? hasil.pemasukan : hasil.pengeluaran
        }
        return jumlah.values.filter { $0.total > 0 }
            .sorted { ($0.total, $1.kategori.urutan) > ($1.total, $0.kategori.urutan) }
    }

    /// Cari dari Judul, Kategori, Pocket, atau nominal, di semua Periode. Terbaru dulu.
    public static func cari(_ kata: String, di transaksi: [Transaksi]) -> [Transaksi] {
        let kata = kata.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kata.isEmpty else { return [] }
        // "Rp 45.000" dan "45000" sama-sama mencari nominal.
        let angka = kata.filter { !"Rp. ".contains($0) }
        let nominal = !angka.isEmpty && angka.allSatisfy(\.isNumber) ? angka : nil
        return transaksi.filter { t in
            [t.judul, t.kategori?.nama, t.pocket?.nama, t.pocketTujuan?.nama]
                .contains { $0?.localizedStandardContains(kata) == true }
                || nominal.map { String(t.nominal.magnitude).contains($0) } == true
        }
        .sorted { $0.tanggal > $1.tanggal }
    }
}
