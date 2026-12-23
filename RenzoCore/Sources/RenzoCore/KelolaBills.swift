import Foundation
import SwiftData

public enum GalatBills: Error, Equatable {
    case namaKosong, nominalKosong, pocketKosong, kategoriKosong, setiapTidakSah
}

/// Isian form Bills dan Subs.
public struct IsianBills {
    public var jenis: JenisBills
    public var nama: String
    public var nominal: Int
    public var jatuhTempoPertama: Date
    public var ulang: Ulang
    public var setiap: Int
    public var pocket: Pocket?
    public var kategori: Kategori?
    public var pengingat: Bool

    public static let setiapMaksimum = 365

    /// `pengingat` kosong berarti bawaan: menyala, kecuali Bills harian.
    public init(
        jenis: JenisBills, nama: String, nominal: Int, jatuhTempoPertama: Date, ulang: Ulang = .bulanan,
        setiap: Int = 1, pocket: Pocket?, kategori: Kategori?, pengingat: Bool? = nil
    ) {
        self.jenis = jenis
        self.nama = nama
        self.nominal = nominal
        self.jatuhTempoPertama = jatuhTempoPertama
        self.ulang = ulang
        self.setiap = setiap
        self.pocket = pocket
        self.kategori = kategori
        self.pengingat = pengingat ?? (ulang != .harian)
    }
}

public enum KelolaBills {
    /// `bills` kosong berarti membuat baru. `tempoDiedit` = jatuh tempo yang dibuka di form edit; saat itu
    /// `isian.jatuhTempoPertama` adalah tanggal yang tampil di form.
    @discardableResult
    public static func simpan(
        _ isian: IsianBills, ke bills: Bills? = nil, tempoDiedit: Date? = nil, _ context: ModelContext
    ) throws -> Bills {
        let nama = NamaTeks.rapikan(isian.nama)
        guard !nama.isEmpty else { throw GalatBills.namaKosong }
        guard (1...Rupiah.maksimum).contains(isian.nominal) else { throw GalatBills.nominalKosong }
        guard isian.pocket != nil else { throw GalatBills.pocketKosong }
        guard isian.kategori != nil else { throw GalatBills.kategoriKosong }
        guard (1...IsianBills.setiapMaksimum).contains(isian.setiap) else { throw GalatBills.setiapTidakSah }
        let pertama = pertama(isian, bills, tempoDiedit)
        let dariPerTanggal = bills?.ulang.perTanggal == true
        let hasil = bills ?? Bills(
            jenis: isian.jenis, nama: nama, nominal: isian.nominal, jatuhTempoPertama: isian.jatuhTempoPertama,
            pocket: nil, kategori: nil)
        if bills == nil { context.insert(hasil) }
        hasil.jenis = isian.jenis
        hasil.nama = nama
        hasil.nominal = isian.nominal
        hasil.jatuhTempoPertama = Calendar.renzo.siang(pertama)
        hasil.ulang = isian.ulang
        hasil.setiap = isian.setiap
        hasil.pocket = isian.pocket
        hasil.kategori = isian.kategori
        hasil.pengingat = isian.pengingat
        if dariPerTanggal && !isian.ulang.perTanggal {
            // Jadwal baru dicocokkan per bulan: satu bayaran harian tidak boleh melunasi tempo di tanggal lain.
            // Pembayarannya tetap tercatat dan terhubung.
            for t in hasil.pembayaran {
                guard let dibayar = t.jatuhTempoDibayar else { continue }
                let tempo = Hitung.jatuhTempo(hasil, sepadan: dibayar)
                if tempo.map({ Calendar.renzo.isDate($0, inSameDayAs: dibayar) }) != true { t.jatuhTempoDibayar = nil }
            }
        }
        try context.simpanAtauBatal()
        return hasil
    }

    /// Ganti hari di bulan yang sama hanya mengganti hari jatuh tempo pertama, supaya tagihan Periode lalu tidak
    /// hilang. Pindah bulan atau ganti Ulang memakai tanggal baru; harian dan mingguan selalu memakai tanggal baru.
    private static func pertama(_ isian: IsianBills, _ bills: Bills?, _ tempoDiedit: Date?) -> Date {
        let baru = isian.jatuhTempoPertama
        let kalender = Calendar.renzo
        guard let bills, let tempoDiedit, isian.ulang == bills.ulang,
            isian.setiap == bills.setiap,
            kalender.isDate(baru, equalTo: tempoDiedit, toGranularity: .month)
        else { return baru }
        if kalender.isDate(baru, inSameDayAs: tempoDiedit) { return bills.jatuhTempoPertama }
        if bills.ulang.perTanggal { return baru }
        let pertama = bills.jatuhTempoPertama
        if bills.ulang == .tahunan, kalender.component(.month, from: pertama) != kalender.component(.month, from: baru) {
            return baru
        }
        let hari = kalender.component(.day, from: baru)
        var bulan = kalender.dateInterval(of: .month, for: pertama)!.start
        // Bulan asal tidak punya tanggal itu (31, atau 29 Februari): maju ke yang punya. Paling jauh bulan `baru`,
        // yang pasti punya, jadi tempo yang sedang diedit tetap ada.
        // shortcut: tagihan bulan asal yang belum dibayar tidak dibawa; menyimpannya butuh kolom hari terpisah.
        while kalender.range(of: .day, in: .month, for: bulan)!.count < hari {
            bulan = kalender.date(byAdding: .month, value: bills.setiap * (bills.ulang == .tahunan ? 12 : 1), to: bulan)!
        }
        return kalender.tanggal(hari, diBulan: bulan)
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
