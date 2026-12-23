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

    private static func susun<T: AnyObject>(
        _ daftar: [T], wajib: (T) -> Bool, kunci: (T) -> (dipakai: Date, urutan: Int)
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
