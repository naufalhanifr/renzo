import Foundation
import SwiftData

public enum GalatKategori: Error, Equatable {
    case namaKosong, namaSudahDipakai
    /// Ganti nama atau pindah ke nama milik baris yang sudah dihapus; pemilik tidak melihat barisnya.
    case namaMilikDihapus
    /// "Lainnya" tidak bisa dihapus atau diganti nama.
    case bawaan
    /// Sub terakhir sebuah Kategori tidak bisa dihapus atau dipindah.
    case subTerakhir
    /// Tujuan harus Kategori (bukan sub) yang masih ada, berjenis sama.
    case tujuanTidakSah
}

/// Hapus ditolak: masih ada `jumlah` Transaksi di Kategori, sub-nya, atau Sub itu.
public struct GalatKategoriTerpakai: Error, Equatable {
    public let jumlah: Int
    public init(jumlah: Int) { self.jumlah = jumlah }
}

extension Kategori {
    public var subAktif: [Kategori] { sub.filter { !$0.dihapus }.sorted { $0.urutan < $1.urutan } }
    /// Sub, atau Kategori yang belum punya sub.
    public var bisaDipilih: Bool { !dihapus && (induk != nil || subAktif.isEmpty) }
    /// Nama di Riwayat, Cari, kartu, dan notifikasi. Sub "Lainnya" memakai nama Kategorinya.
    public var namaTampil: String { induk.map { NamaTeks.sama(nama, "Lainnya") ? $0.nama : nama } ?? nama }
    /// "Makan › Makan di Luar", untuk Detail dan ekspor.
    public var jalur: String { induk.map { "\($0.nama) › \(nama)" } ?? nama }
    /// Pilihan "Lainnya" yang selalu paling bawah.
    var iniLainnya: Bool { bawaan || tanda == "lainnya" && induk?.bawaan == true }
}

/// Jenis Kategori tidak bisa diubah setelah dibuat. Nama unik di antara saudaranya, termasuk yang sudah dihapus;
/// membuat lagi nama yang dihapus menghidupkan baris lamanya.
public enum KelolaKategori {
    /// Kategori baru langsung punya satu sub.
    @discardableResult
    public static func buat(
        nama: String, jenis: JenisKategori, ikon: String, subPertama: String = "Lainnya", _ context: ModelContext
    ) throws -> Kategori {
        try buat(nama: nama, jenis: jenis, ikon: ikon, sub: [subPertama], context)
    }

    /// Kategori beserta sub-nya, urut seperti `sub`, dalam sekali simpan. Satu nama ditolak berarti tidak ada yang
    /// tersimpan.
    @discardableResult
    public static func buat(
        nama: String, jenis: JenisKategori, ikon: String, sub: [String], _ context: ModelContext
    ) throws -> Kategori {
        // Diperiksa sebelum ada yang disisipkan.
        let sub = sub.map(NamaTeks.rapikan)
        guard !sub.isEmpty, !sub.contains("") else { throw GalatKategori.namaKosong }
        guard sub.indices.allSatisfy({ i in !sub[..<i].contains { NamaTeks.sama($0, sub[i]) } }) else {
            throw GalatKategori.namaSudahDipakai
        }
        let kategori = try tambah(nama, jenis, ikon, induk: nil, context)
        for satu in sub { _ = try tambah(satu, jenis, ikon, induk: kategori, context) }
        try context.simpanAtauBatal()
        return kategori
    }

    @discardableResult
    public static func buatSub(nama: String, di induk: Kategori, ikon: String, _ context: ModelContext) throws
        -> Kategori
    {
        guard induk.induk == nil, !induk.dihapus else { throw GalatKategori.tujuanTidakSah }
        let sub = try tambah(nama, induk.jenis, ikon, induk: induk, context)
        try context.simpanAtauBatal()
        return sub
    }

    /// Nama, ikon, dan (`ke`, hanya untuk sub) Kategori tujuan dalam sekali simpan. Semua diperiksa dulu, nama di
    /// Kategori tujuan; ditolak berarti tidak ada yang berubah.
    public static func ubah(
        _ kategori: Kategori, nama: String, ikon: String, ke tujuan: Kategori? = nil, _ context: ModelContext
    ) throws {
        let pindahKe = tujuan === kategori.induk ? nil : tujuan
        if let pindahKe { try bolehPindah(kategori, ke: pindahKe) }
        var namaBaru = kategori.nama
        if kategori.bawaan {
            guard nama == kategori.nama else { throw GalatKategori.bawaan }
        } else {
            namaBaru = try periksa(nama, kategori.jenis, induk: pindahKe ?? kategori.induk, kecuali: kategori, context)
        }
        kategori.nama = namaBaru
        kategori.ikon = ikon
        if let pindahKe { taruh(kategori, di: pindahKe) }
        try context.simpanAtauBatal()
    }

    public static func pindah(_ sub: Kategori, ke tujuan: Kategori, _ context: ModelContext) throws {
        try bolehPindah(sub, ke: tujuan)
        _ = try periksa(sub.nama, sub.jenis, induk: tujuan, kecuali: sub, context)
        taruh(sub, di: tujuan)
        try context.simpanAtauBatal()
    }

    private static func bolehPindah(_ sub: Kategori, ke tujuan: Kategori) throws {
        guard let asal = sub.induk, tujuan.induk == nil, !tujuan.dihapus, tujuan.jenis == sub.jenis, tujuan !== asal
        else { throw GalatKategori.tujuanTidakSah }
        guard asal.subAktif.count > 1 else { throw GalatKategori.subTerakhir }
    }

    private static func taruh(_ sub: Kategori, di tujuan: Kategori) {
        sub.urutan = (tujuan.sub.map(\.urutan).max() ?? -1) + 1
        sub.induk = tujuan
    }

    /// Ditolak bila masih ada Transaksi. Budget-nya terhapus, Bills pindah ke penampung, dan Kategori di Perlu
    /// dicek dikosongkan supaya dipilih lagi. Menghapus Kategori ikut menghapus sub-nya.
    public static func hapus(_ kategori: Kategori, _ context: ModelContext) throws {
        guard !kategori.bawaan else { throw GalatKategori.bawaan }
        if let induk = kategori.induk, induk.subAktif.count <= 1 { throw GalatKategori.subTerakhir }
        // Sub yang sudah dihapus ikut dihitung: Transaksinya masih di bawah Kategori ini.
        let jumlah = ([kategori] + kategori.sub).reduce(0) { $0 + $1.transaksi.count }
        guard jumlah == 0 else { throw GalatKategoriTerpakai(jumlah: jumlah) }
        let dibuang = [kategori] + kategori.subAktif
        let urungan = Urungan.kategori(dibuang, tujuan: try penampung(kategori.jenis, context))
        for k in dibuang {
            k.dihapus = true
            if let budget = k.budget {
                k.budget = nil
                context.delete(budget)
            }
        }
        let tujuan = try penampung(kategori.jenis, context)
        for k in dibuang {
            for b in Array(k.bills) { b.kategori = tujuan }
            for p in Array(k.perluDicek) { p.kategori = nil }
        }
        try context.simpanAtauBatal()
        Urungan.terakhir = urungan
    }

    /// Sub "Lainnya" di Kategori "Lainnya", atau sub pertamanya bila itu sudah dihapus.
    public static func penampung(_ jenis: JenisKategori, _ context: ModelContext) throws -> Kategori? {
        guard
            let lainnya = try context.fetch(FetchDescriptor<Kategori>()).first(where: { $0.bawaan && $0.jenis == jenis })
        else { return nil }
        let sub = lainnya.subAktif
        return sub.first { $0.tanda == "lainnya" } ?? sub.first ?? lainnya
    }

    /// Belum menyimpan.
    private static func tambah(
        _ nama: String, _ jenis: JenisKategori, _ ikon: String, induk: Kategori?, _ context: ModelContext
    ) throws -> Kategori {
        let nama = NamaTeks.rapikan(nama)
        guard !nama.isEmpty else { throw GalatKategori.namaKosong }
        let saudara = try context.fetch(FetchDescriptor<Kategori>()).filter { $0.jenis == jenis && $0.induk === induk }
        let lama = saudara.first { NamaTeks.sama($0.nama, nama) }
        if let lama, !lama.dihapus { throw GalatKategori.namaSudahDipakai }
        let kategori = lama ?? Kategori(nama: nama, jenis: jenis, ikon: ikon)
        kategori.nama = nama
        kategori.ikon = ikon
        kategori.dihapus = false
        kategori.urutan = (saudara.map(\.urutan).max() ?? -1) + 1
        // "Lainnya" tetap paling akhir.
        if let lainnya = saudara.first(where: { $0 !== kategori && !$0.dihapus && ($0.bawaan || $0.tanda == "lainnya") }) {
            kategori.urutan = lainnya.urutan
            lainnya.urutan += 1
        }
        if lama == nil {
            context.insert(kategori)
            kategori.induk = induk
        }
        return kategori
    }

    private static func periksa(
        _ nama: String, _ jenis: JenisKategori, induk: Kategori?, kecuali sendiri: Kategori, _ context: ModelContext
    ) throws -> String {
        let nama = NamaTeks.rapikan(nama)
        guard !nama.isEmpty else { throw GalatKategori.namaKosong }
        let kembar = try context.fetch(FetchDescriptor<Kategori>())
            .filter { $0 !== sendiri && $0.jenis == jenis && $0.induk === induk && NamaTeks.sama($0.nama, nama) }
        guard kembar.allSatisfy(\.dihapus) else { throw GalatKategori.namaSudahDipakai }
        guard kembar.isEmpty else { throw GalatKategori.namaMilikDihapus }
        return nama
    }
}
