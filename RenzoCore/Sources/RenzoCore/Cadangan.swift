import Foundation
import SwiftData

public enum GalatCadangan: Error, Equatable {
    case terlaluBesar, rusak, versiTidakDikenal
    /// Ekspor: file-nya tidak akan bisa diimpor lagi. Selesaikan atau hapus sebagian dulu.
    case perluDicekPenuh
}

/// Cadangan data: satu file JSON berisi semua data, tidak terenkripsi. Layar yang membagikannya harus
/// memberi tahu pemilik, dan menghapus file sementaranya setelah dibagikan atau dibatalkan.
public enum Cadangan {
    static let versi = 7
    /// Jauh di atas pemakaian wajar; lebih dari ini tiap notifikasi jadi lambat. Ekspor tidak pernah melewatinya.
    static let batasPerluDicek = 5_000, batasPemberitahuan = 10_000
    /// Lebih longgar daripada ekspor manual, supaya cadangan otomatis sebelum migrasi selalu bisa dipulihkan.
    static let batasPerluDicekImpor = 50_000
    /// Versi terendah yang memuat isinya, supaya build lama hanya menolak yang tidak bisa dibacanya utuh:
    /// 4 bila ada isian versi 4, 3 bila ada app yang tersambung ke lebih dari satu Pocket.
    private static func versiIsi(_ isi: Isi) -> Int {
        // Versi lama memunculkan lagi Pocket yang dihapus, dan menolak dua Pocket bernama sama.
        if isi.pocket.contains(where: { $0.dihapus == true }) { return 7 }
        // Versi lama membuang Split Bill diam-diam bila nomornya tidak dinaikkan.
        if isi.split != nil { return 6 }
        // Versi lama menolak jadwal Pemasukan; dengan nomor ini pesannya "versi lebih baru", bukan "rusak".
        if isi.bills.contains(where: { $0.jenis == .pemasukan }) { return 5 }
        if isi.kategori.contains(where: { $0.induk != nil || $0.dihapus != nil || $0.tanda != nil })
            || isi.perluDicek.contains(where: { $0.indukBiaya != nil })
            || isi.transaksi.contains(where: { $0.nominalBillsSebelum != nil || $0.kompensasi != nil })
            || isi.bills.contains(where: {
                $0.otomatis != nil || $0.berakhirSetelah != nil || $0.sudahDibayarAwal != nil || $0.namaDiingat != nil
            })
        {
            return 4
        }
        return Set(isi.aplikasi.map(\.namaApp)).count < isi.aplikasi.count ? 3 : 2
    }
    public static let ukuranMaksimum = 20_000_000
    public static let ekstensi = "renzocadangan"

    struct Isi: Codable {
        var versi: Int
        var pocket: [P]
        var aplikasi: [A]
        var kategori: [K]
        var transaksi: [T]
        var perluDicek: [D]
        var bills: [B]
        var budget: [G]
        var pemberitahuan: [N]
        var pengaturan: S
        var ingatan: [I]
        /// Versi 6, hanya bila ada Split Bill.
        var split: [X]?
        var struk: [R]?

        struct X: Codable {
            var id: UUID, transaksi: UUID, nama: String, nominal: Int, saya: Bool, urutan: Int, diikhlaskan: Bool
            var dibuat: Date, pembayaran: [UUID]
        }
        struct R: Codable { var transaksi: UUID, pesanan: Data }

        struct I: Codable { var sidik: String, jenis: JenisTransaksi }
        struct P: Codable {
            var id: UUID, nama: String, jenis: JenisPocket, saldoAwal: Int, disembunyikan: Bool, urutan: Int, dibuat: Date
            var dihapus: Bool?
        }
        struct A: Codable { var namaApp: String, pocket: UUID }
        struct K: Codable { var id: UUID, nama: String, jenis: JenisKategori, ikon: String, bawaan: Bool, urutan: Int
            var induk: UUID?, dihapus: Bool?, tanda: String? }
        struct T: Codable {
            var id: UUID, jenis: JenisTransaksi, nominal: Int, judul: String, namaTerbaca: String?, tanggal: Date
            var pocket: UUID, pocketTujuan: UUID?, kategori: UUID?, bills: UUID?, jatuhTempoDibayar: Date?
            var refundDari: UUID?, sumber: Sumber, notifikasiDibuang: Bool, pengirim: UUID?, dibuat: Date
            var sidikGambar: String?
            var nominalBillsSebelum: Int?, kompensasi: UUID?
        }
        struct D: Codable {
            var id: UUID, sumber: Sumber, nominal: Int?, jenis: JenisTransaksi, namaTerbaca: String?, judul: String
            var tanggal: Date, pocket: UUID?, pocketTujuan: UUID?, kategori: UUID?, refundDari: UUID?, dibuat: Date
            var pengirim: UUID?, namaApp: String?, gantikan: UUID?, belumPasti: Bool, sidik: String?, jenisDipilih: Bool
            var sidikGambar: String?
            var indukBiaya: UUID?
        }
        struct B: Codable {
            var id: UUID, jenis: JenisBills, nama: String, nominal: Int, jatuhTempoPertama: Date, ulang: Ulang
            /// Tidak ada di versi 1.
            var setiap: Int?
            var pocket: UUID?, kategori: UUID?, pengingat: Bool
            var otomatis: Bool?, berakhirSetelah: Int?, sudahDibayarAwal: Int?, namaDiingat: String?
        }
        struct G: Codable { var kategori: UUID, nominal: Int }
        struct N: Codable {
            var id: UUID, jenis: JenisPemberitahuan, judul: String, isi: String, tanggal: Date, dibaca: Bool, sasaran: UUID?
        }
        struct S: Codable {
            var tanggalMulaiPeriode: Int, saldoDisembunyikan: Bool, pocketTerakhir: UUID?, pembukaanSelesai: Bool
        }
    }

    private static func semua<M: PersistentModel>(_ tipe: M.Type, _ context: ModelContext) throws -> [M] {
        try context.fetch(FetchDescriptor<M>())
    }

    // MARK: Ekspor

    /// Diperiksa dulu seperti saat impor: lebih baik ekspor gagal daripada filenya ditolak di HP baru.
    public static func ekspor(_ context: ModelContext) throws -> Data {
        let data = try ekspor(context, otomatis: false)
        _ = try baca(data)
        return data
    }

    /// Asal yang sudah bukan Pengeluaran (diubah selagi Refund-nya menunggu) tidak ditulis: impor menolaknya, jadi
    /// cadangan buatan Renzo sendiri tidak bisa dipulihkan.
    private static func asalSah(_ asal: Transaksi?) -> UUID? { asal?.jenis == .pengeluaran ? asal?.id : nil }

    /// `otomatis`: cadangan sebelum migrasi, yang harus selalu bisa dibuat, jadi tanpa batas Perlu dicek.
    static func ekspor(_ context: ModelContext, otomatis: Bool) throws -> Data {
        guard try otomatis || context.fetchCount(FetchDescriptor<PerluDicek>()) <= batasPerluDicek else {
            throw GalatCadangan.perluDicekPenuh
        }
        let s = try RenzoStore.pengaturan(context)
        let aplikasi = try semua(AplikasiNotifikasi.self, context).compactMap { a in
            a.pocket.map { Isi.A(namaApp: a.app, pocket: $0.id) }
        }
        var isi = Isi(
            versi: 2,
            pocket: try semua(Pocket.self, context).map {
                .init(
                    id: $0.id, nama: $0.nama, jenis: $0.jenis, saldoAwal: $0.saldoAwal,
                    disembunyikan: $0.disembunyikan, urutan: $0.urutan, dibuat: $0.dibuat, dihapus: $0.dihapus ? true : nil)
            },
            aplikasi: aplikasi,
            kategori: try semua(Kategori.self, context).map {
                .init(id: $0.id, nama: $0.nama, jenis: $0.jenis, ikon: $0.ikon, bawaan: $0.bawaan, urutan: $0.urutan,
                    induk: $0.induk?.id, dihapus: $0.dihapus ? true : nil, tanda: $0.tanda)
            },
            transaksi: try semua(Transaksi.self, context).compactMap { t in
                t.pocket.map { pocket in
                    .init(
                        id: t.id, jenis: t.jenis, nominal: t.nominal, judul: t.judul, namaTerbaca: t.namaTerbaca,
                        tanggal: t.tanggal, pocket: pocket.id, pocketTujuan: t.pocketTujuan?.id,
                        kategori: t.kategori?.id, bills: t.bills?.id, jatuhTempoDibayar: t.jatuhTempoDibayar,
                        refundDari: asalSah(t.refundDari), sumber: t.sumber, notifikasiDibuang: t.notifikasiDibuang,
                        pengirim: t.pengirim, dibuat: t.dibuat, sidikGambar: t.sidikGambar,
                        nominalBillsSebelum: t.nominalBillsSebelum, kompensasi: t.kompensasi)
                }
            },
            perluDicek: try semua(PerluDicek.self, context).map {
                .init(
                    id: $0.id, sumber: $0.sumber, nominal: $0.nominal, jenis: $0.jenis, namaTerbaca: $0.namaTerbaca,
                    judul: $0.judul, tanggal: $0.tanggal, pocket: $0.pocket?.id, pocketTujuan: $0.pocketTujuan?.id,
                    kategori: $0.kategori?.id, refundDari: asalSah($0.refundDari), dibuat: $0.dibuat,
                    pengirim: $0.pengirim, namaApp: $0.namaApp, gantikan: $0.gantikan, belumPasti: $0.belumPasti,
                    sidik: $0.sidik, jenisDipilih: $0.jenisDipilih, sidikGambar: $0.sidikGambar,
                    indukBiaya: $0.indukBiaya)
            },
            bills: try semua(Bills.self, context).map {
                .init(
                    id: $0.id, jenis: $0.jenis, nama: $0.nama, nominal: $0.nominal,
                    jatuhTempoPertama: $0.jatuhTempoPertama, ulang: $0.ulang, setiap: $0.setiap,
                    pocket: $0.pocket?.id,
                    kategori: $0.kategori?.id, pengingat: $0.pengingat, otomatis: $0.otomatis,
                    berakhirSetelah: $0.berakhirSetelah,
                    sudahDibayarAwal: $0.sudahDibayarAwal == 0 ? nil : $0.sudahDibayarAwal,
                    namaDiingat: $0.namaDiingat)
            },
            budget: try semua(Budget.self, context).compactMap { b in
                b.kategori.map { .init(kategori: $0.id, nominal: b.nominal) }
            },
            pemberitahuan: try semua(Pemberitahuan.self, context).sorted { $0.tanggal > $1.tanggal }
                .prefix(batasPemberitahuan).map {
                .init(
                    id: $0.id, jenis: $0.jenis, judul: $0.judul, isi: $0.isi, tanggal: $0.tanggal, dibaca: $0.dibaca,
                    sasaran: $0.sasaran)
            },
            pengaturan: .init(
                tanggalMulaiPeriode: s.tanggalMulaiPeriode, saldoDisembunyikan: s.saldoDisembunyikan,
                pocketTerakhir: s.pocketTerakhir, pembukaanSelesai: s.pembukaanSelesai),
            // Nama orang (koreksi per nama, nama sendiri) tidak pernah ikut file.
            ingatan: try semua(IngatanJenis.self, context).filter { !Kebiasaan.pribadi($0.sidik) }
                .map { .init(sidik: $0.sidik, jenis: $0.jenis) })
        // Hanya split yang Pengeluarannya ikut ditulis; sisanya milik Transaksi yang sudah dihapus.
        let pengeluaran = Set(isi.transaksi.filter { $0.jenis == .pengeluaran }.map(\.id))
        let split = try semua(BagianSplit.self, context).filter { pengeluaran.contains($0.transaksi) }.map {
            Isi.X(
                id: $0.id, transaksi: $0.transaksi, nama: $0.nama, nominal: $0.nominal, saya: $0.saya,
                urutan: $0.urutan, diikhlaskan: $0.diikhlaskan, dibuat: $0.dibuat, pembayaran: $0.pembayaran)
        }
        if !split.isEmpty {
            isi.split = split
            let berSplit = Set(split.map(\.transaksi))
            let struk = try semua(StrukSplit.self, context).filter { berSplit.contains($0.transaksi) }
                .map { Isi.R(transaksi: $0.transaksi, pesanan: $0.pesanan) }
            if !struk.isEmpty { isi.struk = struk }
        }
        isi.versi = versiIsi(isi)
        return try JSONEncoder().encode(isi)
    }

    // MARK: Impor

    /// Mengganti semua data. Seluruh isi diperiksa dulu; bila ada yang salah, data lama tidak berubah.
    /// Kunci Face ID tidak ikut file: tetap seperti di HP ini.
    public static func impor(_ data: Data, _ context: ModelContext) throws {
        let isi = try baca(data)

        let faceID = try RenzoStore.pengaturan(context).faceID
        do {
            // Relasi ke Transaksi dilepas sekaligus dulu; menghapus satu per satu memperbarui daftar itu tiap kali.
            for p in try semua(Pocket.self, context) { (p.transaksi, p.transferMasuk) = ([], []) }
            for k in try semua(Kategori.self, context) { (k.transaksi, k.sub) = ([], []) }
            for b in try semua(Bills.self, context) { b.pembayaran = [] }
            try semua(AplikasiNotifikasi.self, context).forEach(context.delete)
            try semua(PerluDicek.self, context).forEach(context.delete)
            try semua(Transaksi.self, context).forEach(context.delete)
            try semua(Budget.self, context).forEach(context.delete)
            try semua(Bills.self, context).forEach(context.delete)
            try semua(Pocket.self, context).forEach(context.delete)
            try semua(Kategori.self, context).forEach(context.delete)
            try semua(Pemberitahuan.self, context).forEach(context.delete)
            try semua(Pengaturan.self, context).forEach(context.delete)
            try semua(IngatanJenis.self, context).forEach(context.delete)
            try semua(BagianSplit.self, context).forEach(context.delete)
            try semua(StrukSplit.self, context).forEach(context.delete)
            try pasang(isi, faceID: faceID, context)
            // Cadangan dari sebelum dua tingkat: dimigrasi dalam simpan yang sama.
            try Migrasi.ubah(context)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        PengenalPocket.bersihkan()
        PopupKonfirmasi.menyala = true
        Kabar.lupakanBelum()
        Urungan.generasi += 1
        Urungan.terakhir = nil
    }

    /// Isi file yang lolos semua pemeriksaan impor.
    private static func baca(_ data: Data) throws -> Isi {
        guard data.count <= ukuranMaksimum else { throw GalatCadangan.terlaluBesar }
        struct Versi: Decodable { var versi: Int }
        guard let v = try? JSONDecoder().decode(Versi.self, from: data) else { throw GalatCadangan.rusak }
        guard (1...versi).contains(v.versi) else { throw GalatCadangan.versiTidakDikenal }
        // Tanggal yang sangat jauh membuat layar yang berjalan bulan demi bulan macet.
        let pembaca = JSONDecoder()
        pembaca.dateDecodingStrategy = .custom { isian in
            let nilai = try isian.singleValueContainer()
            let tanggal = Date(timeIntervalSinceReferenceDate: try nilai.decode(Double.self))
            guard (Date.distantPast...Date.distantFuture).contains(tanggal) else {
                throw DecodingError.dataCorruptedError(in: nilai, debugDescription: "tanggal di luar batas")
            }
            return tanggal
        }
        // Jumlah baris app dibatasi dulu: file yang diubah orang tidak boleh membuat impor macet.
        guard var isi = try? pembaca.decode(Isi.self, from: data), isi.aplikasi.count <= 1_000 else {
            throw GalatCadangan.rusak
        }
        isi.aplikasi = samakanEjaan(isi.aplikasi)
        guard sah(isi) else { throw GalatCadangan.rusak }
        return isi
    }

    static func bisaDipulihkan(_ data: Data) -> Bool { (try? baca(data)) != nil }

    /// Satu app satu ejaan, supaya sambungannya terbaca sebagai app yang sama.
    private static func samakanEjaan(_ aplikasi: [Isi.A]) -> [Isi.A] {
        var ejaan: [String: String] = [:]
        return aplikasi.map { a in
            let kata = NamaTeks.kata(a.namaApp).joined(separator: " ")
            let kunci = kata.isEmpty ? a.namaApp : kata
            let nama = AplikasiDidukung.cocokkan(a.namaApp) ?? ejaan[kunci] ?? a.namaApp
            ejaan[kunci] = nama
            return Isi.A(namaApp: nama, pocket: a.pocket)
        }
    }

    private static func sah(_ isi: Isi) -> Bool {
        func unik<E: Hashable>(_ daftar: [E]) -> Bool { Set(daftar).count == daftar.count }
        // Lebih longgar daripada batas isian, supaya cadangan buatan Renzo selalu bisa dipulihkan,
        // tetapi jumlahnya tetap tidak bisa meluap.
        func wajar(_ n: Int) -> Bool { (1...Rupiah.maksimum * 10).contains(n) }
        func saldo(_ n: Int) -> Bool { (-Rupiah.maksimum * 100...Rupiah.maksimum * 100).contains(n) }
        func pendek(_ teks: String?...) -> Bool { teks.allSatisfy { ($0?.unicodeScalars.count ?? 0) <= 10_000 } }
        // Data baru diberi urutan terbesar + 1.
        func urut(_ n: Int) -> Bool { (0...1_000_000).contains(n) }
        let pocket = Set(isi.pocket.map(\.id))
        let kategori = Set(isi.kategori.map(\.id))
        let transaksi = Set(isi.transaksi.map(\.id))
        // Refund hanya menunjuk Pengeluaran lain; selain itu total bisa jadi minus.
        let pengeluaran = Set(isi.transaksi.filter { $0.jenis == .pengeluaran }.map(\.id))
        let bills = Set(isi.bills.map(\.id))
        func ada(_ id: UUID?, _ di: Set<UUID>) -> Bool { id.map(di.contains) ?? true }
        // Dua tingkat saja: induk harus Kategori dengan Jenis yang sama.
        let tingkatSatu = Set(isi.kategori.filter { $0.induk == nil }.map { "\($0.id) \($0.jenis.rawValue)" })
        func kali(_ n: Int?) -> Bool { n.map((0...IsianBills.kaliMaksimum).contains) ?? true }
        // Penyeimbang harus Penyesuaian, dan milik satu pembayaran saja.
        let penyesuaian = Set(isi.transaksi.filter { $0.jenis == .penyesuaian }.map(\.id))
        let penyeimbang = isi.transaksi.compactMap(\.kompensasi)
        func ingatan(_ teks: String?) -> Bool {
            guard let teks else { return true }
            let baris = teks.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            return baris.count <= KelolaBills.batasDiingat && baris.allSatisfy(KelolaBills.bisaDiingat)
        }

        let split = isi.split ?? []
        let struk = isi.struk ?? []
        let berSplit = Set(split.map(\.transaksi))

        // Saldo dan total dijumlahkan sebagai Int; file yang jumlahnya bisa meluap ditolak.
        let jumlah =
            isi.pocket.reduce(0) { $0 + abs(Double($1.saldoAwal)) }
            + isi.transaksi.reduce(0) { $0 + abs(Double($1.nominal)) }
            + split.reduce(0) { $0 + abs(Double($1.nominal)) }

        return jumlah <= 4e18 && isi.pocket.count <= 1_000 && isi.kategori.count <= 1_000 && isi.bills.count <= 1_000
            // Jauh di atas pemakaian wajar; file yang lebih besar membuat tiap notifikasi lambat.
            && isi.perluDicek.count <= batasPerluDicekImpor && isi.ingatan.count <= 50_000
            && isi.transaksi.allSatisfy { $0.tanggal >= Pencatat.tanggalAwal } && unik(isi.pocket.map(\.id)) && unik(isi.kategori.map(\.id)) && unik(isi.transaksi.map(\.id))
            && unik(isi.perluDicek.map(\.id)) && unik(isi.bills.map(\.id)) && unik(isi.pemberitahuan.map(\.id))
            && unik(isi.ingatan.map(\.sidik)) && isi.ingatan.allSatisfy { pendek($0.sidik) }
            && unik(isi.aplikasi.map { [$0.namaApp, $0.pocket.uuidString] }) && unik(isi.budget.map(\.kategori))
            && (1...31).contains(isi.pengaturan.tanggalMulaiPeriode)
            // Tanpa "Lainnya" di kedua jenis, mencatat tidak bisa jalan.
            && JenisKategori.allCases.allSatisfy { jenis in isi.kategori.contains { $0.jenis == jenis && $0.bawaan } }
            && isi.pocket.allSatisfy { saldo($0.saldoAwal) && urut($0.urutan) && pendek($0.nama) }
            && isi.kategori.allSatisfy { k in
                urut(k.urutan) && !(k.bawaan && k.dihapus == true) && pendek(k.nama, k.ikon) && [nil, "lainnya", "admin"].contains(k.tanda)
                    && (k.induk.map { tingkatSatu.contains("\($0) \(k.jenis.rawValue)") } ?? true)
            }
            && isi.aplikasi.allSatisfy {
                pocket.contains($0.pocket) && pendek($0.namaApp) && !$0.namaApp.contains(AplikasiNotifikasi.pemisah)
            }
            && isi.transaksi.allSatisfy {
                ($0.jenis == .penyesuaian ? saldo($0.nominal) : wajar($0.nominal))
                    && pocket.contains($0.pocket) && ada($0.pocketTujuan, pocket) && ada($0.kategori, kategori)
                    && ada($0.bills, bills) && ada($0.refundDari, pengeluaran) && $0.refundDari != $0.id
                    && pendek($0.judul, $0.namaTerbaca, $0.sidikGambar)
                    && ($0.nominalBillsSebelum.map(wajar) ?? true)
                    && ($0.kompensasi == nil || [.pengeluaran, .pemasukan].contains($0.jenis) && penyesuaian.contains($0.kompensasi!))
            }
            && Set(penyeimbang).count == penyeimbang.count
            && isi.perluDicek.allSatisfy {
                $0.nominal.map(wajar) ?? true && ada($0.pocket, pocket) && ada($0.pocketTujuan, pocket)
                    && ada($0.kategori, kategori) && ada($0.refundDari, pengeluaran)
                    && pendek($0.judul, $0.namaTerbaca, $0.namaApp, $0.sidik, $0.sidikGambar)
            }
            && isi.bills.allSatisfy {
                wajar($0.nominal) && ada($0.pocket, pocket) && ada($0.kategori, kategori) && pendek($0.nama)
                    && (1...IsianBills.setiapMaksimum).contains($0.setiap ?? 1)
                    && kali($0.berakhirSetelah) && kali($0.sudahDibayarAwal) && ingatan($0.namaDiingat)
            }
            && isi.budget.allSatisfy { wajar($0.nominal) && kategori.contains($0.kategori) }
            && isi.pemberitahuan.allSatisfy { pendek($0.judul, $0.isi) }
            && split.count <= 50_000 && unik(split.map(\.id)) && unik(struk.map(\.transaksi))
            && split.allSatisfy {
                pengeluaran.contains($0.transaksi) && pendek($0.nama) && ($0.nominal == 0 || wajar($0.nominal))
                    && urut($0.urutan) && $0.pembayaran.count <= 1_000
            }
            && struk.allSatisfy { berSplit.contains($0.transaksi) && $0.pesanan.count <= 100_000 }
            && splitMasukAkal(split, isi.transaksi)
    }

    /// Aturan yang dijaga `SplitBill.simpan`, dan satu pembayaran hanya untuk satu orang (kalau tidak, orang kedua
    /// tampil Lunas tanpa uang). Id pembayaran tanpa Transaksi, atau yang Pengeluaran asalnya sudah dipindah, tidak
    /// ditolak: app sendiri bisa meninggalkannya (pembayarannya dihapus atau diubah) dan tidak pernah dihitung.
    private static func splitMasukAkal(_ split: [Isi.X], _ transaksi: [Isi.T]) -> Bool {
        let nominal = Dictionary(transaksi.map { ($0.id, $0.nominal) }) { a, _ in a }
        let bayaran = split.flatMap(\.pembayaran)
        return Set(bayaran).count == bayaran.count
            && Dictionary(grouping: split, by: \.transaksi).allSatisfy { id, orang in
                let nama = orang.map { SplitBill.kunci($0.nama) }
                return orang.count >= 2 && orang.filter(\.saya).count == 1
                    && !nama.contains("") && Set(nama).count == nama.count
                    && orang.allSatisfy { $0.saya || $0.nominal >= 1 }
                    && orang.reduce(0) { $0 + $1.nominal } == nominal[id]
            }
    }

    private static func pasang(_ isi: Isi, faceID: Bool, _ context: ModelContext) throws {
        var pocket: [UUID: Pocket] = [:]
        var kategori: [UUID: Kategori] = [:]
        var bills: [UUID: Bills] = [:]
        var transaksi: [UUID: Transaksi] = [:]
        for p in isi.pocket {
            let baru = Pocket(nama: p.nama, jenis: p.jenis, saldoAwal: p.saldoAwal, urutan: p.urutan)
            (baru.id, baru.disembunyikan, baru.dibuat, baru.dihapus) = (p.id, p.disembunyikan, p.dibuat, p.dihapus ?? false)
            context.insert(baru)
            pocket[p.id] = baru
        }
        for k in isi.kategori {
            let baru = Kategori(nama: k.nama, jenis: k.jenis, ikon: k.ikon, bawaan: k.bawaan, urutan: k.urutan)
            (baru.id, baru.dihapus, baru.tanda) = (k.id, k.dihapus ?? false, k.tanda)
            context.insert(baru)
            kategori[k.id] = baru
        }
        for k in isi.kategori { kategori[k.id]!.induk = k.induk.flatMap { kategori[$0] } }
        try RenzoStore.namaiAdmin(context)
        // Kaitan ke Pocket yang dihapus dilepas, sama seperti `KelolaPocket.hapus`; Transaksinya tetap.
        func aktif(_ id: UUID?) -> Pocket? { id.flatMap { pocket[$0] }.flatMap { $0.dihapus ? nil : $0 } }
        var terpakai: Set<String> = []
        for a in isi.aplikasi {
            guard let p = aktif(a.pocket) else { continue }
            context.insert(AplikasiNotifikasi.baris(a.namaApp, p, terpakai: &terpakai))
        }
        for b in isi.bills {
            let baru = Bills(
                jenis: b.jenis, nama: b.nama, nominal: b.nominal, jatuhTempoPertama: b.jatuhTempoPertama,
                ulang: b.ulang, setiap: b.setiap ?? 1, pocket: nil, kategori: nil, pengingat: b.pengingat)
            (baru.id, baru.otomatis, baru.berakhirSetelah) = (b.id, b.otomatis, b.berakhirSetelah)
            (baru.sudahDibayarAwal, baru.namaDiingat) = (b.sudahDibayarAwal ?? 0, b.namaDiingat)
            context.insert(baru)
            baru.pocket = aktif(b.pocket)
            baru.kategori = b.kategori.flatMap { kategori[$0] }
            bills[b.id] = baru
        }
        for t in isi.transaksi {
            let baru = Transaksi(
                jenis: t.jenis, nominal: t.nominal, judul: t.judul, tanggal: t.tanggal, pocket: nil,
                namaTerbaca: t.namaTerbaca, jatuhTempoDibayar: t.jatuhTempoDibayar, sumber: t.sumber)
            (baru.id, baru.notifikasiDibuang, baru.pengirim, baru.dibuat) =
                (t.id, t.notifikasiDibuang, t.pengirim, t.dibuat)
            baru.sidikGambar = t.sidikGambar
            (baru.nominalBillsSebelum, baru.kompensasi) = (t.nominalBillsSebelum, t.kompensasi)
            context.insert(baru)
            transaksi[t.id] = baru
        }
        // Diisi dari sisi induk, sekali per induk.
        func anak(_ induk: (Isi.T) -> UUID?) -> [UUID: [Transaksi]] {
            isi.transaksi.reduce(into: [:]) { hasil, t in
                if let id = induk(t) { hasil[id, default: []].append(transaksi[t.id]!) }
            }
        }
        for (id, daftar) in anak(\.pocket) { pocket[id]!.transaksi = daftar }
        for (id, daftar) in anak(\.pocketTujuan) { pocket[id]!.transferMasuk = daftar }
        for (id, daftar) in anak(\.kategori) { kategori[id]!.transaksi = daftar }
        for (id, daftar) in anak(\.bills) { bills[id]!.pembayaran = daftar }
        for t in isi.transaksi { transaksi[t.id]!.refundDari = t.refundDari.flatMap { transaksi[$0] } }
        // Sesudah relasinya terisi, karena jejak memuat Pocket dan Kategori.
        for t in isi.transaksi where t.sumber != .manual { Pencatat.tandaiDipulihkan(transaksi[t.id]!) }
        for d in isi.perluDicek {
            let baru = PerluDicek(
                sumber: d.sumber, nominal: d.nominal, jenis: d.jenis, judul: d.judul, tanggal: d.tanggal, pocket: nil,
                namaTerbaca: d.namaTerbaca)
            (baru.id, baru.dibuat, baru.pengirim, baru.namaApp, baru.gantikan, baru.belumPasti) =
                (d.id, d.dibuat, d.pengirim, d.namaApp, d.gantikan, d.belumPasti)
            (baru.sidik, baru.jenisDipilih, baru.sidikGambar) = (d.sidik, d.jenisDipilih, d.sidikGambar)
            baru.indukBiaya = d.indukBiaya
            context.insert(baru)
            baru.pocket = aktif(d.pocket)
            baru.pocketTujuan = aktif(d.pocketTujuan)
            baru.kategori = d.kategori.flatMap { kategori[$0] }
            baru.refundDari = d.refundDari.flatMap { transaksi[$0] }
        }
        for g in isi.budget {
            let baru = Budget(kategori: kategori[g.kategori]!, nominal: g.nominal)
            context.insert(baru)
        }
        // Kabar lama dipotong, bukan ditolak: daftarnya tumbuh terus di cadangan milik sendiri.
        for n in isi.pemberitahuan.sorted(by: { $0.tanggal > $1.tanggal }).prefix(batasPemberitahuan) {
            let baru = Pemberitahuan(jenis: n.jenis, judul: n.judul, isi: n.isi, tanggal: n.tanggal)
            (baru.id, baru.dibaca, baru.sasaran) = (n.id, n.dibaca, n.sasaran)
            context.insert(baru)
        }
        for i in isi.ingatan where !Kebiasaan.pribadi(i.sidik) {
            context.insert(IngatanJenis(sidik: i.sidik, jenis: i.jenis))
        }
        for x in isi.split ?? [] {
            let baru = BagianSplit(
                transaksi: x.transaksi, nama: x.nama, nominal: x.nominal, saya: x.saya, urutan: x.urutan)
            (baru.id, baru.diikhlaskan, baru.dibuat, baru.pembayaran) = (x.id, x.diikhlaskan, x.dibuat, x.pembayaran)
            context.insert(baru)
        }
        for r in isi.struk ?? [] { context.insert(StrukSplit(transaksi: r.transaksi, pesanan: r.pesanan)) }
        let s = try RenzoStore.pengaturan(context)
        (s.tanggalMulaiPeriode, s.faceID, s.saldoDisembunyikan, s.pocketTerakhir, s.pembukaanSelesai) =
            (isi.pengaturan.tanggalMulaiPeriode, faceID, isi.pengaturan.saldoDisembunyikan,
             // Selalu selesai: kunci Face ID baru berlaku sesudah pembukaan.
             isi.pengaturan.pocketTerakhir, true)
    }

    // MARK: CSV

    public static func csv(_ context: ModelContext) throws -> Data {
        /// Teks yang diawali tanda rumus diberi petik supaya spreadsheet tidak menjalankannya.
        func sel(_ teks: String) -> String {
            // Spasi dan huruf tak terlihat di depan tidak menyembunyikan rumus.
            let awal = teks.unicodeScalars.first { s in
                !s.properties.isWhitespace && s.properties.generalCategory != .format
                    && s.properties.generalCategory != .control
            }
            let rumus = awal.map { "=+-@＝＋－＠".unicodeScalars.contains($0) } == true
            let aman = rumus || teks.hasPrefix("\t") || teks.hasPrefix("\r") ? "'" + teks : teks
            return "\"" + aman.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH:mm"
        func nama(_ k: Kategori) -> String { k.dihapus ? "\(k.nama) (Dihapus)" : k.nama }
        func namaPocket(_ p: Pocket?) -> String { p.map { $0.dihapus ? "\($0.nama) (Dihapus)" : $0.nama } ?? "" }
        // Nama yang dihapus bisa dipakai lagi: ditandai supaya keduanya tidak tertukar.
        func jalur(_ k: Kategori) -> String { k.induk.map { "\(nama($0)) › \(nama(k))" } ?? nama(k) }
        let baris = try context.fetch(FetchDescriptor<Transaksi>(sortBy: [SortDescriptor(\.tanggal)])).map { t in
            [
                format.string(from: t.tanggal), t.jenis.rawValue, sel(t.judul), String(t.nominal),
                sel(namaPocket(t.pocket)), sel(namaPocket(t.pocketTujuan)), sel(t.kategori.map(jalur) ?? ""),
                t.sumber.rawValue,
            ].joined(separator: ",")
        }
        let kepala = "Tanggal,Jenis,Judul,Nominal,Pocket,Pocket tujuan,Kategori,Sumber"
        return Data(([kepala] + baris).joined(separator: "\r\n").utf8)
    }
}
