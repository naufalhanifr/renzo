import Foundation
import SwiftData

/// Daftar pesanan "Dari Struk"; bentuknya sama dengan JSON di `StrukSplit.pesanan`.
public struct PesananSplit: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable {
        public struct Pemesan: Codable, Equatable, Sendable {
            /// `BagianSplit.id`, atau `IsiBagian.id` untuk orang yang belum disimpan.
            public var bagian: UUID
            public var porsi: Int
            public init(bagian: UUID, porsi: Int = 1) { (self.bagian, self.porsi) = (bagian, porsi) }
        }
        public var nama: String
        public var jumlah: Int
        /// Harga satuan.
        public var harga: Int
        public var pemesan: [Pemesan]
        public init(nama: String, jumlah: Int = 1, harga: Int, pemesan: [Pemesan] = []) {
            (self.nama, self.jumlah, self.harga, self.pemesan) = (nama, jumlah, harga, pemesan)
        }
    }
    public var item: [Item]
    public var pajak: Int
    public var layanan: Int
    public var diskon: Int
    public init(item: [Item], pajak: Int = 0, layanan: Int = 0, diskon: Int = 0) {
        (self.item, self.pajak, self.layanan, self.diskon) = (item, pajak, layanan, diskon)
    }
}

/// `nil` pada `OrangSplit.status` berarti baris "Saya", yang tidak ditagih.
public enum StatusBagian: Equatable, Sendable { case belumBayar, kurang, lunas, lebih, diikhlaskan }

public struct OrangSplit: Identifiable {
    public let id: UUID
    public let nama: String
    /// Bagiannya.
    public let nominal: Int
    public let saya: Bool
    public let urutan: Int
    public let dibayar: Int
    public let status: StatusBagian?
    /// Pocket penerima pembayaran terbarunya.
    public let pocket: Pocket?
    /// Yang masih ditagih; 0 untuk "Saya" dan yang diikhlaskan.
    public var sisa: Int { saya || status == .diikhlaskan ? 0 : max(0, nominal - dibayar) }
}

public struct RingkasanSplit: Identifiable {
    public var id: UUID { transaksi.id }
    public let transaksi: Transaksi
    /// Urut `urutan`, termasuk "Saya".
    public let orang: [OrangSplit]

    private var teman: [OrangSplit] { orang.filter { !$0.saya } }
    /// "2 dari 3 sudah bayar": yang diikhlaskan tidak ikut kedua angka, yang Kurang belum dihitung.
    public var sudahBayar: Int { teman.count { $0.status == .lunas || $0.status == .lebih } }
    public var perluBayar: Int { teman.count { $0.status != .diikhlaskan } }
    public var lunas: Bool { belumKembali == 0 }
    public var belumKembali: Int { orang.reduce(0) { $0 + $1.sisa } }
    public var sudahKembali: Int { teman.reduce(0) { $0 + $1.dibayar } }
    /// Jumlah tagihan teman; yang diikhlaskan hanya dihitung sebesar yang sudah ia bayar.
    public var ditagih: Int {
        teman.reduce(0) { $0 + ($1.status == .diikhlaskan ? min($1.dibayar, $1.nominal) : $1.nominal) }
    }
    public var lebih: Int { teman.reduce(0) { $0 + max(0, $1.dibayar - $1.nominal) } }
    /// Split hanya bisa dihapus bila belum ada yang membayar.
    public var bisaDihapus: Bool { sudahKembali == 0 }
    /// Yang masih dihitung pengeluaran: nominal dikurangi Refund toko dan uang kembali, paling rendah 0.
    public var pengeluaran: Int { max(0, transaksi.nominal - Pencatat.totalRefund(transaksi)) }
}

/// Split Bill: pembagian, status, dan ringkasan. Semua angka dihitung, tidak ada yang disimpan.
public enum SplitBill {
    // MARK: Pembagian

    /// Sisa rupiah ke elemen pertama, yaitu pemilik.
    public static func bagiRata(total: Int, orang: Int) -> [Int] {
        guard orang > 0 else { return [] }
        var hasil = Array(repeating: total / orang, count: orang)
        hasil[0] += total % orang
        return hasil
    }

    /// Habis dibagi 1 sampai 16, jadi pembagian porsi yang lazim tidak kehilangan pecahan.
    private static let skala = 720_720

    /// Bagian tiap id di `orang`, sebanding besar pesanannya terhadap `total` (nominal Transaksi), jadi pajak,
    /// layanan, dan diskon ikut. `saya` menerima sisanya. `nil` bila ada pesanan tanpa pemesan, pemesan yang tidak
    /// ada di `orang`, atau angka yang tidak masuk akal.
    public static func dariStruk(total: Int, pesanan: PesananSplit, orang: [UUID], saya: UUID) -> [UUID: Int]? {
        guard (0...Rupiah.maksimum).contains(total), orang.contains(saya), !pesanan.item.isEmpty else { return nil }
        var besar: [UUID: Int] = [:]
        var semua = 0
        for item in pesanan.item {
            let (nilai, luap) = item.jumlah.multipliedReportingOverflow(by: item.harga)
            guard item.jumlah > 0, item.harga >= 0, !luap, nilai <= Rupiah.maksimum * 10 - semua,
                !item.pemesan.isEmpty,
                item.pemesan.allSatisfy({ (1...100_000).contains($0.porsi) && orang.contains($0.bagian) })
            else { return nil }
            semua += nilai
            let porsi = item.pemesan.reduce(0) { $0 + $1.porsi }
            for p in item.pemesan { besar[p.bagian, default: 0] += kaliBagi(nilai * skala, p.porsi, porsi) }
        }
        guard semua > 0 else { return nil }
        var hasil = Dictionary(uniqueKeysWithValues: Set(orang).map { ($0, 0) })
        for (id, ukuran) in besar { hasil[id] = kaliBagi(total, ukuran, semua * skala) }
        hasil[saya]! += total - hasil.values.reduce(0, +)
        return hasil
    }

    /// `a × b / c` dibulatkan ke bawah tanpa meluap di tengah.
    private static func kaliBagi(_ a: Int, _ b: Int, _ c: Int) -> Int {
        c.dividingFullWidth(a.multipliedFullWidth(by: b)).quotient
    }

    // MARK: Ringkasan
    // Menerima baris dari `@Query` supaya layar digambar ulang saat datanya berubah.

    /// `nil` bila Transaksi ini tidak punya split. `bagian` boleh berisi baris Transaksi lain.
    public static func ringkasan(_ transaksi: Transaksi, _ bagian: [BagianSplit]) -> RingkasanSplit? {
        let id = transaksi.id
        let milik = bagian.filter { $0.transaksi == id }
        guard !milik.isEmpty else { return nil }
        let bayar = pembayaran(milik, transaksi)
        return RingkasanSplit(
            transaksi: transaksi,
            orang: milik.sorted { ($0.urutan, $0.dibuat) < ($1.urutan, $1.dibuat) }.map { orang($0, bayar[$0.id] ?? []) })
    }

    /// Semua split yang Transaksinya ada: yang belum lunas dulu, di tiap kelompok yang terbaru di atas.
    public static func daftar(_ transaksi: [Transaksi], _ bagian: [BagianSplit]) -> [RingkasanSplit] {
        let milik = Dictionary(grouping: bagian, by: \.transaksi)
        return transaksi.compactMap { t in milik[t.id].flatMap { ringkasan(t, $0) } }
            .sorted { a, b in
                a.lunas != b.lunas ? b.lunas : a.transaksi.tanggal > b.transaksi.tanggal
            }
    }

    /// Nama teman yang pernah dipakai, satu ejaan per nama, yang terbaru di atas.
    public static func namaDiingat(_ bagian: [BagianSplit]) -> [String] {
        var sudah: Set<String> = []
        return bagian.filter { !$0.saya }.sorted { $0.dibuat > $1.dibuat }.map(\.nama)
            .filter { sudah.insert(kunci($0)).inserted }
    }

    /// Ejaan yang dianggap sama: huruf besar kecil dan spasi di ujung diabaikan.
    static func kunci(_ nama: String) -> String {
        nama.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Pembayaran orang ini: Refund Transaksinya yang id-nya tercatat di barisnya.
    static func pembayaran(_ b: BagianSplit, _ asal: Transaksi) -> [Transaksi] {
        pembayaran([b], asal)[b.id] ?? []
    }

    /// Sama, untuk banyak orang satu Pengeluaran sekaligus (kuncinya `BagianSplit.id`): Refund-nya dibaca sekali.
    static func pembayaran(_ baris: [BagianSplit], _ asal: Transaksi) -> [UUID: [Transaksi]] {
        var pemilik: [UUID: [UUID]] = [:]
        for b in baris { for id in Set(b.pembayaran) { pemilik[id, default: []].append(b.id) } }
        var hasil: [UUID: [Transaksi]] = [:]
        if pemilik.isEmpty { return hasil }
        for t in asal.refund { for orang in pemilik[t.id] ?? [] { hasil[orang, default: []].append(t) } }
        return hasil
    }

    private static func orang(_ b: BagianSplit, _ bayar: [Transaksi]) -> OrangSplit {
        let dibayar = bayar.reduce(0) { $0 + $1.nominal }
        let status: StatusBagian? =
            b.saya
            ? nil
            : b.diikhlaskan
                ? .diikhlaskan
                : dibayar == 0 ? .belumBayar : dibayar < b.nominal ? .kurang : dibayar == b.nominal ? .lunas : .lebih
        return OrangSplit(
            id: b.id, nama: b.nama, nominal: b.nominal, saya: b.saya, urutan: b.urutan, dibayar: dibayar,
            status: status, pocket: bayar.max { ($0.tanggal, $0.dibuat) < ($1.tanggal, $1.dibuat) }?.pocket)
    }
}
