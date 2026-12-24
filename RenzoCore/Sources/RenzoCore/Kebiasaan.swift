import Foundation
import SwiftData

/// Satu hal yang diingat tentang sebuah nama, untuk "Yang Diingat Renzo".
public struct Ingatan: Identifiable, Equatable, Sendable {
    public let id: String
    public let nama: String
    public let jenis: JenisTransaksi
    public let sendiri: Bool
    /// Arah uang koreksinya; nama sendiri berlaku dua arah.
    public let masuk: Bool?
}

/// Kebiasaan pemilik, semuanya dihitung di HP ini. Koreksi per nama dan nama sendiri menumpang di `IngatanJenis`
/// dengan sidik berawalan (tanpa versi skema baru), dan tidak ikut cadangan. Yang lain dihitung langsung dari
/// Transaksi, jadi ikut hilang bila Transaksinya dihapus.
public enum Kebiasaan {
    private static let awalanNama = "nama:", awalanSendiri = "sendiri:"
    /// Di depan `PerluDicek.sidik`: arah uangnya jelas dan namanya terbaca, jadi koreksinya milik nama itu saja.
    private static let awalanJelas = "jelas:"

    static func pribadi(_ sidik: String) -> Bool { sidik.hasPrefix(awalanNama) || sidik.hasPrefix(awalanSendiri) }

    static func tandai(_ sidik: String?, masuk: Bool) -> String? {
        sidik.map { awalanJelas + (masuk ? "masuk:" : "keluar:") + $0 }
    }

    /// Ditambahkan bila Jenis Transfer-nya berasal dari ingatan, bukan dari kalimatnya.
    static let tandaDipakai = "ingat:"

    static func dariIngatan(_ sidik: String?) -> Bool {
        sidik.map { arah($0) != nil && $0.contains(":" + tandaDipakai) } == true
    }

    /// Arah uang dari tandanya; `nil` bila kalimatnya tidak jelas atau tanpa nama.
    static func arah(_ sidik: String?) -> Bool? {
        guard let sidik, sidik.hasPrefix(awalanJelas) else { return nil }
        return sidik.dropFirst(awalanJelas.count).hasPrefix("masuk:")
    }

    /// Nama yang dipotong atau disamarkan bank tidak pernah diingat.
    static func utuh(_ nama: String) -> Bool {
        !NamaTeks.kata(nama).isEmpty && nama.range(of: #"[*•…]|\.\.|[xX]{3}"#, options: .regularExpression) == nil
    }

    /// Nama sendiri: paling sedikit dua kata, dan bukan nama Pocket atau app.
    private static func bisaSendiri(_ nama: String, _ context: ModelContext) throws -> Bool {
        guard utuh(nama), NamaTeks.kata(nama).count >= 2 else { return false }
        let lain = try context.fetch(FetchDescriptor<Pocket>()).map(\.nama) + AplikasiDidukung.semua
        return !lain.contains { NamaTeks.sama($0, nama) }
    }

    public static func diingat(_ context: ModelContext) throws -> [Ingatan] {
        try context.fetch(FetchDescriptor<IngatanJenis>()).compactMap { i in
            if i.sidik.hasPrefix(awalanSendiri) {
                // Jawaban "bukan" hanya supaya tidak ditanya lagi.
                guard i.jenis == .transfer else { return nil }
                return Ingatan(
                    id: i.sidik, nama: String(i.sidik.dropFirst(awalanSendiri.count)), jenis: i.jenis, sendiri: true,
                    masuk: nil)
            }
            guard i.sidik.hasPrefix(awalanNama) else { return nil }
            let bagian = i.sidik.split(separator: ":", maxSplits: 2).map(String.init)
            guard bagian.count == 3 else { return nil }
            return Ingatan(id: i.sidik, nama: bagian[2], jenis: i.jenis, sendiri: false, masuk: bagian[1] == "masuk")
        }
        .sorted { $0.nama.localizedCaseInsensitiveCompare($1.nama) == .orderedAscending }
    }

    public static func lupakan(_ id: String, _ context: ModelContext) throws {
        guard pribadi(id) else { return }
        let query = FetchDescriptor<IngatanJenis>(predicate: #Predicate { $0.sidik == id })
        try context.fetch(query).forEach(context.delete)
        try context.simpanAtauBatal()
    }

    private static func sendiri(_ nama: String, _ context: ModelContext) throws -> IngatanJenis? {
        try context.fetch(FetchDescriptor<IngatanJenis>()).first {
            $0.sidik.hasPrefix(awalanSendiri) && NamaTeks.sama(String($0.sidik.dropFirst(awalanSendiri.count)), nama)
        }
    }

    static func namaSendiri(_ nama: String, _ context: ModelContext) throws -> Bool {
        try sendiri(nama, context)?.jenis == .transfer
    }

    /// Nama sendiri, nama yang dikoreksi jadi Transfer, atau nama yang terpotong.
    static func mungkinSendiri(_ nama: String, _ context: ModelContext) throws -> Bool {
        if !utuh(nama) { return true }
        if try sendiri(nama, context)?.jenis == .transfer { return true }
        return try [true, false].contains { try koreksiNama(nama, masuk: $0, context).first?.jenis == .transfer }
    }

    private static func koreksiNama(_ nama: String, masuk: Bool, _ context: ModelContext) throws -> [IngatanJenis] {
        let awalan = awalanNama + (masuk ? "masuk:" : "keluar:")
        return try context.fetch(FetchDescriptor<IngatanJenis>()).filter {
            $0.sidik.hasPrefix(awalan) && NamaTeks.sama(String($0.sidik.dropFirst(awalan.count)), nama)
        }
    }

    /// Jenis untuk hasil baca baru dengan arah yang jelas. `nil`: ikuti kalimatnya.
    static func jenis(_ nama: String, masuk: Bool, _ context: ModelContext) throws -> JenisTransaksi? {
        guard utuh(nama) else { return nil }
        if try sendiri(nama, context)?.jenis == .transfer { return .transfer }
        return try koreksiNama(nama, masuk: masuk, context).first?.jenis
    }

    /// Koreksi per nama. Tidak pernah membalik arah uang: hanya Pemasukan atau Transfer masuk, Pengeluaran atau
    /// Transfer keluar. Belum menyimpan.
    static func ingat(_ nama: String, masuk: Bool, _ jenis: JenisTransaksi, _ context: ModelContext) throws {
        guard utuh(nama), jenis == .transfer || jenis == (masuk ? .pemasukan : .pengeluaran),
            // Nama sendiri tetap diingat walau sekali ini dijadikan Pemasukan.
            try sendiri(nama, context)?.jenis != .transfer
        else { return }
        try koreksiNama(nama, masuk: masuk, context).forEach(context.delete)
        context.insert(IngatanJenis(sidik: awalanNama + (masuk ? "masuk:" : "keluar:") + nama, jenis: jenis))
    }

    /// "Ini nama kamu sendiri?": ada isinya bila kiriman dari nama itu baru saja dijadikan Transfer dan belum pernah
    /// dijawab.
    public static func namaDitanyakan(_ p: PerluDicek, _ context: ModelContext) throws -> String? {
        guard p.jenis == .transfer, arah(p.sidik) == true, let nama = p.namaTerbaca,
            try bisaSendiri(nama, context), try sendiri(nama, context) == nil
        else { return nil }
        return nama
    }

    public static func jawabNamaSendiri(_ p: PerluDicek, ya: Bool, _ context: ModelContext) throws {
        guard let nama = try namaDitanyakan(p, context) else { return }
        context.insert(IngatanJenis(sidik: awalanSendiri + nama, jenis: ya ? .transfer : .pemasukan))
        try context.simpanAtauBatal()
    }

    private static func bernama(_ nama: String, _ jenis: JenisTransaksi, _ context: ModelContext) throws -> [Transaksi] {
        try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.namaTerbaca != nil }))
            .filter { $0.jenis == jenis && NamaTeks.sama($0.namaTerbaca!, nama) }
    }

    /// "Lebih besar dari biasanya": 5 kali nilai tengah atau lebih, sesudah 3 Transaksi dengan nama itu. Hanya tanda.
    public static func lebihBesar(_ p: PerluDicek, _ context: ModelContext) throws -> Bool {
        guard let nama = p.namaTerbaca, let nominal = p.nominal else { return false }
        let lalu = try bernama(nama, p.jenis, context).map(\.nominal).sorted()
        return lalu.count >= 3 && nominal / 5 >= lalu[lalu.count / 2]
    }

    /// Paling banyak 3 Kategori (bukan sub) untuk ditaruh di atas daftar, hanya bila namanya kosong atau baru dan
    /// sudah ada 5 Transaksi. Tidak mengisi apa pun.
    public static func kategoriMungkin(
        _ p: PerluDicek, _ context: ModelContext, kalender: Calendar = .renzo
    ) throws -> [Kategori] {
        guard p.jenis == .pengeluaran || p.jenis == .pemasukan else { return [] }
        if let nama = p.namaTerbaca, try !bernama(nama, p.jenis, context).isEmpty { return [] }
        let lalu = try context.fetch(FetchDescriptor<Transaksi>())
            .filter { $0.jenis == p.jenis && $0.kategori?.dihapus == false }
        guard lalu.count >= 5 else { return [] }
        let jam = kalender.component(.hour, from: p.tanggal)
        let hari = kalender.component(.weekday, from: p.tanggal)
        var nilai: [UUID: (kategori: Kategori, skor: Int)] = [:]
        for t in lalu {
            guard let kategori = t.kategori.map({ $0.induk ?? $0 }), !kategori.dihapus else { continue }
            let selisih = abs(kalender.component(.hour, from: t.tanggal) - jam)
            let mirip = [
                p.pocket != nil && t.pocket === p.pocket, min(selisih, 24 - selisih) <= 2,
                kalender.component(.weekday, from: t.tanggal) == hari,
                p.nominal.map { $0 / 2 <= t.nominal && t.nominal / 2 <= $0 } == true,
            ]
            nilai[kategori.id, default: (kategori, 0)].skor += 1 + mirip.filter { $0 }.count
        }
        return nilai.values.sorted { ($0.skor, $1.kategori.urutan) > ($1.skor, $0.kategori.urutan) }
            .prefix(3).map(\.kategori)
    }
}
