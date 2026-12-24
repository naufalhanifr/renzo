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

    @Test func no42KabarTanpaNamaDanAngka() {
        #expect(
            PengenalPocket.isiKabarDilewati
                == "Transaksi berikutnya dari sumber ini dilewati. Batalkan di More, Aplikasi Notifikasi.")
    }
}
