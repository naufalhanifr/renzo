import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// SE No 38–42.
@MainActor struct TemuanSE38Tests {
    let suite = "uji-se38-\(UUID().uuidString)"
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }

    init() throws { try RenzoStore.isiAwal(context) }

    private func pocket(_ nama: String, _ app: String) throws -> Pocket {
        try KelolaPocket.buat(nama: nama, jenis: .bank, saldoAwal: 1_000_000, aplikasi: [app], context)
    }

    private func kirim(_ isi: String, app: String = "Jago", menit: Double = 0) throws -> [Pencatat.HasilCatat] {
        let waktu = tgl(2026, 12, 19) + menit * 60
        guard let hasil = Pembaca.baca(judul: "", isi: isi, app: app, diterima: waktu) else { return [] }
        return try Pencatat.catatOtomatis(hasil, judul: "", isi: isi, app: app, context)
    }

    private func popup(_ isi: String, app: String = "Jago", menit: Double = 0) throws -> PerluDicek {
        guard case .butuhKartu(let p) = try kirim(isi, app: app, menit: menit).first else {
            Issue.record("bukan popup: \(isi)")
            throw GalatCatat.nominalKosong
        }
        return p
    }

    private let pindah = "Transfer Rp50.000 dari Kantong Utama ke Kantong Jajan berhasil"

    @Test(arguments: [
        "Pembayaran VA ****9876 Rp20.000 berhasil", "Pembayaran virtual account BCA ****9876 Rp20.000 berhasil",
        "Pembayaran PLN ****9876 Rp20.000 berhasil", "Bayar Rp20.000 nomor pelanggan ****9876 berhasil",
        "Token Rp20.000 untuk nomor meter ****9876 berhasil dibayar",
        "Transfer Rp20.000 \"ke Kantong Liburan\" - ANI UJI berhasil",
        "Transfer masuk Rp20.000 “dari rekening ****9876” berhasil",
    ])
    func no40BukanPengenal(isi: String) throws {
        let hasil = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(hasil.pengenal == nil && hasil.pengenalLawan == nil)
    }

    @Test func no40RekeningSendiriTetapDikenal() throws {
        let isi = "Bayar PLN Rp20.000 dari rekening ****1234 berhasil"
        #expect(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now)?.pengenal == "•••• 1234")
    }

    @Test(arguments: [("ANI CONTOH", false), ("BUD UJI", true)])
    func no41NamaBerbedaTidakDipasangkan(pengirim: String, dipasangkan: Bool) throws {
        try PengenalPocket.$suite.withValue(suite) {
            _ = try pocket("Jago Utama", "Jago")
            _ = try pocket("Mandiri Gaji", "Livin' by Mandiri")
            _ = try popup("Transfer Rp100.000 ke BUDI UJI berhasil")
            let p = try popup("Transfer masuk Rp100.000 dari \(pengirim) berhasil", app: "Livin' by Mandiri", menit: 4)
            #expect((p.jenis == .transfer) == dipasangkan)
        }
    }

    @Test func no42KabarTanpaNamaDanAngka() {
        #expect(
            PengenalPocket.isiKabarDilewati
                == "Transaksi berikutnya dari sumber ini dilewati. Batalkan di More, Aplikasi Notifikasi.")
    }
}
