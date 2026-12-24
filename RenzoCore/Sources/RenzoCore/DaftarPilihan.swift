import Foundation

/// Isi pilihan di kartu sistem, yang tingginya terbatas: urut dari yang paling baru dipakai, paling banyak 12.
public enum DaftarPilihan {
    static let batas = 12

    public static func pocket(_ daftar: [Pocket], terpilih: UUID?) -> (isi: [Pocket], adaLain: Bool) {
        susun(daftar, wajib: { $0.id == terpilih }) {
            (($0.transaksi + $0.transferMasuk).map(\.tanggal).max() ?? .distantPast, $0.urutan)
        }
    }

    /// Saran di urutan pertama. "Lainnya" selalu ikut dan selalu paling bawah, juga saat terpilih.
    public static func kategori(_ daftar: [Kategori], terpilih: UUID?) -> (isi: [Kategori], adaLain: Bool) {
        let hasil = susun(daftar.filter(\.bisaDipilih), wajib: { $0.id == terpilih || $0.iniLainnya }) {
            ($0.transaksi.map(\.tanggal).max() ?? .distantPast, $0.urutan)
        }
        var isi = hasil.isi
        if let i = isi.firstIndex(where: { $0.id == terpilih }) { isi.insert(isi.remove(at: i), at: 0) }
        if let i = isi.firstIndex(where: \.iniLainnya) { isi.append(isi.remove(at: i)) }
        return (isi, hasil.adaLain)
    }

    /// Untuk popup: paling sering dipakai 90 hari terakhir dulu, seri memakai urutan bawaan. Sub dihitung ke
    /// Kategorinya.
    public static func urutPemakaian(_ daftar: [Kategori], sekarang: Date = .now) -> [Kategori] {
        let awal = sekarang.addingTimeInterval(-90 * 86_400)
        let berkunci = daftar.map { k in
            (isi: k, kali: ([k] + k.sub).reduce(0) { $0 + $1.transaksi.count { $0.tanggal >= awal } })
        }
        return berkunci.sorted { a, b in a.kali != b.kali ? a.kali > b.kali : a.isi.urutan < b.isi.urutan }.map(\.isi)
    }

    /// Pocket yang paling baru dipakai dulu.
    public static func urutPocket(_ daftar: [Pocket]) -> [Pocket] {
        susun(daftar, batas: .max, wajib: { _ in false }) {
            (($0.transaksi + $0.transferMasuk).map(\.tanggal).max() ?? .distantPast, $0.urutan)
        }.isi
    }

    /// Kartu iOS tidak bisa digulir: sampai enam tampil semua, selain itu lima per halaman lalu "Lain", berputar.
    public static func halaman<T>(_ daftar: [T], ke: Int, muat: Int = 6) -> (isi: [T], adaLain: Bool) {
        guard daftar.count > muat else { return (daftar, false) }
        let per = muat - 1
        let jumlah = (daftar.count + per - 1) / per
        return (Array(daftar.dropFirst(ke % jumlah * per).prefix(per)), true)
    }

    private static func susun<T: AnyObject>(
        _ daftar: [T], batas: Int = DaftarPilihan.batas, wajib: (T) -> Bool, kunci: (T) -> (dipakai: Date, urutan: Int)
    ) -> (isi: [T], adaLain: Bool) {
        let berkunci: [(isi: T, dipakai: Date, urutan: Int)] = daftar.map {
            let k = kunci($0)
            return ($0, k.dipakai, k.urutan)
        }
        let terurut = berkunci.sorted { a, b in
            if a.dipakai != b.dipakai { return a.dipakai > b.dipakai }
            return a.urutan < b.urutan
        }
        let urut = terurut.map(\.isi)
        var sisa = batas - urut.filter(wajib).count
        let isi = urut.filter {
            if wajib($0) { return true }
            sisa -= 1
            return sisa >= 0
        }
        return (isi, urut.count > isi.count)
    }
}
