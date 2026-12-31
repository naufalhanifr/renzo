import Foundation
import SwiftData

public enum JenisPocket: String, Codable, CaseIterable, Sendable { case tunai, bank, ewallet }
public enum JenisKategori: String, Codable, CaseIterable, Sendable { case pengeluaran, pemasukan }
public enum JenisTransaksi: String, Codable, CaseIterable, Sendable {
    case pengeluaran, pemasukan, transfer, penyesuaian, refund
}
public enum Sumber: String, Codable, CaseIterable, Sendable { case notifikasi, screenshot, struk, manual }
/// `pemasukan`: jadwal uang masuk. Memakai model `Bills` yang sama, jadi ulang, berakhir, status, Undo, dan cadangan
/// tidak ditulis dua kali.
public enum JenisBills: String, Codable, CaseIterable, Sendable { case bills, subs, pemasukan }
public enum Ulang: String, Codable, CaseIterable, Sendable {
    case harian, mingguan, bulanan, tahunan

    /// Harian dan mingguan bisa jatuh tempo beberapa kali sebulan: Lunas dicocokkan per tanggal, bukan per bulan.
    var perTanggal: Bool { self == .harian || self == .mingguan }
}
public enum JenisPemberitahuan: String, Codable, CaseIterable, Sendable {
    case perluDicek, billsBesok, billsTerlewat, tidakTerbaca, tercatat, lunas, dilewati
}

@Model public final class Pocket {
    @Attribute(.unique) public var id: UUID
    public var nama: String
    public var jenis: JenisPocket
    public var saldoAwal: Int
    public var disembunyikan: Bool
    public var urutan: Int
    public var dibuat: Date
    /// Dihapus padahal sudah punya Transaksi: tetap ada untuk Transaksinya. `disembunyikan` tidak berubah, jadi Total
    /// Saldo sama sebelum dan sesudah dihapus (PRD §2 Hapus Pocket).
    public var dihapus: Bool = false
    /// Tampil di daftar dan bisa dipilih: tidak disembunyikan dan tidak dihapus.
    public var bisaDipilih: Bool { !disembunyikan && !dihapus }

    @Relationship(inverse: \Transaksi.pocket) public var transaksi: [Transaksi] = []
    @Relationship(inverse: \Transaksi.pocketTujuan) public var transferMasuk: [Transaksi] = []
    @Relationship(deleteRule: .cascade, inverse: \AplikasiNotifikasi.pocket)
    public var aplikasi: [AplikasiNotifikasi] = []
    // Pasangan relasi, supaya SwiftData mengosongkan rujukan saat Pocket dihapus.
    @Relationship(inverse: \PerluDicek.pocket) var perluDicek: [PerluDicek] = []
    @Relationship(inverse: \PerluDicek.pocketTujuan) var perluDicekTujuan: [PerluDicek] = []
    @Relationship(inverse: \Bills.pocket) var bills: [Bills] = []

    public init(nama: String, jenis: JenisPocket, saldoAwal: Int = 0, urutan: Int = 0) {
        id = UUID()
        self.nama = nama
        self.jenis = jenis
        self.saldoAwal = saldoAwal
        disembunyikan = false
        self.urutan = urutan
        dibuat = .now
    }
}

/// Baris ada berarti app tersambung ke satu Pocket. Satu app boleh punya beberapa baris.
@Model public final class AplikasiNotifikasi {
    @Attribute(.unique) public var namaApp: String
    public var pocket: Pocket?

    /// Nama app. `namaApp` unik di store, jadi sambungan kedua dan seterusnya diberi akhiran Pocket.
    public var app: String { String(namaApp.prefix { $0 != Self.pemisah }) }
    static let pemisah: Character = "\u{1F}"

    static func baris(_ app: String, _ pocket: Pocket, terpakai: inout Set<String>) -> AplikasiNotifikasi {
        let kunci = terpakai.contains(app) ? "\(app)\(pemisah)\(pocket.id.uuidString)" : app
        terpakai.insert(kunci)
        return AplikasiNotifikasi(namaApp: kunci, pocket: pocket)
    }

    public init(namaApp: String, pocket: Pocket) {
        self.namaApp = namaApp
        self.pocket = pocket
    }
}

@Model public final class Kategori {
    @Attribute(.unique) public var id: UUID
    public var nama: String
    public var jenis: JenisKategori
    /// Nama aset di RenzoUI, misalnya "katMakan".
    public var ikon: String
    /// Hanya "Lainnya": tidak bisa dihapus atau diganti nama.
    public var bawaan: Bool
    public var urutan: Int

    @Relationship(inverse: \Transaksi.kategori) public var transaksi: [Transaksi] = []
    @Relationship(deleteRule: .cascade, inverse: \Budget.kategori) public var budget: Budget?
    @Relationship(inverse: \PerluDicek.kategori) var perluDicek: [PerluDicek] = []
    @Relationship(inverse: \Bills.kategori) var bills: [Bills] = []
    /// `nil`: Kategori; selain itu sub dari Kategori itu.
    public var induk: Kategori?
    @Relationship(inverse: \Kategori.induk) public var sub: [Kategori] = []
    /// Tidak bisa dipilih lagi; Transaksinya tetap di sini.
    public var dihapus: Bool = false
    /// "lainnya" atau "admin": penampung dan biaya admin tidak bergantung nama.
    public var tanda: String? = nil

    public init(nama: String, jenis: JenisKategori, ikon: String, bawaan: Bool = false, urutan: Int = 0) {
        id = UUID()
        self.nama = nama
        self.jenis = jenis
        self.ikon = ikon
        self.bawaan = bawaan
        self.urutan = urutan
    }
}

@Model public final class Transaksi {
    #Index<Transaksi>([\.tanggal])

    @Attribute(.unique) public var id: UUID
    public var jenis: JenisTransaksi
    /// Rupiah penuh, selalu positif. Hanya penyesuaian yang boleh negatif.
    public var nominal: Int
    public var judul: String
    public var namaTerbaca: String?
    public var tanggal: Date
    public var pocket: Pocket?
    /// Hanya untuk transfer.
    public var pocketTujuan: Pocket?
    public var kategori: Kategori?
    public var bills: Bills?
    public var jatuhTempoDibayar: Date?
    /// Pengeluaran asal, hanya untuk refund.
    public var refundDari: Transaksi?
    @Relationship(inverse: \Transaksi.refundDari) public var refund: [Transaksi] = []
    @Relationship(inverse: \PerluDicek.refundDari) var perluDicekRefund: [PerluDicek] = []
    public var sumber: Sumber
    /// Sidik teks gambar atau notifikasi asalnya, supaya yang sama tidak masuk dua kali.
    public var sidikGambar: String? = nil
    /// Isi Transaksi saat tercatat otomatis. Tidak sama lagi berarti pemilik sudah mengeditnya.
    public var jejakOtomatis: String? = nil
    /// Transfer ini sudah membuang satu notifikasi pasangannya.
    public var notifikasiDibuang: Bool
    /// Nominal Bills sebelum pembayaran ini mengubahnya, untuk "Lepas dari Bills".
    public var nominalBillsSebelum: Int? = nil
    /// Penyesuaian penyeimbang pembayaran yang sudah termasuk di Saldo.
    public var kompensasi: UUID? = nil
    /// Pocket dari app pengirim notifikasinya; pasangan Transfer harus datang dari Pocket yang lain.
    public var pengirim: UUID?
    public var dibuat: Date

    public init(
        jenis: JenisTransaksi, nominal: Int, judul: String, tanggal: Date, pocket: Pocket?,
        pocketTujuan: Pocket? = nil, kategori: Kategori? = nil, namaTerbaca: String? = nil,
        bills: Bills? = nil, jatuhTempoDibayar: Date? = nil, refundDari: Transaksi? = nil,
        sumber: Sumber = .manual
    ) {
        id = UUID()
        self.jenis = jenis
        self.nominal = nominal
        self.judul = judul
        self.namaTerbaca = namaTerbaca
        self.tanggal = tanggal
        self.pocket = pocket
        self.pocketTujuan = pocketTujuan
        self.kategori = kategori
        self.bills = bills
        self.jatuhTempoDibayar = jatuhTempoDibayar
        self.refundDari = refundDari
        self.sumber = sumber
        notifikasiDibuang = false
        dibuat = .now
    }
}

/// Hasil baca yang menunggu konfirmasi. Tidak ikut hitungan apa pun. Isian `nil` berarti tidak terbaca.
@Model public final class PerluDicek {
    @Attribute(.unique) public var id: UUID
    public var sumber: Sumber
    public var nominal: Int?
    public var jenis: JenisTransaksi
    public var namaTerbaca: String?
    public var judul: String
    public var tanggal: Date
    public var pocket: Pocket?
    public var pocketTujuan: Pocket?
    public var kategori: Kategori?
    public var refundDari: Transaksi?
    public var dibuat: Date
    public var pengirim: UUID?
    /// App pengirim. App di luar daftar disambungkan ke Pocket yang dipilih saat dikonfirmasi.
    public var namaApp: String?
    /// Hasil baca atau Transaksi dari app lain untuk Transfer yang sama; dihapus saat Transfer ini dikonfirmasi.
    public var gantikan: UUID?
    /// Arah uangnya tidak jelas: belum bisa dikonfirmasi sebelum pemilik memilih jenis.
    public var belumPasti: Bool = false
    /// Baris biaya admin: `PerluDicek.id` Transaksi utamanya.
    public var indukBiaya: UUID? = nil
    /// `HasilBaca.sidik`, dan apakah pemilik memilih atau membetulkan jenisnya.
    public var sidik: String? = nil
    public var jenisDipilih: Bool = false
    public var sidikGambar: String? = nil

    public init(
        sumber: Sumber, nominal: Int?, jenis: JenisTransaksi, judul: String, tanggal: Date,
        pocket: Pocket?, pocketTujuan: Pocket? = nil, kategori: Kategori? = nil,
        namaTerbaca: String? = nil, refundDari: Transaksi? = nil
    ) {
        id = UUID()
        self.sumber = sumber
        self.nominal = nominal
        self.jenis = jenis
        self.namaTerbaca = namaTerbaca
        self.judul = judul
        self.tanggal = tanggal
        self.pocket = pocket
        self.pocketTujuan = pocketTujuan
        self.kategori = kategori
        self.refundDari = refundDari
        dibuat = .now
    }
}

@Model public final class Bills {
    @Attribute(.unique) public var id: UUID
    public var jenis: JenisBills
    public var nama: String
    public var nominal: Int
    public var jatuhTempoPertama: Date
    public var ulang: Ulang
    /// Berulang tiap sekian `ulang`, dihitung dari `jatuhTempoPertama`.
    public var setiap: Int = 1
    public var pocket: Pocket?
    public var kategori: Kategori?
    public var pengingat: Bool
    /// Dulu Cara Bayar; tidak dipakai layar. Tetap disimpan supaya store dan cadangan lama tidak berubah.
    public var otomatis: Bool? = nil
    /// `nil`: tidak berakhir.
    public var berakhirSetelah: Int? = nil
    public var sudahDibayarAwal: Int = 0
    /// Nama terbaca yang pernah dipilih pemilik, satu per baris.
    public var namaDiingat: String? = nil

    @Relationship(inverse: \Transaksi.bills) public var pembayaran: [Transaksi] = []

    public init(
        jenis: JenisBills, nama: String, nominal: Int, jatuhTempoPertama: Date, ulang: Ulang = .bulanan,
        setiap: Int = 1, pocket: Pocket?, kategori: Kategori?, pengingat: Bool = true
    ) {
        id = UUID()
        self.jenis = jenis
        self.nama = nama
        self.nominal = nominal
        self.jatuhTempoPertama = jatuhTempoPertama
        self.ulang = ulang
        self.setiap = setiap
        self.pocket = pocket
        self.kategori = kategori
        self.pengingat = pengingat
    }
}

/// Batas Pengeluaran satu Kategori per Periode. Satu Kategori paling banyak satu Budget.
@Model public final class Budget {
    public var kategori: Kategori?
    public var nominal: Int

    public init(kategori: Kategori, nominal: Int) {
        self.kategori = kategori
        self.nominal = nominal
    }
}

@Model public final class Pemberitahuan {
    @Attribute(.unique) public var id: UUID
    public var jenis: JenisPemberitahuan
    public var judul: String
    public var isi: String
    public var tanggal: Date
    public var dibaca: Bool
    /// Yang dibuka saat barisnya ditekan: `Transaksi.id` (tercatat, lunas), `PerluDicek.id` (perluDicek), atau
    /// `Bills.id` (billsBesok, billsTerlewat). Kosong untuk tidakTerbaca dan dilewati. Sasarannya bisa sudah tidak ada.
    public var sasaran: UUID? = nil

    public init(jenis: JenisPemberitahuan, judul: String, isi: String, tanggal: Date) {
        id = UUID()
        self.jenis = jenis
        self.judul = judul
        self.isi = isi
        self.tanggal = tanggal
        dibaca = false
    }
}

/// Jenis yang dipilih pemilik untuk satu bentuk kalimat notifikasi. Hanya sidiknya yang disimpan.
@Model public final class IngatanJenis {
    @Attribute(.unique) public var sidik: String
    public var jenis: JenisTransaksi

    public init(sidik: String, jenis: JenisTransaksi) {
        self.sidik = sidik
        self.jenis = jenis
    }
}

/// Selalu satu baris, dibuat oleh `RenzoStore.isiAwal`.
@Model public final class Pengaturan {
    public var tanggalMulaiPeriode: Int = 1
    public var faceID: Bool = false
    public var saldoDisembunyikan: Bool = false
    /// `Pocket.id`, bukan relasi, supaya Pocket bisa dihapus tanpa menyentuh Pengaturan.
    public var pocketTerakhir: UUID?
    public var pembukaanSelesai: Bool = false

    public init() {}
}

extension Bills {
    public var pemasukan: Bool { jenis == .pemasukan }
    /// Jenis Transaksi yang boleh membayar atau mengisi jadwal ini.
    public var jenisTransaksi: JenisTransaksi { pemasukan ? .pemasukan : .pengeluaran }
}

/// Pisahkan dulu sebelum menghitung atau menampilkan: jadwal Pemasukan bukan tagihan.
extension Sequence where Element == Bills {
    public var tagihan: [Bills] { filter { !$0.pemasukan } }
    public var jadwalPemasukan: [Bills] { filter(\.pemasukan) }
}
