import Foundation
import SwiftData

/// Satu baris isian split. `id` dipakai ulang untuk orang yang sudah ada; orang baru memakai id bawaan.
public struct IsiBagian: Identifiable, Equatable, Sendable {
    public var id: UUID
    public var nama: String
    public var nominal: Int
    public var saya: Bool
    public init(id: UUID = UUID(), nama: String, nominal: Int, saya: Bool = false) {
        (self.id, self.nama, self.nominal, self.saya) = (id, nama, nominal, saya)
    }
}

public enum GalatSplit: Error, Equatable {
    case bukanPengeluaran, namaKosong, namaKembar, sayaHarusSatu, tanpaOrangLain
    /// Bagian teman harus lebih dari 0.
    case bagianKosong
    /// Nominal Transaksi dikurangi jumlah semua bagian.
    case jumlahTidakSama(selisih: Int)
    case orangSudahBayar(nama: String)
    /// Split yang sudah dibayar tidak bisa dihapus.
    case sudahAdaPembayaran
    /// Orang, split, atau Transaksinya sudah tidak ada atau sudah berubah.
    case tidakAda
    /// Orang ini sudah lunas atau diikhlaskan.
    case sudahLunas
    case bukanPemasukan, terhubungJadwal
    case pesananTerlaluPanjang
}

extension SplitBill {
    /// Satu potong uang untuk satu orang.
    public struct Potong: Equatable, Sendable {
        public let bagian: UUID
        public let transaksi: UUID
        public let nominal: Int
    }

    public static func bagian(_ t: Transaksi) -> [BagianSplit] {
        let id = t.id
        let query = FetchDescriptor<BagianSplit>(
            predicate: #Predicate { $0.transaksi == id }, sortBy: [SortDescriptor(\.urutan)])
        return (try? t.modelContext?.fetch(query)) ?? []
    }

    public static func punyaSplit(_ t: Transaksi) -> Bool { !bagian(t).isEmpty }

    static func satu(_ id: UUID, _ context: ModelContext) throws -> (orang: BagianSplit, asal: Transaksi) {
        guard let b = try context.fetch(FetchDescriptor<BagianSplit>(predicate: #Predicate { $0.id == id })).first
        else { throw GalatSplit.tidakAda }
        let asal = b.transaksi
        guard let t = try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == asal })).first,
            t.jenis == .pengeluaran
        else { throw GalatSplit.tidakAda }
        return (b, t)
    }

    static func sisa(_ b: BagianSplit, _ asal: Transaksi) -> Int {
        sisa(b, pembayaran(b, asal))
    }

    static func sisa(_ b: BagianSplit, _ bayar: [Transaksi]) -> Int {
        b.saya || b.diikhlaskan ? 0 : max(0, b.nominal - bayar.reduce(0) { $0 + $1.nominal })
    }

    // MARK: Simpan dan hapus

    /// Membuat atau mengganti split dalam satu simpan. `nominal`: diisi bila nominal Transaksinya ikut diganti.
    /// `pesanan`: hanya untuk "Dari Struk"; `nil` membuang daftar pesanan yang lama.
    public static func simpan(
        _ isian: [IsiBagian], pesanan: PesananSplit? = nil, nominal: Int? = nil, untuk t: Transaksi,
        _ context: ModelContext
    ) throws {
        guard t.jenis == .pengeluaran else { throw GalatSplit.bukanPengeluaran }
        let total = nominal ?? t.nominal
        guard total > 0, total <= Rupiah.maksimum else { throw GalatCatat.nominalKosong }
        let kembali = Pencatat.totalRefund(t)
        if total != t.nominal, total < kembali { throw GalatCatat.dibawahRefund(minimal: kembali) }
        let nama = isian.map { NamaTeks.rapikan($0.nama) }
        if nama.contains("") { throw GalatSplit.namaKosong }
        if Set(nama.map(kunci)).count < nama.count { throw GalatSplit.namaKembar }
        if isian.filter(\.saya).count != 1 { throw GalatSplit.sayaHarusSatu }
        if isian.count < 2 { throw GalatSplit.tanpaOrangLain }
        if isian.contains(where: { $0.nominal < ($0.saya ? 0 : 1) || $0.nominal > total }) {
            throw GalatSplit.bagianKosong
        }
        let jumlah = isian.reduce(0) { $0 + $1.nominal }
        if jumlah != total { throw GalatSplit.jumlahTidakSama(selisih: total - jumlah) }

        let lama = bagian(t)
        let ids = Set(isian.map(\.id))
        guard ids.count == isian.count else { throw GalatSplit.tidakAda }
        // Id milik split lain akan menimpa barisnya.
        let semua = try context.fetch(FetchDescriptor<BagianSplit>())
        if semua.contains(where: { $0.transaksi != t.id && ids.contains($0.id) }) { throw GalatSplit.tidakAda }
        for b in lama where !pembayaran(b, t).isEmpty {
            // Yang sudah membayar tidak bisa dihapus, atau dijadikan "Saya".
            if !isian.contains(where: { $0.id == b.id && !$0.saya }) { throw GalatSplit.orangSudahBayar(nama: b.nama) }
        }

        // Diperiksa sebelum apa pun diubah; batas yang sama dengan cadangan.
        let data = try pesanan.map { try JSONEncoder().encode($0) }
        if (data?.count ?? 0) > 100_000 { throw GalatSplit.pesananTerlaluPanjang }

        for (urutan, isi) in isian.enumerated() {
            if let b = lama.first(where: { $0.id == isi.id }) {
                (b.nama, b.nominal, b.saya, b.urutan) = (nama[urutan], isi.nominal, isi.saya, urutan)
            } else {
                let b = BagianSplit(
                    transaksi: t.id, nama: nama[urutan], nominal: isi.nominal, saya: isi.saya, urutan: urutan)
                b.id = isi.id
                context.insert(b)
            }
        }
        for b in lama where !ids.contains(b.id) {
            try lepasKartu(b, context)
            context.delete(b)
        }
        let id = t.id
        let struk = try context.fetch(FetchDescriptor<StrukSplit>(predicate: #Predicate { $0.transaksi == id }))
        if let data {
            if let ada = struk.first { ada.pesanan = data } else { context.insert(StrukSplit(transaksi: id, pesanan: data)) }
        } else {
            struk.forEach(context.delete)
        }
        if total != t.nominal {
            t.nominal = total
            Pencatat.samakanPenyeimbang(t)
        }
        try context.simpanAtauBatal()
    }

    public static func pesanan(_ t: Transaksi) -> PesananSplit? {
        let id = t.id
        let query = FetchDescriptor<StrukSplit>(predicate: #Predicate { $0.transaksi == id })
        return (try? t.modelContext?.fetch(query))?.first
            .flatMap { try? JSONDecoder().decode(PesananSplit.self, from: $0.pesanan) }?.wajar
    }

    /// Hanya bila belum ada yang membayar. Bisa di-Undo.
    public static func hapus(_ t: Transaksi, _ context: ModelContext) throws {
        let baris = bagian(t)
        guard !baris.isEmpty else { throw GalatSplit.tidakAda }
        guard baris.allSatisfy({ pembayaran($0, t).isEmpty }) else { throw GalatSplit.sudahAdaPembayaran }
        let id = t.id
        let struk = try context.fetch(FetchDescriptor<StrukSplit>(predicate: #Predicate { $0.transaksi == id }))
        for b in baris { try lepasKartu(b, context) }
        let urungan = Urungan.split(baris, struk.first)
        baris.forEach(context.delete)
        struk.forEach(context.delete)
        try context.simpanAtauBatal()
        Urungan.terakhir = urungan
    }

    /// Kartu yang masih menunggu sebagai pembayaran orang yang dihapus kembali jadi Pemasukan biasa.
    static func lepasKartu(_ b: BagianSplit, _ context: ModelContext) throws {
        for p in try context.fetch(FetchDescriptor<PerluDicek>()) where p.jenis == .refund && b.pembayaran.contains(p.id) {
            try pilihOrang(nil, untuk: p, context)
        }
    }

    // MARK: Pembayaran

    /// Pocket tunai pertama; kalau tidak ada, Pocket terakhir dipakai.
    public static func pocketBawaan(_ pocket: [Pocket], terakhir: UUID?) -> Pocket? {
        let aktif = pocket.filter(\.bisaDipilih).sorted { $0.urutan < $1.urutan }
        return aktif.first { $0.jenis == .tunai } ?? aktif.first { $0.id == terakhir } ?? aktif.first
    }

    static func judul(_ nama: String) -> String { "\(nama) bayar Split Bill" }

    /// "Tandai Sudah Bayar": sisa orang itu masuk ke `pocket` sebagai pembayaran. Bisa di-Undo.
    @discardableResult
    public static func tandaiSudahBayar(_ orang: UUID, ke pocket: Pocket, _ context: ModelContext) throws
        -> Transaksi
    {
        guard !pocket.dihapus else { throw GalatCatat.pocketKosong }
        let (b, asal) = try satu(orang, context)
        let nominal = sisa(b, asal)
        guard nominal > 0 else { throw GalatSplit.sudahLunas }
        let bayar = Transaksi(
            jenis: .refund, nominal: nominal, judul: judul(b.nama), tanggal: .now, pocket: pocket,
            kategori: asal.kategori, sumber: .manual)
        context.insert(bayar)
        bayar.refundDari = asal
        b.pembayaran.append(bayar.id)
        try context.simpanAtauBatal()
        Urungan.terakhir = Urungan.bayarSplit(bayar, orang: b.id)
        return bayar
    }

    /// "Ikhlasin": berhenti ditagih, tetap tercatat.
    public static func ikhlaskan(_ orang: UUID, _ context: ModelContext) throws {
        let (b, asal) = try satu(orang, context)
        guard sisa(b, asal) > 0 else { throw GalatSplit.sudahLunas }
        b.diikhlaskan = true
        try context.simpanAtauBatal()
    }

    public static func batalIkhlas(_ orang: UUID, _ context: ModelContext) throws {
        try satu(orang, context).orang.diikhlaskan = false
        try context.simpanAtauBatal()
    }

    /// Pembagian `uang` ke orang yang dipilih, untuk ditampilkan sebelum disimpan: mengisi sisa dari split terlama,
    /// kelebihannya ke orang terakhir. Orang yang tidak kebagian tidak ada di hasil.
    public static func rencanaSambungan(_ uang: Int, orang: [UUID], _ context: ModelContext) throws -> [Potong] {
        let terpilih = try Set(orang).map { try satu($0, context) }.sorted { a, b in
            (a.asal.tanggal, a.asal.dibuat, a.asal.id.uuidString, a.orang.urutan)
                < (b.asal.tanggal, b.asal.dibuat, b.asal.id.uuidString, b.orang.urutan)
        }
        guard !terpilih.isEmpty, uang > 0 else { throw GalatSplit.tidakAda }
        var tersisa = uang
        var hasil: [Potong] = []
        for (b, asal) in terpilih {
            let tagihan = sisa(b, asal)
            guard tagihan > 0 else { throw GalatSplit.sudahLunas }
            let ambil = min(tagihan, tersisa)
            if ambil > 0 { hasil.append(Potong(bagian: b.id, transaksi: asal.id, nominal: ambil)) }
            tersisa -= ambil
        }
        if tersisa > 0, let akhir = hasil.popLast() {
            hasil.append(Potong(bagian: akhir.bagian, transaksi: akhir.transaksi, nominal: akhir.nominal + tersisa))
        }
        return hasil
    }

    /// "Sambungkan ke Split Bill": Pemasukan yang sudah ada menjadi pembayaran, satu Transaksi per orang. Jumlahnya
    /// sama, jadi Saldo tidak berubah. Potong pertama memakai baris aslinya. Undo mengembalikan Pemasukannya.
    @discardableResult
    public static func sambungkan(_ pemasukan: Transaksi, orang: [UUID], _ context: ModelContext) throws -> [Transaksi] {
        guard pemasukan.jenis == .pemasukan, let pocket = pemasukan.pocket else { throw GalatSplit.bukanPemasukan }
        guard pemasukan.bills == nil, pemasukan.kompensasi == nil else { throw GalatSplit.terhubungJadwal }
        let rencana = try rencanaSambungan(pemasukan.nominal, orang: orang, context)
        let asli = (
            nominal: pemasukan.nominal, judul: pemasukan.judul, kategori: pemasukan.kategori?.id)
        var hasil: [Transaksi] = []
        var milik: [UUID] = []
        for (ke, potong) in rencana.enumerated() {
            let (b, asal) = try satu(potong.bagian, context)
            let t: Transaksi
            if ke == 0 {
                t = pemasukan
                (t.jenis, t.nominal, t.judul) = (.refund, potong.nominal, judul(b.nama))
            } else {
                t = Transaksi(
                    jenis: .refund, nominal: potong.nominal, judul: judul(b.nama), tanggal: pemasukan.tanggal,
                    pocket: pocket, namaTerbaca: pemasukan.namaTerbaca, sumber: pemasukan.sumber)
                context.insert(t)
            }
            t.kategori = asal.kategori
            t.refundDari = asal
            // Satu uang: waktu catat yang sama mengenali potongannya lagi (`uangTerpecah`).
            t.dibuat = pemasukan.dibuat
            try lepas(t.id, context)
            b.pembayaran.append(t.id)
            hasil.append(t)
            milik.append(b.id)
        }
        try context.simpanAtauBatal()
        Urungan.terakhir = Urungan.sambungSplit(hasil, orang: milik, asli: asli)
        return hasil
    }
}

extension Urungan {
    private static func ambil<M: PersistentModel>(_ context: ModelContext) throws -> [M] {
        try context.fetch(FetchDescriptor<M>())
    }

    /// Dipanggil sebelum split dihapus.
    static func split(_ baris: [BagianSplit], _ struk: StrukSplit?) -> Urungan {
        let salinan = baris.map { b in
            let s = BagianSplit(transaksi: b.transaksi, nama: b.nama, nominal: b.nominal, saya: b.saya, urutan: b.urutan)
            (s.id, s.dibuat, s.diikhlaskan, s.pembayaran) = (b.id, b.dibuat, b.diikhlaskan, b.pembayaran)
            return s
        }
        let pesanan = struk.map { StrukSplit(transaksi: $0.transaksi, pesanan: $0.pesanan) }
        let asal = baris[0].transaksi
        let jumlah = baris.reduce(0) { $0 + $1.nominal }
        return Urungan { context in
            let semua: [BagianSplit] = try ambil(context)
            let trx: [Transaksi] = try ambil(context)
            // Sudah dibuat lagi, atau nominalnya berubah: bagian lama tidak cocok lagi.
            guard !semua.contains(where: { $0.transaksi == asal }),
                trx.contains(where: { $0.id == asal && $0.jenis == .pengeluaran && $0.nominal == jumlah })
            else { return nil }
            return {
                salinan.forEach(context.insert)
                pesanan.map(context.insert)
            }
        }
    }

    static func bayarSplit(_ bayar: Transaksi, orang: UUID) -> Urungan {
        let (id, nominal) = (bayar.id, bayar.nominal)
        return Urungan { context in
            let trx: [Transaksi] = try ambil(context)
            let semua: [BagianSplit] = try ambil(context)
            guard let t = trx.first(where: { $0.id == id && $0.jenis == .refund && $0.nominal == nominal }) else {
                return nil
            }
            return {
                semua.first { $0.id == orang }?.pembayaran.removeAll { $0 == id }
                context.delete(t)
            }
        }
    }

    static func sambungSplit(
        _ potong: [Transaksi], orang: [UUID], asli: (nominal: Int, judul: String, kategori: UUID?)
    ) -> Urungan {
        let baris = zip(potong, orang).map { (id: $0.id, nominal: $0.nominal, orang: $1) }
        return Urungan { context in
            let trx: [Transaksi] = try ambil(context)
            let semua: [BagianSplit] = try ambil(context)
            let kategori: [Kategori] = try ambil(context)
            let kini = baris.compactMap { b in
                trx.first { $0.id == b.id && $0.jenis == .refund && $0.nominal == b.nominal }
            }
            guard kini.count == baris.count, asli.kategori.map({ id in kategori.contains { $0.id == id } }) ?? true
            else { return nil }
            return {
                for b in baris { semua.first { $0.id == b.orang }?.pembayaran.removeAll { $0 == b.id } }
                kini.dropFirst().forEach(context.delete)
                let t = kini[0]
                (t.jenis, t.nominal, t.judul) = (.pemasukan, asli.nominal, asli.judul)
                t.refundDari = nil
                t.kategori = asli.kategori.flatMap { id in kategori.first { $0.id == id } }
            }
        }
    }
}
