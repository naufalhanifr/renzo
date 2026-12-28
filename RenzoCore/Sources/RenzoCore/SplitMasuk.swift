import Foundation
import SwiftData

/// Uang masuk yang membayar Split Bill. Kartu yang sudah "milik" seseorang adalah `.refund` yang id-nya ada di
/// `BagianSplit.pembayaran`; belum dihitung apa pun sampai Konfirmasi membuat Transaksi dengan id yang sama.
extension SplitBill {
    /// Orang yang bisa dipilih di baris "Orang".
    public struct CalonOrang: Identifiable {
        public let id: UUID
        public let nama: String
        public let sisa: Int
        /// Pengeluaran yang ditagih.
        public let transaksi: Transaksi
        public let cocokNama: Bool
    }

    public enum BarisOrang: Equatable, Sendable { case kosong, terpilih(String) }

    /// Semua yang belum lunas: nama cocok dulu, lalu nominal cocok, lalu split terbaru.
    public static func calonOrang(_ p: PerluDicek, _ context: ModelContext) throws -> [CalonOrang] {
        let baris = try context.fetch(FetchDescriptor<BagianSplit>())
        guard !baris.isEmpty else { return [] }
        let asal = Dictionary(
            try context.fetch(FetchDescriptor<Transaksi>()).filter { $0.jenis == .pengeluaran }.map { ($0.id, $0) },
            uniquingKeysWith: { a, _ in a })
        var bayar: [UUID: [Transaksi]] = [:]
        for (id, orang) in Dictionary(grouping: baris, by: \.transaksi) {
            if let t = asal[id] { bayar.merge(pembayaran(orang, t)) { a, _ in a } }
        }
        let calon = baris.compactMap { b -> CalonOrang? in
            guard let t = asal[b.transaksi] else { return nil }
            let tagihan = sisa(b, bayar[b.id] ?? [])
            guard tagihan > 0 else { return nil }
            return CalonOrang(
                id: b.id, nama: b.nama, sisa: tagihan, transaksi: t, cocokNama: cocok(b.nama, p.namaTerbaca))
        }
        func urutan(_ c: CalonOrang) -> (Int, Int, Date, String) {
            (c.cocokNama ? 1 : 0, c.sisa == p.nominal ? 1 : 0, c.transaksi.tanggal, c.id.uuidString)
        }
        return calon.sorted { urutan($0) > urutan($1) }
    }

    /// Semua kata nama di split ada sebagai kata utuh. Nama terpotong atau bertopeng tidak dianggap cocok.
    private static func cocok(_ nama: String, _ terbaca: String?) -> Bool {
        guard let terbaca, Kebiasaan.utuh(terbaca) else { return false }
        let kata = Set(NamaTeks.kata(nama))
        return !kata.isEmpty && kata.isSubset(of: NamaTeks.kata(terbaca))
    }

    /// `nil`: kartu ini tidak punya baris "Orang".
    public static func barisOrang(_ p: PerluDicek, _ context: ModelContext) throws -> BarisOrang? {
        if p.jenis == .refund {
            return try orangBayar(p.id, context).flatMap { $0.transaksi == p.refundDari?.id ? .terpilih($0.nama) : nil }
        }
        guard p.jenis == .pemasukan else { return nil }
        return try calonOrang(p, context).contains { $0.cocokNama || $0.sisa == p.nominal } ? .kosong : nil
    }

    /// Memilih orang menjadikan kartunya pembayaran Split Bill; `nil` mengembalikannya jadi Pemasukan biasa.
    public static func pilihOrang(_ orang: UUID?, untuk p: PerluDicek, _ context: ModelContext) throws {
        let dipilih = try p.jenis == .refund ? orangBayar(p.id, context) : nil
        // Hanya uang masuk: Pemasukan, atau kartu yang memang sudah pembayaran split.
        guard p.jenis == .pemasukan || dipilih != nil else { throw GalatSplit.bukanPemasukan }
        let diketik = NamaDiketik.ada(p.id)
        if let orang {
            let (b, asal) = try satu(orang, context)
            guard sisa(b, asal) > 0 else { throw GalatSplit.sudahLunas }
            try lepas(p.id, context)
            b.pembayaran.append(p.id)
            p.jenis = .refund
            p.refundDari = asal
            p.kategori = asal.kategori
            p.pocketTujuan = nil
            if !diketik { p.judul = judul(b.nama) }
        } else {
            guard dipilih != nil else { return }
            try lepas(p.id, context)
            p.jenis = .pemasukan
            p.refundDari = nil
            p.kategori = try Pencatat.kategoriDisarankan(
                nama: p.namaTerbaca, jenis: .pemasukan,
                tebakan: p.namaTerbaca.flatMap { Pembaca.tebakKategori($0, "", .pemasukan) }, context)
            if !diketik { p.judul = Pencatat.judulPilihan(.pemasukan, p.namaTerbaca) ?? "Pemasukan" }
        }
        try context.simpanAtauBatal()
        if orang == nil { try Pencatat.isiDariBills(p, context) }
    }

    /// Dipanggil sesudah hasil baca disimpan: tepat satu orang cocok nama dan nominal langsung disiapkan. Yang juga
    /// cocok dengan jadwal Pemasukan tidak ditebak.
    static func cocokkan(_ p: PerluDicek, _ context: ModelContext) throws {
        guard p.jenis == .pemasukan else { return }
        let calon = try calonOrang(p, context).filter { $0.cocokNama && $0.sisa == p.nominal }
        guard calon.count == 1, case (nil, false) = try Pencatat.putusanBills(p, context),
            try Pencatat.billsMirip(p, context) == nil
        else { return }
        try pilihOrang(calon[0].id, untuk: p, context)
    }

    // MARK: Klaim

    /// Baris orang yang memuat id pembayaran ini.
    public static func orangBayar(_ id: UUID, _ context: ModelContext) throws -> BagianSplit? {
        try context.fetch(FetchDescriptor<BagianSplit>()).first { $0.pembayaran.contains(id) }
    }

    /// Kartu atau Transaksi ini bukan pembayaran siapa pun lagi.
    static func lepas(_ id: UUID, _ context: ModelContext) throws {
        for b in try context.fetch(FetchDescriptor<BagianSplit>()) where b.pembayaran.contains(id) {
            b.pembayaran.removeAll { $0 == id }
        }
    }

    /// Dua uang masuk yang sudah dikenali dari dua orang berbeda bukan Mirip.
    static func orangBerbeda(_ a: UUID, _ b: UUID, _ context: ModelContext) throws -> Bool {
        guard let x = try orangBayar(a, context), let y = try orangBayar(b, context) else { return false }
        return kunci(x.nama) != kunci(y.nama)
    }

    /// Potongan "Sambungkan ke Split Bill" dari satu uang (tanggal, waktu catat, dan Pocket sama) yang jumlahnya
    /// `nominal`: kabar susulan dengan nominal utuh tetap ditanyakan. Hasilnya potongan aslinya.
    static func uangTerpecah(_ nominal: Int, dari awal: Date, sampai akhir: Date, _ context: ModelContext) throws
        -> [Transaksi]
    {
        let bayaran = Set(try context.fetch(FetchDescriptor<BagianSplit>()).flatMap(\.pembayaran))
        guard !bayaran.isEmpty else { return [] }
        struct Uang: Hashable { let tanggal, dibuat: Date, pocket: UUID? }
        let potongan = try context.fetch(
            FetchDescriptor<Transaksi>(predicate: #Predicate { $0.tanggal >= awal && $0.tanggal <= akhir })
        ).filter { $0.jenis == .refund && bayaran.contains($0.id) }
        return Dictionary(grouping: potongan) { Uang(tanggal: $0.tanggal, dibuat: $0.dibuat, pocket: $0.pocket?.id) }
            .values.filter { $0.count > 1 && $0.reduce(0) { $0 + $1.nominal } == nominal }
            .compactMap { grup in grup.first { $0.sidikGambar != nil } ?? grup.first }
    }
}
