import Foundation
import SwiftData

public enum GalatCadangan: Error, Equatable {
    case terlaluBesar, rusak, versiTidakDikenal
}

/// Cadangan data: satu file JSON berisi semua data, tidak terenkripsi. Layar yang membagikannya harus
/// memberi tahu pemilik, dan menghapus file sementaranya setelah dibagikan atau dibatalkan.
public enum Cadangan {
    static let versi = 3
    /// Versi 3 hanya dipakai bila ada app yang tersambung ke lebih dari satu Pocket; build lama menolaknya.
    private static func versiIsi(_ aplikasi: [Isi.A]) -> Int {
        Set(aplikasi.map(\.namaApp)).count < aplikasi.count ? versi : 2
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

        struct I: Codable { var sidik: String, jenis: JenisTransaksi }
        struct P: Codable {
            var id: UUID, nama: String, jenis: JenisPocket, saldoAwal: Int, disembunyikan: Bool, urutan: Int, dibuat: Date
        }
        struct A: Codable { var namaApp: String, pocket: UUID }
        struct K: Codable { var id: UUID, nama: String, jenis: JenisKategori, ikon: String, bawaan: Bool, urutan: Int }
        struct T: Codable {
            var id: UUID, jenis: JenisTransaksi, nominal: Int, judul: String, namaTerbaca: String?, tanggal: Date
            var pocket: UUID, pocketTujuan: UUID?, kategori: UUID?, bills: UUID?, jatuhTempoDibayar: Date?
            var refundDari: UUID?, sumber: Sumber, notifikasiDibuang: Bool, pengirim: UUID?, dibuat: Date
            var sidikGambar: String?
        }
        struct D: Codable {
            var id: UUID, sumber: Sumber, nominal: Int?, jenis: JenisTransaksi, namaTerbaca: String?, judul: String
            var tanggal: Date, pocket: UUID?, pocketTujuan: UUID?, kategori: UUID?, refundDari: UUID?, dibuat: Date
            var pengirim: UUID?, namaApp: String?, gantikan: UUID?, belumPasti: Bool, sidik: String?, jenisDipilih: Bool
            var sidikGambar: String?
        }
        struct B: Codable {
            var id: UUID, jenis: JenisBills, nama: String, nominal: Int, jatuhTempoPertama: Date, ulang: Ulang
            /// Tidak ada di versi 1.
            var setiap: Int?
            var pocket: UUID?, kategori: UUID?, pengingat: Bool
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

    public static func ekspor(_ context: ModelContext) throws -> Data {
        let s = try RenzoStore.pengaturan(context)
        let aplikasi = try semua(AplikasiNotifikasi.self, context).compactMap { a in
            a.pocket.map { Isi.A(namaApp: a.app, pocket: $0.id) }
        }
        let isi = Isi(
            versi: versiIsi(aplikasi),
            pocket: try semua(Pocket.self, context).map {
                .init(
                    id: $0.id, nama: $0.nama, jenis: $0.jenis, saldoAwal: $0.saldoAwal,
                    disembunyikan: $0.disembunyikan, urutan: $0.urutan, dibuat: $0.dibuat)
            },
            aplikasi: aplikasi,
            kategori: try semua(Kategori.self, context).map {
                .init(id: $0.id, nama: $0.nama, jenis: $0.jenis, ikon: $0.ikon, bawaan: $0.bawaan, urutan: $0.urutan)
            },
            transaksi: try semua(Transaksi.self, context).compactMap { t in
                t.pocket.map { pocket in
                    .init(
                        id: t.id, jenis: t.jenis, nominal: t.nominal, judul: t.judul, namaTerbaca: t.namaTerbaca,
                        tanggal: t.tanggal, pocket: pocket.id, pocketTujuan: t.pocketTujuan?.id,
                        kategori: t.kategori?.id, bills: t.bills?.id, jatuhTempoDibayar: t.jatuhTempoDibayar,
                        refundDari: t.refundDari?.id, sumber: t.sumber, notifikasiDibuang: t.notifikasiDibuang,
                        pengirim: t.pengirim, dibuat: t.dibuat, sidikGambar: t.sidikGambar)
                }
            },
            perluDicek: try semua(PerluDicek.self, context).map {
                .init(
                    id: $0.id, sumber: $0.sumber, nominal: $0.nominal, jenis: $0.jenis, namaTerbaca: $0.namaTerbaca,
                    judul: $0.judul, tanggal: $0.tanggal, pocket: $0.pocket?.id, pocketTujuan: $0.pocketTujuan?.id,
                    kategori: $0.kategori?.id, refundDari: $0.refundDari?.id, dibuat: $0.dibuat,
                    pengirim: $0.pengirim, namaApp: $0.namaApp, gantikan: $0.gantikan, belumPasti: $0.belumPasti,
                    sidik: $0.sidik, jenisDipilih: $0.jenisDipilih, sidikGambar: $0.sidikGambar)
            },
            bills: try semua(Bills.self, context).map {
                .init(
                    id: $0.id, jenis: $0.jenis, nama: $0.nama, nominal: $0.nominal,
                    jatuhTempoPertama: $0.jatuhTempoPertama, ulang: $0.ulang, setiap: $0.setiap,
                    pocket: $0.pocket?.id,
                    kategori: $0.kategori?.id, pengingat: $0.pengingat)
            },
            budget: try semua(Budget.self, context).compactMap { b in
                b.kategori.map { .init(kategori: $0.id, nominal: b.nominal) }
            },
            pemberitahuan: try semua(Pemberitahuan.self, context).map {
                .init(
                    id: $0.id, jenis: $0.jenis, judul: $0.judul, isi: $0.isi, tanggal: $0.tanggal, dibaca: $0.dibaca,
                    sasaran: $0.sasaran)
            },
            pengaturan: .init(
                tanggalMulaiPeriode: s.tanggalMulaiPeriode, saldoDisembunyikan: s.saldoDisembunyikan,
                pocketTerakhir: s.pocketTerakhir, pembukaanSelesai: s.pembukaanSelesai),
            ingatan: try semua(IngatanJenis.self, context).map { .init(sidik: $0.sidik, jenis: $0.jenis) })
        return try JSONEncoder().encode(isi)
    }

    // MARK: Impor

    /// Mengganti semua data. Seluruh isi diperiksa dulu; bila ada yang salah, data lama tidak berubah.
    /// Kunci Face ID tidak ikut file: tetap seperti di HP ini.
    public static func impor(_ data: Data, _ context: ModelContext) throws {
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

        let faceID = try RenzoStore.pengaturan(context).faceID
        do {
            // Relasi ke Transaksi dilepas sekaligus dulu; menghapus satu per satu memperbarui daftar itu tiap kali.
            for p in try semua(Pocket.self, context) { (p.transaksi, p.transferMasuk) = ([], []) }
            for k in try semua(Kategori.self, context) { k.transaksi = [] }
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
            try pasang(isi, faceID: faceID, context)
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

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
        let bills = Set(isi.bills.map(\.id))
        func ada(_ id: UUID?, _ di: Set<UUID>) -> Bool { id.map(di.contains) ?? true }

        // Saldo dan total dijumlahkan sebagai Int; file yang jumlahnya bisa meluap ditolak.
        let jumlah =
            isi.pocket.reduce(0) { $0 + abs(Double($1.saldoAwal)) }
            + isi.transaksi.reduce(0) { $0 + abs(Double($1.nominal)) }

        return jumlah <= 4e18 && isi.pocket.count <= 1_000 && isi.kategori.count <= 1_000 && isi.bills.count <= 1_000
            && isi.transaksi.allSatisfy { $0.tanggal >= Pencatat.tanggalAwal } && unik(isi.pocket.map(\.id)) && unik(isi.kategori.map(\.id)) && unik(isi.transaksi.map(\.id))
            && unik(isi.perluDicek.map(\.id)) && unik(isi.bills.map(\.id)) && unik(isi.pemberitahuan.map(\.id))
            && unik(isi.ingatan.map(\.sidik)) && isi.ingatan.allSatisfy { pendek($0.sidik) }
            && unik(isi.aplikasi.map { [$0.namaApp, $0.pocket.uuidString] }) && unik(isi.budget.map(\.kategori))
            && (1...31).contains(isi.pengaturan.tanggalMulaiPeriode)
            // Tanpa "Lainnya" di kedua jenis, mencatat tidak bisa jalan.
            && JenisKategori.allCases.allSatisfy { jenis in isi.kategori.contains { $0.jenis == jenis && $0.bawaan } }
            && isi.pocket.allSatisfy { saldo($0.saldoAwal) && urut($0.urutan) && pendek($0.nama) }
            && isi.kategori.allSatisfy { urut($0.urutan) && pendek($0.nama, $0.ikon) }
            && isi.aplikasi.allSatisfy {
                pocket.contains($0.pocket) && pendek($0.namaApp) && !$0.namaApp.contains(AplikasiNotifikasi.pemisah)
            }
            && isi.transaksi.allSatisfy {
                ($0.jenis == .penyesuaian ? saldo($0.nominal) : wajar($0.nominal))
                    && pocket.contains($0.pocket) && ada($0.pocketTujuan, pocket) && ada($0.kategori, kategori)
                    && ada($0.bills, bills) && ada($0.refundDari, transaksi) && pendek($0.judul, $0.namaTerbaca, $0.sidikGambar)
            }
            && isi.perluDicek.allSatisfy {
                $0.nominal.map(wajar) ?? true && ada($0.pocket, pocket) && ada($0.pocketTujuan, pocket)
                    && ada($0.kategori, kategori) && ada($0.refundDari, transaksi)
                    && pendek($0.judul, $0.namaTerbaca, $0.namaApp, $0.sidik, $0.sidikGambar)
            }
            && isi.bills.allSatisfy {
                wajar($0.nominal) && ada($0.pocket, pocket) && ada($0.kategori, kategori) && pendek($0.nama)
                    && (1...IsianBills.setiapMaksimum).contains($0.setiap ?? 1)
            }
            && isi.budget.allSatisfy { wajar($0.nominal) && kategori.contains($0.kategori) }
            && isi.pemberitahuan.allSatisfy { pendek($0.judul, $0.isi) }
    }

    private static func pasang(_ isi: Isi, faceID: Bool, _ context: ModelContext) throws {
        var pocket: [UUID: Pocket] = [:]
        var kategori: [UUID: Kategori] = [:]
        var bills: [UUID: Bills] = [:]
        var transaksi: [UUID: Transaksi] = [:]
        for p in isi.pocket {
            let baru = Pocket(nama: p.nama, jenis: p.jenis, saldoAwal: p.saldoAwal, urutan: p.urutan)
            (baru.id, baru.disembunyikan, baru.dibuat) = (p.id, p.disembunyikan, p.dibuat)
            context.insert(baru)
            pocket[p.id] = baru
        }
        for k in isi.kategori {
            let baru = Kategori(nama: k.nama, jenis: k.jenis, ikon: k.ikon, bawaan: k.bawaan, urutan: k.urutan)
            baru.id = k.id
            context.insert(baru)
            kategori[k.id] = baru
        }
        try RenzoStore.namaiAdmin(context)
        var terpakai: Set<String> = []
        for a in isi.aplikasi {
            context.insert(AplikasiNotifikasi.baris(a.namaApp, pocket[a.pocket]!, terpakai: &terpakai))
        }
        for b in isi.bills {
            let baru = Bills(
                jenis: b.jenis, nama: b.nama, nominal: b.nominal, jatuhTempoPertama: b.jatuhTempoPertama,
                ulang: b.ulang, setiap: b.setiap ?? 1, pocket: nil, kategori: nil, pengingat: b.pengingat)
            baru.id = b.id
            context.insert(baru)
            baru.pocket = b.pocket.flatMap { pocket[$0] }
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
            context.insert(baru)
            baru.pocket = d.pocket.flatMap { pocket[$0] }
            baru.pocketTujuan = d.pocketTujuan.flatMap { pocket[$0] }
            baru.kategori = d.kategori.flatMap { kategori[$0] }
            baru.refundDari = d.refundDari.flatMap { transaksi[$0] }
        }
        for g in isi.budget {
            let baru = Budget(kategori: kategori[g.kategori]!, nominal: g.nominal)
            context.insert(baru)
        }
        for n in isi.pemberitahuan {
            let baru = Pemberitahuan(jenis: n.jenis, judul: n.judul, isi: n.isi, tanggal: n.tanggal)
            (baru.id, baru.dibaca, baru.sasaran) = (n.id, n.dibaca, n.sasaran)
            context.insert(baru)
        }
        for i in isi.ingatan { context.insert(IngatanJenis(sidik: i.sidik, jenis: i.jenis)) }
        let s = try RenzoStore.pengaturan(context)
        (s.tanggalMulaiPeriode, s.faceID, s.saldoDisembunyikan, s.pocketTerakhir, s.pembukaanSelesai) =
            (isi.pengaturan.tanggalMulaiPeriode, faceID, isi.pengaturan.saldoDisembunyikan,
             isi.pengaturan.pocketTerakhir, isi.pengaturan.pembukaanSelesai)
    }

    // MARK: CSV

    public static func csv(_ context: ModelContext) throws -> Data {
        /// Teks yang diawali tanda rumus diberi petik supaya spreadsheet tidak menjalankannya.
        func sel(_ teks: String) -> String {
            let aman = teks.unicodeScalars.first.map { "=+-@\t\r".unicodeScalars.contains($0) } == true
                ? "'" + teks : teks
            return "\"" + aman.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH:mm"
        let baris = try context.fetch(FetchDescriptor<Transaksi>(sortBy: [SortDescriptor(\.tanggal)])).map { t in
            [
                format.string(from: t.tanggal), t.jenis.rawValue, sel(t.judul), String(t.nominal),
                sel(t.pocket?.nama ?? ""), sel(t.pocketTujuan?.nama ?? ""), sel(t.kategori?.nama ?? ""),
                t.sumber.rawValue,
            ].joined(separator: ",")
        }
        let kepala = "Tanggal,Jenis,Judul,Nominal,Pocket,Pocket tujuan,Kategori,Sumber"
        return Data(([kepala] + baris).joined(separator: "\r\n").utf8)
    }
}
