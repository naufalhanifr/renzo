import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct PopupKonfirmasiTests {
    let suite = "uji-popup-\(UUID().uuidString)"
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }

    init() throws { try RenzoStore.isiAwal(context) }

    private func kirim(_ menit: Double) throws -> Pencatat.HasilCatat? {
        let isi = "Bayar Rp20.000 ke Toko Uji berhasil"
        let waktu = tgl(2026, 12, 19) + menit * 60
        let hasil = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: waktu))
        return try Pencatat.catatOtomatis(hasil, judul: "", isi: isi, app: "Jago", context).first
    }

    @Test func menyalaPopupMatiPerluDicek() throws {
        try PopupKonfirmasi.$suite.withValue(suite) {
            let bank = try KelolaPocket.buat(nama: "Jago Utama", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Jago"], context)
            #expect(PopupKonfirmasi.menyala)
            guard case .butuhKartu = try kirim(0) else { return #expect(Bool(false)) }
            PopupKonfirmasi.menyala = false
            guard case .perluDicek = try kirim(60) else { return #expect(Bool(false)) }
            #expect(try context.fetchCount(FetchDescriptor<Transaksi>()) == 0 && Hitung.saldo(bank) == 1_000_000)
        }
    }

    @Test func kembaliMenyalaSesudahCadanganDipulihkan() throws {
        try PopupKonfirmasi.$suite.withValue(suite) {
            PopupKonfirmasi.menyala = false
            try Cadangan.impor(try Cadangan.ekspor(context), context)
            #expect(PopupKonfirmasi.menyala)
        }
    }
}
