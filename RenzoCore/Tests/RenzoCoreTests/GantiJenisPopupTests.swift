import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Ganti Jenis di popup: enam arah, dari notifikasi sungguhan (dibaca `Pembaca`).
@MainActor struct GantiJenisPopupTests {
    let suite = "uji-jenis-\(UUID().uuidString)"
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank: Pocket
    let tabungan: Pocket

    init() throws {
        let context = wadah.mainContext
        try RenzoStore.isiAwal(context)
        bank = try KelolaPocket.buat(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Jago"], context)
        tabungan = try KelolaPocket.buat(nama: "Tabungan Uji", jenis: .bank, saldoAwal: 1_000_000, aplikasi: [], context)
    }

    private func kartu(_ isi: String) throws -> PerluDicek {
        try PengenalPocket.$suite.withValue(suite) {
            let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
            _ = try Pencatat.catatOtomatis(h, judul: "", isi: isi, app: "Jago", context)
        }
        return try #require(try context.fetch(FetchDescriptor<PerluDicek>()).first { $0.indukBiaya == nil })
    }

    nonisolated static let keluar = "Pembayaran Rp45.000 ke Toko Uji berhasil."
    nonisolated static let masuk = "Transfer masuk Rp45.000 dari Orang Uji ke rekening kamu berhasil."
    nonisolated static let pindah = "Transfer Rp45.000 ke Orang Uji berhasil."

    @Test(arguments: [
        (keluar, JenisTransaksi.pemasukan), (keluar, .transfer), (masuk, .pengeluaran), (masuk, .transfer),
        (pindah, .pengeluaran), (pindah, .pemasukan),
    ])
    func enamArah(isi: String, ke jenis: JenisTransaksi) throws {
        let p = try kartu(isi)
        let dariMasuk = isi == Self.masuk
        try Pencatat.ubahJenis(p, menjadi: jenis, context)
        try Pencatat.isiDariBills(p, context)
        #expect(p.jenis == jenis)
        if jenis == .transfer {
            // Pocket yang terbaca tetap di sisi arah uangnya.
            #expect((dariMasuk ? p.pocketTujuan : p.pocket) === bank, "\(String(describing: p.pocket?.nama))")
            if dariMasuk { p.pocket = tabungan } else { p.pocketTujuan = tabungan }
        } else {
            #expect(p.pocket === bank && p.pocketTujuan == nil)
        }
        let t = try pilihLaluKonfirmasi(p, context)
        #expect(t.jenis == jenis)
        let saldo: (Int, Int) =
            switch jenis {
            case .pemasukan: (1_045_000, 1_000_000)
            case .pengeluaran: (955_000, 1_000_000)
            default: dariMasuk ? (1_045_000, 955_000) : (955_000, 1_045_000)
            }
        #expect(Hitung.saldo(bank) == saldo.0 && Hitung.saldo(tabungan) == saldo.1)
    }

    @Test func biayaTidakHilangDanTidakTercatatSaatJadiPemasukan() throws {
        let p = try kartu("Transfer Rp45.000 ke Orang Uji berhasil. Biaya admin Rp2.500.")
        #expect(try Pencatat.biaya(p, context) != nil)
        try Pencatat.ubahJenis(p, menjadi: .pemasukan, context)
        _ = try pilihLaluKonfirmasi(p, context)
        #expect(try context.fetchCount(FetchDescriptor<Transaksi>()) == 1)
        let sisa = Pencatat.tampil(try context.fetch(FetchDescriptor<PerluDicek>()))
        #expect(sisa.map(\.nominal) == [2_500])
    }
}
