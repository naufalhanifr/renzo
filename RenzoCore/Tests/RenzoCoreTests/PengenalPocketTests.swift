import Foundation
import RenzoCore
import SwiftData
import Testing

@MainActor struct PengenalPocketTests {
    let context: ModelContext
    let utama: Pocket
    let jajan: Pocket
    let suite = "uji-pengenal-\(UUID().uuidString)"

    init() throws {
        context = ModelContext(try wadahUji())
        try RenzoStore.isiAwal(context)
        utama = try KelolaPocket.buat(nama: "Utama", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Jago"], context)
        jajan = try KelolaPocket.buat(nama: "Jajan", jenis: .bank, saldoAwal: 500_000, context)
    }

    @Test(arguments: [
        ("Bayar Rp20.000 dari rekening ****1234 berhasil", false, "•••• 1234"),
        ("Transfer Rp20.000 ke Budi Contoh ****9999 dari Rekening xx1234 berhasil", false, "•••• 1234"),
        ("Transfer Rp20.000 ke Budi Contoh ****9999 berhasil", false, ""),
        ("Kamu menerima Rp20.000 dari Budi Contoh ****9999 di rekening ****1234", true, "•••• 1234"),
        ("Rp20.000 dari Kantong Uang Jajan ke Toko Uji", false, "Kantong Uang Jajan"),
        ("Bayar Rp20.000 berhasil. Rekening 1234567890", false, ""),
        ("Bayar Rp20.000 dari rekening ****12345 berhasil", false, ""),
        ("Bayar Rp20.000 dari ****1111 dan ****2222", false, ""),
    ])
    func hanyaSisiPemilik(teks: String, masuk: Bool, jadi: String) throws {
        let hasil = try #require(Pembaca.baca(judul: "", isi: teks, app: "Jago", diterima: tgl(2026, 12, 19)))
        #expect(hasil.masuk == masuk)
        #expect(hasil.pengenal ?? "" == jadi)
    }

    func terima(_ nominal: String, menit: Double = 0) throws -> PerluDicek {
        let teks = "Bayar Rp\(nominal) ke Toko Uji dari Kantong Jajan berhasil"
        let waktu = tgl(2026, 12, 19) + menit * 60
        let hasil = try #require(Pembaca.baca(judul: "", isi: teks, app: "Jago", diterima: waktu))
        return try #require(try Pencatat.simpanKePerluDicek(hasil, app: "Jago", context))
    }

    @Test func diingatDariPilihanPemilikLaluDitanyaLagiBilaDua() throws {
        try PengenalPocket.$suite.withValue(suite) {
            let pertama = try terima("20.000")
            // Satu Pocket tersambung, tetapi namanya bukan "Jajan": tidak diisi.
            #expect(pertama.pocket == nil)
            pertama.pocket = jajan
            try pilihLaluKonfirmasi(pertama, context)
            #expect(PengenalPocket.daftar(jajan).map(\.pengenal) == ["Kantong Jajan"])

            let kedua = try terima("30.000", menit: 60)
            #expect(kedua.pocket === jajan)
            kedua.pocket = utama
            try pilihLaluKonfirmasi(kedua, context)
            #expect(try terima("40.000", menit: 120).pocket == nil)

            PengenalPocket.hapus("Kantong Jajan", app: "Jago", utama)
            #expect(try terima("50.000", menit: 180).pocket === jajan)
        }
    }

    @Test func tidakIkutCadanganDanHilangSaatDipulihkan() throws {
        try PengenalPocket.$suite.withValue(suite) {
            PengenalPocket.ingat("•••• 4321", app: "Jago", jajan)
            let data = try Cadangan.ekspor(context)
            #expect(!String(decoding: data, as: UTF8.self).contains("•••• 4321"))
            try Cadangan.impor(data, context)
            #expect(PengenalPocket.daftar(jajan).isEmpty)
        }
    }
}
