import Foundation
import SwiftData

/// App yang sudah dimuat di shortcut utama (PRD §2). Sumber tunggal untuk layar Aplikasi notifikasi dan pencocokan nama.
public enum AplikasiDidukung {
    public enum Kelompok: String, CaseIterable, Sendable {
        case bank = "Bank"
        case bankDigital = "Bank digital"
        case ewallet = "E-wallet"
    }

    public static func daftar(_ kelompok: Kelompok) -> [String] {
        switch kelompok {
        case .bank:
            [
                "myBCA", "BCA mobile", "Livin' by Mandiri", "BRImo", "wondr by BNI", "BYOND by BSI", "OCTO",
                "Permata ME", "D-Bank PRO",
            ]
        case .bankDigital: ["Jago", "SeaBank", "blu", "Jenius", "neobank", "Allo Bank", "Superbank", "Krom"]
        case .ewallet: ["GoPay", "Gojek", "OVO", "DANA", "ShopeePay", "Shopee", "LinkAja", "AstraPay"]
        }
    }

    public static var semua: [String] { Kelompok.allCases.flatMap(daftar) }

    /// Sama dengan daftar bundle ID di `scripts/buat-shortcut.py`.
    private static let idKeNama: [String: String] = [
        "com.bca.mybca.omni": "myBCA", "com.bca.bcamobile": "BCA mobile", "id.bmri.livin": "Livin' by Mandiri",
        "id.co.bri.newbrimobile": "BRImo", "id.bni.wondr": "wondr by BNI", "co.id.bankbsi.superapp": "BYOND by BSI",
        "com.cimbniaga.CIMB": "OCTO", "net.myinfosys.PermataMobileX": "Permata ME", "com.dbank.mobile": "D-Bank PRO",
        "com.jago.digitalBanking": "Jago", "id.co.bankbkemobile.digitalbank": "SeaBank", "com.bcadigital.blu": "blu",
        "com.btpn.jenius.dc": "Jenius", "com.bank.neo": "neobank", "com.allo.allobank": "Allo Bank",
        "id.co.bankfama.app": "Superbank", "com.krom.ios": "Krom", "com.go-jek.gopay": "GoPay",
        "com.go-jek.ios": "Gojek", "ovo.id": "OVO", "id.dana.app": "DANA", "com.shopeepay.id": "ShopeePay",
        "com.beeasy.shopee.id": "Shopee", "com.telkomsel.wallet": "LinkAja", "com.ada.astrapay": "AstraPay",
    ]

    public static func nama(idApp: String?) -> String? { idApp.flatMap { idKeNama[$0] } }

    /// Nama baku untuk nama app dari Shortcuts. Nama pendek ("Livin'") cocok bila awal katanya sama dan
    /// calonnya hanya satu. `tambahan`: app di luar daftar yang dicentang lewat shortcut kedua.
    public static func cocokkan(_ nama: String, tambahan: [String] = []) -> String? {
        // Nama lama Permata di PRD.
        let dicari = NamaTeks.kata(NamaTeks.sama(nama, "PermataMobile X") ? "Permata ME" : nama)
        guard !dicari.isEmpty else { return nil }
        let calon = Set(semua + tambahan)
        if let sama = calon.first(where: { NamaTeks.kata($0) == dicari }) { return sama }
        let mirip = calon.filter {
            let k = NamaTeks.kata($0)
            return k.starts(with: dicari) || dicari.starts(with: k)
        }
        return mirip.count == 1 ? mirip.first : nil
    }
}

enum NamaTeks {
    /// Huruf besar, spasi ganda, dan tanda baca tidak membedakan nama.
    static func kata(_ teks: String) -> [String] {
        teks.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    public static let panjangMaksimum = 100

    static func rapikan(_ nama: String) -> String {
        String(nama.trimmingCharacters(in: .whitespacesAndNewlines).prefix(panjangMaksimum))
    }

    static func sama(_ a: String, _ b: String) -> Bool {
        // Nama tanpa huruf atau angka (emoji) dibandingkan apa adanya.
        let (x, y) = (kata(a), kata(b))
        return x.isEmpty && y.isEmpty ? a == b : x == y
    }
}

public enum GalatPocket: Error, Equatable {
    case namaKosong
    case namaSudahDipakai
    case saldoAwalNegatif
    case tunaiTanpaAplikasi
    case aplikasiDipakai(namaApp: String, pocket: String)
}

public enum KelolaPocket {
    /// Tidak menyimpan apa pun bila ada isian yang salah.
    @discardableResult
    public static func buat(
        nama: String, jenis: JenisPocket, saldoAwal: Int, aplikasi: Set<String> = [], _ context: ModelContext
    ) throws -> Pocket {
        let (nama, semua) = try periksaIsian(nama, saldoAwal, kecuali: nil, context)
        try periksa(aplikasi, untuk: nil, jenis, context)

        let pocket = Pocket(
            nama: nama, jenis: jenis, saldoAwal: saldoAwal, urutan: (semua.map(\.urutan).max() ?? -1) + 1)
        context.insert(pocket)
        for app in aplikasi { context.insert(AplikasiNotifikasi(namaApp: app, pocket: pocket)) }
        try context.simpanAtauBatal()
        return pocket
    }

    /// Validasinya sama dengan `buat`. Tidak menyimpan apa pun bila ada isian yang salah.
    public static func ubah(
        _ pocket: Pocket, nama: String, jenis: JenisPocket, saldoAwal: Int, aplikasi: Set<String>,
        _ context: ModelContext
    ) throws {
        let (nama, _) = try periksaIsian(nama, saldoAwal, kecuali: pocket, context)
        try periksa(aplikasi, untuk: pocket, jenis, context)
        pocket.nama = nama
        pocket.jenis = jenis
        pocket.saldoAwal = saldoAwal
        pasang(aplikasi, ke: pocket, context)
        try context.simpanAtauBatal()
    }

    /// Hilang dari daftar, pilihan, dan Saldo total; app notifikasinya dilepas. Transaksinya tetap ada.
    public static func sembunyikan(_ pocket: Pocket, _ context: ModelContext) throws {
        pocket.disembunyikan = true
        pasang([], ke: pocket, context)
        try context.simpanAtauBatal()
    }

    public static func tampilkan(_ pocket: Pocket, _ context: ModelContext) throws {
        pocket.disembunyikan = false
        try context.simpanAtauBatal()
    }

    /// Pocket yang sudah punya Transaksi hanya bisa disembunyikan.
    public static func bisaDihapus(_ pocket: Pocket) -> Bool { pocket.transaksi.isEmpty && pocket.transferMasuk.isEmpty }

    /// `false` bila tidak bisa dihapus.
    @discardableResult
    public static func hapus(_ pocket: Pocket, _ context: ModelContext) throws -> Bool {
        guard bisaDihapus(pocket) else { return false }
        context.delete(pocket)
        try context.simpanAtauBatal()
        return true
    }

    /// Mencatat selisih dengan saldo sebenarnya sebagai penyesuaian. `nil` bila tidak ada selisih
    /// atau angkanya di luar batas.
    @discardableResult
    public static func sesuaikanSaldo(
        _ pocket: Pocket, menjadi sebenarnya: Int, tanggal: Date = .now, _ context: ModelContext
    ) throws -> Transaksi? {
        guard (-Rupiah.maksimum...Rupiah.maksimum).contains(sebenarnya) else { return nil }
        let selisih = sebenarnya - Hitung.saldo(pocket)
        guard selisih != 0 else { return nil }
        let transaksi = Transaksi(
            jenis: .penyesuaian, nominal: selisih, judul: "Sesuaikan saldo", tanggal: Pencatat.tanggalSah(tanggal), pocket: pocket)
        context.insert(transaksi)
        try context.simpanAtauBatal()
        return transaksi
    }

    /// Mengganti seluruh app yang dicentang untuk Pocket ini. App yang tidak ada di `aplikasi` dilepas.
    public static func aturAplikasi(_ aplikasi: Set<String>, untuk pocket: Pocket, _ context: ModelContext) throws {
        try periksa(aplikasi, untuk: pocket, pocket.jenis, context)
        pasang(aplikasi, ke: pocket, context)
        try context.simpanAtauBatal()
    }

    private static func pasang(_ aplikasi: Set<String>, ke pocket: Pocket, _ context: ModelContext) {
        let lama = Set(pocket.aplikasi.map(\.namaApp))
        for baris in pocket.aplikasi where !aplikasi.contains(baris.namaApp) { context.delete(baris) }
        for app in aplikasi.subtracting(lama) { context.insert(AplikasiNotifikasi(namaApp: app, pocket: pocket)) }
    }

    private static func periksaIsian(
        _ nama: String, _ saldoAwal: Int, kecuali sendiri: Pocket?, _ context: ModelContext
    ) throws -> (nama: String, semua: [Pocket]) {
        let nama = NamaTeks.rapikan(nama)
        guard !nama.isEmpty else { throw GalatPocket.namaKosong }
        // Galatnya dipakai juga untuk di atas batas: isian di app tidak bisa melewati 12 digit.
        guard (0...Rupiah.maksimum).contains(saldoAwal) else { throw GalatPocket.saldoAwalNegatif }
        let semua = try context.fetch(FetchDescriptor<Pocket>())
        // Nama dipakai mengenali Top up antar Pocket, jadi tidak boleh kembar.
        guard !semua.contains(where: { $0 !== sendiri && NamaTeks.sama($0.nama, nama) }) else {
            throw GalatPocket.namaSudahDipakai
        }
        return (nama, semua)
    }

    private static func periksa(
        _ aplikasi: Set<String>, untuk pocket: Pocket?, _ jenis: JenisPocket, _ context: ModelContext
    ) throws {
        if jenis == .tunai, !aplikasi.isEmpty { throw GalatPocket.tunaiTanpaAplikasi }
        for baris in try context.fetch(FetchDescriptor<AplikasiNotifikasi>()) {
            if let pemilik = baris.pocket, pemilik !== pocket, aplikasi.contains(baris.namaApp) {
                throw GalatPocket.aplikasiDipakai(namaApp: baris.namaApp, pocket: pemilik.nama)
            }
        }
    }
}

extension ModelContext {
    func simpanAtauBatal() throws {
        do { try save() } catch {
            rollback()
            throw error
        }
    }
}
