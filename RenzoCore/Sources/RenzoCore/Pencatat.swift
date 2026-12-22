import Foundation
import SwiftData

public enum GalatCatat: Error, Equatable {
    case nominalKosong, pocketKosong, pocketTujuanKosong, kategoriKosong, pengeluaranAsalKosong
}

/// Mengubah hasil baca menjadi Perlu dicek, lalu menjadi Transaksi setelah dikonfirmasi pemilik.
public enum Pencatat {
    /// Selang waktu untuk Mirip transaksi dan notifikasi pasangan Transfer.
    static let selangMirip: TimeInterval = 10 * 60

    // MARK: Menyimpan hasil baca

    /// `nil` bila app tidak dicentang, atau notifikasi ini pasangan Transfer yang sudah tercatat.
    @discardableResult
    public static func simpanKePerluDicek(
        _ hasil: HasilBaca, app: String, sumber: Sumber = .notifikasi, _ context: ModelContext
    ) throws -> PerluDicek? {
        guard let pocket = try pocket(app: app, context) else { return nil }

        var jenis = hasil.jenis
        var lawan: Pocket?
        if jenis != .refund, let nama = hasil.namaTerbaca {
            lawan = try pocketAktif(context).first { $0 !== pocket && NamaTeks.sama($0.nama, nama) }
        }
        if lawan != nil {
            jenis = .transfer
        } else if jenis == .transfer, hasil.namaTerbaca != nil {
            // Top up dari atau ke tempat yang bukan Pocket terdaftar.
            jenis = hasil.masuk ? .pemasukan : .pengeluaran
        }
        if let nominal = hasil.nominal,
            try buangPasanganTransfer(nominal, pocket, masuk: hasil.masuk, hasil.tanggal, context)
        {
            return nil
        }

        let asal = jenis == .refund ? try pengeluaranAsal(hasil, context) : nil
        let kategori: Kategori? =
            switch jenis {
            case .refund: asal?.kategori
            case .transfer, .penyesuaian: nil
            case .pengeluaran, .pemasukan:
                try kategoriDisarankan(
                    nama: hasil.namaTerbaca, jenis: jenis == .pemasukan ? .pemasukan : .pengeluaran,
                    tebakan: hasil.tebakanKategori, context)
            }
        let dari = hasil.masuk && jenis == .transfer ? lawan : pocket
        let ke = jenis == .transfer ? (hasil.masuk ? pocket : lawan) : nil
        let perluDicek = PerluDicek(
            sumber: sumber, nominal: hasil.nominal, jenis: jenis,
            judul: judul(hasil, jenis, dari: dari, ke: ke, kategori), tanggal: hasil.tanggal, pocket: dari,
            pocketTujuan: ke, kategori: kategori, namaTerbaca: hasil.namaTerbaca, refundDari: asal)
        context.insert(perluDicek)
        try context.simpanAtauBatal()
        return perluDicek
    }

    /// Kategori dari Transaksi terakhir dengan nama terbaca yang sama, lalu tebakan dari teks, lalu "Lainnya".
    public static func kategoriDisarankan(
        nama: String?, jenis: JenisKategori, tebakan: String?, _ context: ModelContext
    ) throws -> Kategori? {
        if let nama {
            let terbaru = try context.fetch(
                FetchDescriptor<Transaksi>(
                    predicate: #Predicate { $0.namaTerbaca != nil }, sortBy: [SortDescriptor(\.tanggal, order: .reverse)]))
            if let kategori = terbaru.lazy.filter({ NamaTeks.sama($0.namaTerbaca!, nama) }).compactMap(\.kategori)
                .first(where: { $0.jenis == jenis })
            {
                return kategori
            }
        }
        let semua = try context.fetch(FetchDescriptor<Kategori>()).filter { $0.jenis == jenis }
        return semua.first { $0.nama == tebakan } ?? semua.first(where: \.bawaan)
    }

    // MARK: Konfirmasi

    /// Transaksi lain dengan nominal dan Pocket sama dalam selang 10 menit.
    public static func mirip(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Transaksi? {
        guard let nominal = perluDicek.nominal else { return nil }
        let pocket = [perluDicek.pocket, perluDicek.pocketTujuan].compactMap { $0?.id }
        return try transaksi(nominal, dekat: perluDicek.tanggal, context).first { t in
            t.jenis != .penyesuaian && [t.pocket, t.pocketTujuan].contains { $0.map { pocket.contains($0.id) } == true }
        }
    }

    /// Mencatat Transaksi dan menghapus barisnya dari Perlu dicek. Transaksi memakai id yang sama.
    @discardableResult
    public static func konfirmasi(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Transaksi {
        guard let nominal = perluDicek.nominal, nominal > 0, nominal <= Rupiah.maksimum else { throw GalatCatat.nominalKosong }
        guard let pocket = perluDicek.pocket else { throw GalatCatat.pocketKosong }
        let jenis = perluDicek.jenis
        let tujuan = jenis == .transfer ? perluDicek.pocketTujuan : nil
        if jenis == .transfer, tujuan == nil || tujuan === pocket { throw GalatCatat.pocketTujuanKosong }
        let asal = jenis == .refund ? perluDicek.refundDari : nil
        if jenis == .refund, asal == nil { throw GalatCatat.pengeluaranAsalKosong }
        let kategori = jenis == .refund ? asal?.kategori : jenis == .transfer ? nil : perluDicek.kategori
        if jenis == .pengeluaran || jenis == .pemasukan, kategori == nil { throw GalatCatat.kategoriKosong }

        let transaksi = Transaksi(
            jenis: jenis, nominal: nominal, judul: perluDicek.judul, tanggal: perluDicek.tanggal, pocket: pocket,
            pocketTujuan: tujuan, kategori: kategori, namaTerbaca: perluDicek.namaTerbaca, refundDari: asal,
            sumber: perluDicek.sumber)
        transaksi.id = perluDicek.id
        context.insert(transaksi)
        context.delete(perluDicek)
        if jenis == .transfer { try buangPasanganDiPerluDicek(transaksi, kecuali: perluDicek, context) }
        try context.simpanAtauBatal()
        return transaksi
    }

    /// "Sama, lewati" di kartu Mirip transaksi, atau hapus dari Perlu dicek.
    public static func lewati(_ perluDicek: PerluDicek, _ context: ModelContext) throws {
        context.delete(perluDicek)
        try context.simpanAtauBatal()
    }

    // MARK: Pasangan Transfer

    /// Satu Transfer membuang paling banyak satu notifikasi, mulai dari Transfer paling lama.
    private static func buangPasanganTransfer(
        _ nominal: Int, _ pocket: Pocket, masuk: Bool, _ tanggal: Date, _ context: ModelContext
    ) throws -> Bool {
        let cocok = try transaksi(nominal, dekat: tanggal, context).first { t in
            t.jenis == .transfer && !t.notifikasiDibuang && (masuk ? t.pocketTujuan : t.pocket)?.id == pocket.id
        }
        guard let cocok else { return false }
        cocok.notifikasiDibuang = true
        try context.simpanAtauBatal()
        return true
    }

    /// Kedua app biasanya mengirim notifikasi hampir bersamaan, jadi pasangannya bisa sudah menunggu di Perlu dicek.
    private static func buangPasanganDiPerluDicek(
        _ transfer: Transaksi, kecuali sendiri: PerluDicek, _ context: ModelContext
    ) throws {
        let pasangan = try context.fetch(FetchDescriptor<PerluDicek>(sortBy: [SortDescriptor(\.tanggal)])).first { p in
            guard p !== sendiri, p.sumber == .notifikasi, p.nominal == transfer.nominal,
                abs(p.tanggal.timeIntervalSince(transfer.tanggal)) <= selangMirip
            else { return false }
            return switch p.jenis {
            case .pemasukan: p.pocket?.id == transfer.pocketTujuan?.id
            case .pengeluaran: p.pocket?.id == transfer.pocket?.id
            case .transfer: p.pocket?.id == transfer.pocket?.id || p.pocketTujuan?.id == transfer.pocketTujuan?.id
            case .refund, .penyesuaian: false
            }
        }
        guard let pasangan else { return }
        context.delete(pasangan)
        transfer.notifikasiDibuang = true
    }

    // MARK: Pencarian

    /// Refund dipasangkan otomatis hanya bila nama dan nominal sama persis dan calonnya tepat satu.
    private static func pengeluaranAsal(_ hasil: HasilBaca, _ context: ModelContext) throws -> Transaksi? {
        guard let nominal = hasil.nominal, let nama = hasil.namaTerbaca else { return nil }
        let calon = try context.fetch(
            FetchDescriptor<Transaksi>(predicate: #Predicate { $0.nominal == nominal })
        ).filter { t in
            t.jenis == .pengeluaran && t.tanggal <= hasil.tanggal && t.namaTerbaca.map { NamaTeks.sama($0, nama) } == true
                && t.refund.reduce(0) { $0 + $1.nominal } == 0
        }
        return calon.count == 1 ? calon[0] : nil
    }

    /// Dari yang paling lama.
    private static func transaksi(_ nominal: Int, dekat tanggal: Date, _ context: ModelContext) throws -> [Transaksi] {
        let (awal, akhir) = (tanggal - selangMirip, tanggal + selangMirip)
        return try context.fetch(
            FetchDescriptor<Transaksi>(
                predicate: #Predicate { $0.nominal == nominal && $0.tanggal >= awal && $0.tanggal <= akhir },
                sortBy: [SortDescriptor(\.tanggal)]))
    }

    private static func pocketAktif(_ context: ModelContext) throws -> [Pocket] {
        try context.fetch(FetchDescriptor<Pocket>(sortBy: [SortDescriptor(\.urutan)])).filter { !$0.disembunyikan }
    }

    private static func pocket(app: String, _ context: ModelContext) throws -> Pocket? {
        let tercentang = try context.fetch(FetchDescriptor<AplikasiNotifikasi>())
        let nama = AplikasiDidukung.cocokkan(app, tambahan: tercentang.map(\.namaApp))
        return tercentang.first { $0.namaApp == nama }?.pocket
    }

    private static func judul(
        _ hasil: HasilBaca, _ jenis: JenisTransaksi, dari: Pocket?, ke: Pocket?, _ kategori: Kategori?
    ) -> String {
        if jenis == .transfer { return if let dari, let ke { "\(dari.nama) ke \(ke.nama)" } else { "Transfer" } }
        if let judul = hasil.judul { return judul }
        switch jenis {
        case .refund: return "Refund"
        case .pemasukan: return "Pemasukan"
        default: return "Bayar " + (kategori?.nama.lowercased() ?? "lainnya")
        }
    }
}
