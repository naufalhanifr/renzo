import Foundation
import SwiftData

public enum GalatUrungan: Error, Equatable {
    /// Datanya sudah berubah sejak dihapus. Tidak ada yang dipasang lagi.
    case berubah
}

/// Salinan di memori dari satu penghapusan; app ditutup berarti tetap terhapus. Ambil `terakhir` tepat sesudah
/// memanggil fungsi hapus, lalu `kembalikan` bila "Undo" ditekan.
public struct Urungan {
    /// shortcut: hanya dipakai dari MainActor, jadi tanpa kunci.
    nonisolated(unsafe) public internal(set) static var terakhir: Urungan?
    /// Naik setiap cadangan dipulihkan: salinan dari data lama tidak boleh dipasang.
    nonisolated(unsafe) static var generasi = 0

    private let dibuatPada = generasi
    /// Memeriksa semua syarat dulu; `nil` berarti ditolak, selain itu pemasangnya.
    private let siapkan: (ModelContext) throws -> (() -> Void)?

    init(siapkan: @escaping (ModelContext) throws -> (() -> Void)?) { self.siapkan = siapkan }

    public func kembalikan(_ context: ModelContext) throws {
        guard dibuatPada == Self.generasi, let pasang = try siapkan(context) else { throw GalatUrungan.berubah }
        pasang()
        try context.simpanAtauBatal()
    }

    private static func semua<M: PersistentModel>(_ tipe: M.Type, _ context: ModelContext) throws -> [M] {
        try context.fetch(FetchDescriptor<M>())
    }

    private static func peta<M: PersistentModel>(_ tipe: M.Type, _ id: (M) -> UUID, _ context: ModelContext) throws
        -> [UUID: M]
    {
        Dictionary(try semua(tipe, context).map { (id($0), $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// Rujukan kosong sah; rujukan yang barisnya sudah tidak ada tidak.
    private static func ada<M>(_ id: UUID?, _ peta: [UUID: M]) -> Bool { id.map { peta[$0] != nil } ?? true }

    // MARK: Transaksi

    /// Dipanggil sebelum dihapus. `daftar`: Transaksinya, Refund-nya, dan penyeimbangnya.
    static func transaksi(_ daftar: [Transaksi]) -> Urungan {
        struct Baris {
            let t: Transaksi, pocket: UUID?, tujuan: UUID?, kategori: UUID?, bills: UUID?, asal: UUID?
            let pengirim: UUID?, menunggu: [UUID]
        }
        let baris = daftar.map { t in
            let salinan = Transaksi(
                jenis: t.jenis, nominal: t.nominal, judul: t.judul, tanggal: t.tanggal, pocket: nil,
                namaTerbaca: t.namaTerbaca, jatuhTempoDibayar: t.jatuhTempoDibayar, sumber: t.sumber)
            (salinan.id, salinan.dibuat, salinan.sidikGambar) = (t.id, t.dibuat, t.sidikGambar)
            (salinan.jejakOtomatis, salinan.notifikasiDibuang) = (t.jejakOtomatis, t.notifikasiDibuang)
            (salinan.nominalBillsSebelum, salinan.kompensasi) = (t.nominalBillsSebelum, t.kompensasi)
            return Baris(
                t: salinan, pocket: t.pocket?.id, tujuan: t.pocketTujuan?.id, kategori: t.kategori?.id,
                bills: t.bills?.id, asal: t.refundDari?.id, pengirim: t.pengirim, menunggu: t.perluDicekRefund.map(\.id))
        }
        let saldoAwal = Dictionary(
            daftar.flatMap { [$0.pocket, $0.pocketTujuan] }.compactMap { $0 }.map { ($0.id, $0.saldoAwal) },
            uniquingKeysWith: { a, _ in a })
        let dihapus = Date.now
        return Urungan { context in
            let pocket = try peta(Pocket.self, \.id, context)
            let kategori = try peta(Kategori.self, \.id, context)
            let bills = try peta(Bills.self, \.id, context)
            let kini = try semua(Transaksi.self, context)
            let petaKini = Dictionary(kini.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let dicek = try semua(PerluDicek.self, context)
            let ikut = Set(baris.map(\.t.id))
            func cocok() -> Bool {
                for b in baris {
                    let t = b.t
                    guard petaKini[t.id] == nil, !dicek.contains(where: { $0.id == t.id }), ada(b.pocket, pocket),
                        ada(b.tujuan, pocket), ada(b.kategori, kategori), ada(b.bills, bills),
                        b.asal.map({ ikut.contains($0) || petaKini[$0] != nil }) ?? true
                    else { return false }
                    // Notifikasi atau gambar yang sama sudah masuk lagi.
                    if let sidik = t.sidikGambar,
                        kini.contains(where: { $0.sidikGambar == sidik }) || dicek.contains(where: { $0.sidikGambar == sidik })
                    {
                        return false
                    }
                    func serupa(_ nominal: Int?, _ id: UUID?, _ tanggal: Date, _ dibuat: Date) -> Bool {
                        nominal == t.nominal && id == b.pocket && dibuat > dihapus
                            && abs(tanggal.timeIntervalSince(t.tanggal)) <= Pencatat.selangMirip
                    }
                    if kini.contains(where: { serupa($0.nominal, $0.pocket?.id, $0.tanggal, $0.dibuat) })
                        || dicek.contains(where: { serupa($0.nominal, $0.pocket?.id, $0.tanggal, $0.dibuat) })
                    {
                        return false
                    }
                    // Tempo yang sama sudah dibayar lagi.
                    if let id = b.bills, let tempo = t.jatuhTempoDibayar,
                        kini.contains(where: { $0.bills?.id == id && $0.jatuhTempoDibayar == tempo })
                    {
                        return false
                    }
                }
                // Saldo yang sudah disesuaikan sesudah penghapusan akan jadi salah.
                for (id, awal) in saldoAwal {
                    guard pocket[id]?.saldoAwal == awal,
                        !kini.contains(where: { $0.jenis == .penyesuaian && $0.pocket?.id == id && $0.dibuat > dihapus })
                    else { return false }
                }
                // Hanya Refund toko yang dijumlahkan: uang Split Bill boleh membuat totalnya melewati nominal.
                let split = Set((try? semua(BagianSplit.self, context))?.flatMap(\.pembayaran) ?? [])
                for (asal, refund) in Dictionary(
                    grouping: baris.filter { $0.asal != nil && !split.contains($0.t.id) }, by: { $0.asal! })
                where !ikut.contains(asal) {
                    let induk = petaKini[asal]!
                    let toko = induk.refund.reduce(0) { split.contains($1.id) ? $0 : $0 + $1.nominal }
                    if toko + refund.reduce(0, { $0 + $1.t.nominal }) > induk.nominal { return false }
                }
                return true
            }
            guard cocok() else { return nil }
            return {
                var baru = petaKini
                for b in baris {
                    context.insert(b.t)
                    baru[b.t.id] = b.t
                }
                for b in baris {
                    b.t.pocket = b.pocket.flatMap { pocket[$0] }
                    b.t.pocketTujuan = b.tujuan.flatMap { pocket[$0] }
                    b.t.kategori = b.kategori.flatMap { kategori[$0] }
                    b.t.bills = b.bills.flatMap { bills[$0] }
                    b.t.refundDari = b.asal.flatMap { baru[$0] }
                    b.t.pengirim = b.pengirim
                    for p in dicek where b.menunggu.contains(p.id) && p.refundDari == nil { p.refundDari = b.t }
                }
            }
        }
    }

    // MARK: Hasil baca

    /// Dipanggil sebelum "Sama, lewati" atau hapus dari Perlu dicek. `mirip`: catatan yang ikut ditandai.
    static func hasilBaca(
        _ daftar: [PerluDicek], mirip: Transaksi?, tunggu: (app: String, pengenal: String, masuk: Bool)?,
        dilewatkan: Bool = false, pindah: PerluDicek? = nil
    ) -> Urungan {
        let baris = daftar.map { p in
            let s = PerluDicek(
                sumber: p.sumber, nominal: p.nominal, jenis: p.jenis, judul: p.judul, tanggal: p.tanggal, pocket: nil,
                namaTerbaca: p.namaTerbaca)
            (s.id, s.dibuat, s.sidikGambar, s.sidik) = (p.id, p.dibuat, p.sidikGambar, p.sidik)
            (s.namaApp, s.gantikan, s.indukBiaya) = (p.namaApp, p.gantikan, p.indukBiaya)
            (s.belumPasti, s.jenisDipilih, s.pengirim) = (p.belumPasti, p.jenisDipilih, p.pengirim)
            return (p: s, pocket: p.pocket?.id, tujuan: p.pocketTujuan?.id, kategori: p.kategori?.id, asal: p.refundDari?.id)
        }
        let catatan = mirip.map { (id: $0.id, jejak: $0.jejakOtomatis, dibuang: $0.notifikasiDibuang) }
        let utama = daftar.first?.id
        // Biaya yang pindah ke kartu kembaran: dikembalikan ke induk asalnya.
        let asalPindah = pindah.map { (id: $0.id, induk: $0.indukBiaya, pinned: $0.jenisDipilih) }
        return Urungan { context in
            let pocket = try peta(Pocket.self, \.id, context)
            let kategori = try peta(Kategori.self, \.id, context)
            let trx = try peta(Transaksi.self, \.id, context)
            let dicek = try semua(PerluDicek.self, context)
            let cocok = baris.allSatisfy { b in
                trx[b.p.id] == nil && !dicek.contains { $0.id == b.p.id } && ada(b.pocket, pocket) && ada(b.tujuan, pocket)
                    && ada(b.kategori, kategori) && ada(b.asal, trx)
                    && (b.p.sidikGambar.map { sidik in
                        !dicek.contains { $0.sidikGambar == sidik } && !trx.values.contains { $0.sidikGambar == sidik }
                    } ?? true)
            }
            guard cocok, asalPindah.map({ a in dicek.contains { $0.id == a.id } }) ?? true else { return nil }
            return {
                if let a = asalPindah, let biaya = dicek.first(where: { $0.id == a.id }) {
                    (biaya.indukBiaya, biaya.jenisDipilih) = (a.induk, a.pinned)
                }
                for b in baris {
                    context.insert(b.p)
                    b.p.pocket = b.pocket.flatMap { pocket[$0] }
                    b.p.pocketTujuan = b.tujuan.flatMap { pocket[$0] }
                    b.p.kategori = b.kategori.flatMap { kategori[$0] }
                    b.p.refundDari = b.asal.flatMap { trx[$0] }
                }
                if let catatan {
                    trx[catatan.id]?.jejakOtomatis = catatan.jejak
                    trx[catatan.id]?.notifikasiDibuang = catatan.dibuang
                }
                if dilewatkan, let tunggu { PengenalPocket.batalLewatkan(tunggu.pengenal, app: tunggu.app) }
                if let tunggu, let utama {
                    try? PengenalPocket.tunggu(utama, app: tunggu.app, pengenal: tunggu.pengenal, masuk: tunggu.masuk, context)
                }
            }
        }
    }

    /// Dipanggil sebelum kartu Transfer dijadikan satu sisi oleh "Tidak Ada di Renzo".
    static func satuSisi(
        _ p: PerluDicek, biaya: Urungan?, tunggu: (app: String, pengenal: String, masuk: Bool)
    ) -> Urungan {
        let (id, jenis, judul, nama, pengirim) = (p.id, p.jenis, p.judul, p.namaTerbaca, p.pengirim)
        let (pocketId, tujuanId, kategoriId) = (p.pocket?.id, p.pocketTujuan?.id, p.kategori?.id)
        return Urungan { context in
            let pocket = try peta(Pocket.self, \.id, context)
            let kategori = try peta(Kategori.self, \.id, context)
            guard let kartu = try peta(PerluDicek.self, \.id, context)[id], ada(pocketId, pocket), ada(tujuanId, pocket),
                ada(kategoriId, kategori)
            else { return nil }
            let pasangBiaya = try biaya.map { try $0.siapkan(context) }
            if case .some(nil) = pasangBiaya { return nil }
            return {
                (kartu.jenis, kartu.judul, kartu.namaTerbaca, kartu.pengirim) = (jenis, judul, nama, pengirim)
                kartu.pocket = pocketId.flatMap { pocket[$0] }
                kartu.pocketTujuan = tujuanId.flatMap { pocket[$0] }
                kartu.kategori = kategoriId.flatMap { kategori[$0] }
                pasangBiaya??()
                PengenalPocket.batalLewatkan(tunggu.pengenal, app: tunggu.app)
                try? PengenalPocket.tunggu(id, app: tunggu.app, pengenal: tunggu.pengenal, masuk: tunggu.masuk, context)
            }
        }
    }

    // MARK: Bills dan Budget

    static func bills(_ b: Bills) -> Urungan {
        let s = Bills(
            jenis: b.jenis, nama: b.nama, nominal: b.nominal, jatuhTempoPertama: b.jatuhTempoPertama, ulang: b.ulang,
            setiap: b.setiap, pocket: nil, kategori: nil, pengingat: b.pengingat)
        (s.id, s.otomatis, s.berakhirSetelah) = (b.id, b.otomatis, b.berakhirSetelah)
        (s.sudahDibayarAwal, s.namaDiingat) = (b.sudahDibayarAwal, b.namaDiingat)
        let (pocketId, kategoriId, bayaran) = (b.pocket?.id, b.kategori?.id, b.pembayaran.map(\.id))
        return Urungan { context in
            let pocket = try peta(Pocket.self, \.id, context)
            let kategori = try peta(Kategori.self, \.id, context)
            let trx = try peta(Transaksi.self, \.id, context)
            guard try peta(Bills.self, \.id, context)[s.id] == nil, ada(pocketId, pocket), ada(kategoriId, kategori),
                bayaran.allSatisfy({ trx[$0].map { $0.bills == nil } == true })
            else { return nil }
            return {
                context.insert(s)
                s.pocket = pocketId.flatMap { pocket[$0] }
                // Kategorinya dihapus sesudah Bills ini: ke penampung, sama seperti Bills yang ada waktu itu.
                let milik = kategoriId.flatMap { kategori[$0] }
                s.kategori = milik.flatMap { k in
                    k.dihapus ? (try? KelolaKategori.penampung(k.jenis, context)) ?? k : k
                }
                for id in bayaran { trx[id]?.bills = s }
            }
        }
    }

    static func budget(_ kategori: Kategori, nominal: Int) -> Urungan {
        let id = kategori.id
        return Urungan { context in
            guard let k = try peta(Kategori.self, \.id, context)[id], !k.dihapus, k.budget == nil else { return nil }
            return { context.insert(Budget(kategori: k, nominal: nominal)) }
        }
    }

    // MARK: Kategori

    /// Dipanggil sebelum dihapus. `tujuan`: penampung Bills-nya.
    static func kategori(_ dibuang: [Kategori], tujuan: Kategori?) -> Urungan {
        let ids = dibuang.map(\.id)
        let budget = dibuang.compactMap { k in k.budget.map { (k.id, $0.nominal) } }
        let bills = dibuang.flatMap { k in k.bills.map { ($0.id, k.id) } }
        let dicek = dibuang.flatMap { k in k.perluDicek.map { ($0.id, k.id) } }
        let penampung = tujuan?.id
        return Urungan { context in
            let kategori = try peta(Kategori.self, \.id, context)
            let petaBills = try peta(Bills.self, \.id, context)
            let petaDicek = try peta(PerluDicek.self, \.id, context)
            // Namanya sudah dipakai lagi: menghidupkan yang lama membuat dua nama aktif yang sama.
            guard ids.allSatisfy({ kategori[$0]?.dihapus == true }),
                ids.allSatisfy({ id in
                    let k = kategori[id]!
                    return !kategori.values.contains {
                        !$0.dihapus && $0.jenis == k.jenis && $0.induk === k.induk && NamaTeks.sama($0.nama, k.nama)
                    }
                }),
                ids.allSatisfy({ kategori[$0]!.induk.map { !$0.dihapus || ids.contains($0.id) } ?? true }),
                budget.allSatisfy({ kategori[$0.0]!.budget == nil }),
                bills.allSatisfy({ petaBills[$0.0].map { $0.kategori?.id == penampung } == true }),
                dicek.allSatisfy({ petaDicek[$0.0].map { $0.kategori == nil } == true })
            else { return nil }
            return {
                for id in ids { kategori[id]!.dihapus = false }
                for (id, nominal) in budget { context.insert(Budget(kategori: kategori[id]!, nominal: nominal)) }
                for (id, milik) in bills { petaBills[id]!.kategori = kategori[milik] }
                for (id, milik) in dicek { petaDicek[id]!.kategori = kategori[milik] }
            }
        }
    }

    // MARK: Pocket

    enum LepasPocket { case sembunyikan, hapus, tandai }

    /// Dipanggil sebelum disembunyikan, dihapus barisnya, atau ditandai dihapus.
    static func pocket(_ p: Pocket, _ cara: LepasPocket) -> Urungan {
        let disembunyikan = cara == .sembunyikan
        let s = Pocket(nama: p.nama, jenis: p.jenis, saldoAwal: p.saldoAwal, urutan: p.urutan)
        (s.id, s.dibuat, s.disembunyikan) = (p.id, p.dibuat, p.disembunyikan)
        let apps = p.aplikasi.map(\.app)
        let pengenal = disembunyikan ? [] : PengenalPocket.daftar(p)
        let bills = disembunyikan ? [] : p.bills.map(\.id)
        let dicek = disembunyikan ? [] : p.perluDicek.map(\.id)
        let tujuan = disembunyikan ? [] : p.perluDicekTujuan.map(\.id)
        return Urungan { context in
            let pocket = try peta(Pocket.self, \.id, context)
            let petaBills = try peta(Bills.self, \.id, context)
            let petaDicek = try peta(PerluDicek.self, \.id, context)
            let sambungan = try semua(AplikasiNotifikasi.self, context)
            let masihLepas =
                switch cara {
                case .sembunyikan: pocket[s.id]?.disembunyikan == true && pocket[s.id]?.dihapus == false
                case .tandai: pocket[s.id]?.dihapus == true
                case .hapus: pocket[s.id] == nil
                }
            guard masihLepas,
                !pocket.values.contains(where: { $0.id != s.id && !$0.dihapus && NamaTeks.sama($0.nama, s.nama) }),
                bills.allSatisfy({ petaBills[$0].map { $0.pocket == nil } == true }),
                dicek.allSatisfy({ petaDicek[$0].map { $0.pocket == nil } == true }),
                tujuan.allSatisfy({ petaDicek[$0].map { $0.pocketTujuan == nil } == true })
            else { return nil }
            return {
                let milik = pocket[s.id] ?? s
                switch cara {
                case .sembunyikan: milik.disembunyikan = false
                case .tandai: milik.dihapus = false
                case .hapus: context.insert(s)
                }
                // Satu app boleh punya beberapa Pocket, dan kunci polosnya bisa sudah dipakai Pocket lain.
                var terpakai = Set(sambungan.map(\.namaApp))
                for app in apps where !sambungan.contains(where: { $0.pocket?.id == s.id && $0.app == app }) {
                    context.insert(AplikasiNotifikasi.baris(app, milik, terpakai: &terpakai))
                }
                for id in bills { petaBills[id]!.pocket = milik }
                for id in dicek { petaDicek[id]!.pocket = milik }
                for id in tujuan { petaDicek[id]!.pocketTujuan = milik }
                for e in pengenal { PengenalPocket.ingat(e.pengenal, app: e.app, milik) }
            }
        }
    }

    // MARK: Pengenal Pocket

    static func pengenal(_ pengenal: String, app: String, _ pocket: UUID) -> Urungan {
        Urungan { context in
            let semuaPocket = try semua(Pocket.self, context)
            guard let milik = semuaPocket.first(where: { $0.id == pocket }),
                !semuaPocket.contains(where: { p in
                    p.id != pocket && PengenalPocket.daftar(p).contains { $0.app == app && $0.pengenal == pengenal }
                })
            else { return nil }
            return { PengenalPocket.ingat(pengenal, app: app, milik) }
        }
    }
}
