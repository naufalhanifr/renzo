import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct JadwalTests {
    let context: ModelContext
    let bank: Pocket
    let suite = "uji-jadwal-\(UUID().uuidString)"

    init() throws {
        context = try wadahUji().mainContext
        try RenzoStore.isiAwal(context, penanda: UserDefaults(suiteName: "uji-jadwal-awal-\(UUID().uuidString)")!)
        bank = Pocket(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000)
        context.insert(bank)
    }

    private func hari(_ geser: Int) -> Date {
        Calendar.renzo.siang(Calendar.renzo.date(byAdding: .day, value: geser, to: .now)!)
    }

    private func pukul9(_ geser: Int) -> Date {
        Calendar.renzo.date(bySettingHour: 9, minute: 0, second: 0, of: hari(geser))!
    }

    private func bills(_ nama: String = "Cicilan Uji", tempo: Int, ulang: Ulang = .bulanan) throws -> Bills {
        let kategori = try context.fetch(FetchDescriptor<Kategori>()).first { $0.jenis == .pengeluaran && $0.bisaDipilih }
        return try KelolaBills.simpan(
            IsianBills(
                jenis: .bills, nama: nama, nominal: 100_000, jatuhTempoPertama: hari(tempo), ulang: ulang, pocket: bank,
                kategori: kategori), context)
    }

    private func jumlah() throws -> Int { try context.fetchCount(FetchDescriptor<Transaksi>()) }

    @Test func pengingatDanDuaPertanyaan() throws {
        let b = try bills(tempo: 10)
        let jadwal = Kabar.$suite.withValue(suite) { Kabar.jadwal([b]) }
        #expect(Array(jadwal.prefix(3).map(\.waktu)) == [pukul9(9), pukul9(11), pukul9(14)])
        #expect(jadwal[0].isi == "Besok Cicilan Uji jatuh tempo. Pastiin saldonya cukup." && jadwal[1].isi == "Cicilan Uji udah dibayar?")
        #expect(jadwal[0].bills == nil && jadwal[1].bills == b.id)
        // Dua tempo saja.
        #expect(jadwal.count == 6)
    }

    @Test func harianTanpaPertanyaanDanPalingBanyak60() throws {
        let harian = try bills("Harian Uji", tempo: 0, ulang: .harian)
        harian.pengingat = true
        #expect(Kabar.jadwal([harian]).allSatisfy { $0.bills == nil })
        let banyak = try (0..<40).map { try bills("Uji \($0)", tempo: 5 + $0 % 5) }
        #expect(Kabar.jadwal(banyak).count == 60)
    }

    @Test func belumDitanyaTiapHariSampaiTujuhHari() throws {
        let b = try bills(tempo: -1)
        Kabar.$suite.withValue(suite) {
            Kabar.jawabBelum(b.id, tempo: hari(-1), sekarang: pukul9(0))
            // Menekan lagi tidak memperpanjang.
            Kabar.jawabBelum(b.id, tempo: hari(-1), sekarang: pukul9(3))
            let tanya = Kabar.jadwal([b], sekarang: pukul9(0)).filter { $0.tempo.map { $0 < hari(0) } == true }
            #expect(tanya.map(\.waktu) == (1...7).map(pukul9))
        }
    }

    @Test func sudahDuaKaliSatuCatatan() throws {
        let b = try bills(tempo: -1)
        guard case .tercatat(let t) = try Kabar.jawabSudah(b.id, tempo: hari(-1), context) else {
            return #expect(Bool(false), "harus tercatat")
        }
        #expect(Calendar.renzo.isDate(t.tanggal, inSameDayAs: hari(-1)) && t.bills === b)
        guard case .basi = try Kabar.jawabSudah(b.id, tempo: hari(-1), context) else {
            return #expect(Bool(false), "harus basi")
        }
        #expect(try jumlah() == 1)
    }

    @Test func sudahKePocketTersembunyiDiberiTahu() throws {
        let b = try bills(tempo: -1)
        bank.disembunyikan = true
        guard case .tercatat(let t) = try Kabar.jawabSudah(b.id, tempo: hari(-1), context) else {
            return #expect(Bool(false), "harus tercatat")
        }
        #expect(Kabar.tercatat(t, context).isi.hasSuffix("\(bank.nama) disembunyikan, tidak masuk Total Saldo"))
    }

    @Test(arguments: ["catatan", "perluDicek", "saldo", "jadwalBerubah"])
    func sudahYangTidakMencatat(kasus: String) throws {
        let b = try bills(tempo: -2)
        switch kasus {
        case "catatan":
            context.insert(Transaksi(jenis: .pengeluaran, nominal: 100_000, judul: "Lain", tanggal: hari(0), pocket: bank))
        case "perluDicek":
            context.insert(
                PerluDicek(
                    sumber: .notifikasi, nominal: 100_000, jenis: .pengeluaran, judul: "Bayar", tanggal: hari(-1),
                    pocket: bank))
        case "saldo": try KelolaPocket.sesuaikanSaldo(bank, menjadi: 900_000, context)
        default: b.jatuhTempoPertama = hari(3)
        }
        try context.save()
        let sebelum = try jumlah()
        switch (kasus, try Kabar.jawabSudah(b.id, tempo: hari(-2), context)) {
        case ("catatan", .adaMirip), ("perluDicek", .adaMirip), ("saldo", .tanyaSaldo), ("jadwalBerubah", .basi): break
        default: #expect(Bool(false), "hasil salah: \(kasus)")
        }
        #expect(try jumlah() == sebelum)
    }
}
