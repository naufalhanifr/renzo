import Foundation
import SwiftData

public enum GalatKategori: Error, Equatable {
    case namaKosong, namaSudahDipakai
    /// "Lainnya" tidak bisa dihapus atau diganti nama.
    case bawaan
    /// Sub terakhir sebuah Kategori tidak bisa dihapus.
    case subTerakhir
    /// Induk sub baru harus Kategori (bukan sub) yang masih ada.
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
    var iniLainnya: Bool { bawaan || induk?.bawaan == true && (tanda == "lainnya" || NamaTeks.sama(nama, "Lainnya")) }
}

/// Jenis Kategori tidak bisa diubah setelah dibuat. Nama unik di antara saudaranya yang masih ada; nama yang sudah
/// dihapus boleh dipakai lagi oleh baris baru, baris lamanya tidak disentuh.
public enum KelolaKategori {
    /// Kategori beserta sub-nya, urut seperti `sub`, dalam sekali simpan. Satu nama ditolak berarti tidak ada yang
    /// tersimpan.
    @discardableResult
    public static func buat(
        nama: String, jenis: JenisKategori, ikon: String, sub: [String] = ["Lainnya"], _ context: ModelContext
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

    /// Ditolak berarti tidak ada yang berubah.
    public static func ubah(_ kategori: Kategori, nama: String, ikon: String, _ context: ModelContext) throws {
        var namaBaru = kategori.nama
        if kategori.bawaan {
            guard nama == kategori.nama else { throw GalatKategori.bawaan }
        } else {
            namaBaru = try periksa(nama, kategori.jenis, induk: kategori.induk, kecuali: kategori, context)
        }
        kategori.nama = namaBaru
        kategori.ikon = ikon
        try context.simpanAtauBatal()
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
        for k in dibuang { k.dihapus = true }
        // Sesudah ditandai: penampung yang ikut dihapus tidak boleh terpilih, juga di salinan Undo.
        let tujuan: Kategori?
        do { tujuan = try penampung(kategori.jenis, context) } catch {
            // Tanda `dihapus` di atas tidak boleh ikut tersimpan belakangan.
            context.rollback()
            throw error
        }
        let urungan = Urungan.kategori(dibuang, tujuan: tujuan)
        for k in dibuang {
            if let budget = k.budget {
                k.budget = nil
                context.delete(budget)
            }
        }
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
        return sub.first { $0.tanda == "lainnya" } ?? sub.first { NamaTeks.sama($0.nama, "Lainnya") }
            ?? sub.first ?? lainnya
    }

    /// Belum menyimpan.
    private static func tambah(
        _ nama: String, _ jenis: JenisKategori, _ ikon: String, induk: Kategori?, _ context: ModelContext
    ) throws -> Kategori {
        let nama = NamaTeks.rapikan(nama)
        guard !nama.isEmpty else { throw GalatKategori.namaKosong }
        let saudara = try context.fetch(FetchDescriptor<Kategori>()).filter { $0.jenis == jenis && $0.induk === induk }
        guard !saudara.contains(where: { !$0.dihapus && NamaTeks.sama($0.nama, nama) }) else {
            throw GalatKategori.namaSudahDipakai
        }
        let kategori = Kategori(
            nama: nama, jenis: jenis, ikon: ikon, urutan: (saudara.map(\.urutan).max() ?? -1) + 1)
        // "Lainnya" tetap paling akhir.
        if let lainnya = saudara.first(where: { !$0.dihapus && ($0.bawaan || $0.tanda == "lainnya") }) {
            kategori.urutan = lainnya.urutan
            lainnya.urutan += 1
        }
        context.insert(kategori)
        kategori.induk = induk
        return kategori
    }

    private static func periksa(
        _ nama: String, _ jenis: JenisKategori, induk: Kategori?, kecuali sendiri: Kategori, _ context: ModelContext
    ) throws -> String {
        let nama = NamaTeks.rapikan(nama)
        guard !nama.isEmpty else { throw GalatKategori.namaKosong }
        let kembar = try context.fetch(FetchDescriptor<Kategori>()).contains {
            $0 !== sendiri && !$0.dihapus && $0.jenis == jenis && $0.induk === induk && NamaTeks.sama($0.nama, nama)
        }
        guard !kembar else { throw GalatKategori.namaSudahDipakai }
        return nama
    }
}
