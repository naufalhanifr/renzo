import Foundation
import SwiftData

public enum GalatBills: Error, Equatable {
    case namaKosong, nominalKosong, pocketKosong, kategoriKosong
}

/// Isian form Bills dan Subs.
public struct IsianBills {
    public var jenis: JenisBills
    public var nama: String
    public var nominal: Int
    public var jatuhTempoPertama: Date
    public var ulang: Ulang
    public var pocket: Pocket?
    public var kategori: Kategori?
    public var pengingat: Bool

    public init(
        jenis: JenisBills, nama: String, nominal: Int, jatuhTempoPertama: Date, ulang: Ulang = .bulanan,
        pocket: Pocket?, kategori: Kategori?, pengingat: Bool = true
    ) {
        self.jenis = jenis
        self.nama = nama
        self.nominal = nominal
        self.jatuhTempoPertama = jatuhTempoPertama
        self.ulang = ulang
        self.pocket = pocket
        self.kategori = kategori
        self.pengingat = pengingat
    }
}

public enum KelolaBills {
    /// `bills` kosong berarti membuat baru.
    @discardableResult
    public static func simpan(_ isian: IsianBills, ke bills: Bills? = nil, _ context: ModelContext) throws -> Bills {
        let nama = NamaTeks.rapikan(isian.nama)
        guard !nama.isEmpty else { throw GalatBills.namaKosong }
        guard (1...Rupiah.maksimum).contains(isian.nominal) else { throw GalatBills.nominalKosong }
        guard isian.pocket != nil else { throw GalatBills.pocketKosong }
        guard isian.kategori != nil else { throw GalatBills.kategoriKosong }
        let hasil = bills ?? Bills(
            jenis: isian.jenis, nama: nama, nominal: isian.nominal, jatuhTempoPertama: isian.jatuhTempoPertama,
            pocket: nil, kategori: nil)
        if bills == nil { context.insert(hasil) }
        hasil.jenis = isian.jenis
        hasil.nama = nama
        hasil.nominal = isian.nominal
        hasil.jatuhTempoPertama = Calendar.renzo.siang(isian.jatuhTempoPertama)
        hasil.ulang = isian.ulang
        hasil.pocket = isian.pocket
        hasil.kategori = isian.kategori
        hasil.pengingat = isian.pengingat
        try context.simpanAtauBatal()
        return hasil
    }

    /// Pembayaran yang sudah tercatat tetap ada sebagai Pengeluaran biasa.
    public static func hapus(_ bills: Bills, _ context: ModelContext) throws {
        context.delete(bills)
        try context.simpanAtauBatal()
    }

    /// "Tandai lunas". `nil` bila jatuh tempo itu sudah lunas.
    @discardableResult
    public static func tandaiLunas(
        _ bills: Bills, jatuhTempo: Date, tanggal: Date = .now, _ context: ModelContext
    ) throws -> Transaksi? {
        let tanggal = Pencatat.tanggalSah(tanggal)
        guard Hitung.statusBills(bills, jatuhTempo: jatuhTempo, hariIni: tanggal) != .lunas else { return nil }
        guard let pocket = bills.pocket else { throw GalatBills.pocketKosong }
        guard let kategori = bills.kategori else { throw GalatBills.kategoriKosong }
        let transaksi = Transaksi(
            jenis: .pengeluaran, nominal: bills.nominal, judul: "Bayar " + bills.nama, tanggal: tanggal, pocket: pocket,
            kategori: kategori, bills: bills, jatuhTempoDibayar: Calendar.renzo.siang(jatuhTempo))
        context.insert(transaksi)
        try context.simpanAtauBatal()
        return transaksi
    }

    /// Pengeluaran dengan nama terbaca dan nominal sama persis melunasi jatuh tempo belum Lunas yang terlama,
    /// termasuk bawaan dari Periode sebelumnya.
    static func hubungkan(_ transaksi: Transaksi, _ context: ModelContext) throws {
        guard transaksi.jenis == .pengeluaran, let nama = transaksi.namaTerbaca else { return }
        let periode = Periode(
            tanggalMulai: try RenzoStore.pengaturan(context).tanggalMulaiPeriode, memuat: transaksi.tanggal)
        let calon = try context.fetch(FetchDescriptor<Bills>()).filter {
            $0.nominal == transaksi.nominal && NamaTeks.sama($0.nama, nama)
        }
        guard calon.count == 1, let bills = calon.first,
            let jatuhTempo = Hitung.jatuhTempoDitagih(bills, di: periode, hariIni: transaksi.tanggal).first(where: {
                Hitung.statusBills(bills, jatuhTempo: $0, hariIni: transaksi.tanggal) != .lunas
            })
        else { return }
        transaksi.bills = bills
        transaksi.jatuhTempoDibayar = Calendar.renzo.siang(jatuhTempo)
    }
}

public enum KelolaBudget {
    /// Nominal 0 menghapus Budget. Hanya Kategori Pengeluaran yang punya Budget.
    public static func atur(_ kategori: Kategori, nominal: Int, _ context: ModelContext) throws {
        guard kategori.jenis == .pengeluaran, (0...Rupiah.maksimum).contains(nominal) else { return }
        if nominal == 0 {
            if let budget = kategori.budget { context.delete(budget) }
        } else if let budget = kategori.budget {
            budget.nominal = nominal
        } else {
            context.insert(Budget(kategori: kategori, nominal: nominal))
        }
        try context.simpanAtauBatal()
    }
}
