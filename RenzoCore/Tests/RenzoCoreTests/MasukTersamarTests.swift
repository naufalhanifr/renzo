import Foundation
import Testing

@testable import RenzoCore

/// "Masuk ke rek. ****1234" dari bank: rekening pemilik disamarkan, tanpa "kamu".
struct MasukTersamarTests {
    let jam = Date(timeIntervalSince1970: 1_790_000_000)
    let ekor = " Login ke Livin' by Mandiri untuk cek Mutasi Transaksi."

    private func baca(_ isi: String, app: String = "Livin' by Mandiri", judul: String = "Ini Dia Transaksi Terbaru Anda")
        throws -> HasilBaca
    {
        try #require(Pembaca.baca(judul: judul, isi: isi, app: app, diterima: jam))
    }

    @Test(arguments: [
        "Dana Rp 70.000,00 masuk ke rek. ****1234.", "Dana Rp 70.000,00 masuk ke rekening ****1234.",
        "Dana sebesar Rp72.000 masuk ke rek ****1234.",
    ])
    func uangMasuk(isi: String) throws {
        for isi in [isi, isi + ekor] {
            let h = try baca(isi)
            #expect(h.jenis == .pemasukan && h.masuk && h.pasti && h.pengenal == "•••• 1234" && h.pengenalLawan == nil)
        }
    }

    @Test func uangKeluarTetap() throws {
        let h = try baca("Dana Rp 150.000,00 didebit dari rek. ****1234." + ekor)
        #expect(h.jenis == .pengeluaran && !h.masuk && h.pasti && h.pengenal == "•••• 1234")
    }

    @Test(arguments: [
        "Transfer Rp 50.000 berhasil masuk ke rek. ****9876.",
        "Transfer Rp 50.000 dari rek. ****1234 masuk ke rek. ****9876.",
        "Dana Rp 50.000 dari rek. ****1234 masuk ke rek. ****9876.",
        "Dana Rp 50.000 masuk ke rek. ****9876 dari rekening kamu.",
        "Dana Rp 50.000 sudah berhasil masuk ke rek. ****9876.",
        "Dana Rp 50.000 masuk ke rek. ****9876. Transfer berhasil.",
    ])
    func yangRaguTidakPastiMasuk(isi: String) throws {
        let h = try baca(isi + ekor)
        #expect(!(h.pasti && h.masuk && h.jenis == .pemasukan))
    }

    /// Dari e-wallet, kalimat yang sama bisa berarti uangnya dikirim ke bank.
    @Test func ewalletTetapDitanya() throws {
        let h = try baca("Dana Rp 50.000 masuk ke rek. ****9876.", app: "DANA", judul: "Info")
        #expect(!(h.pasti && h.masuk))
    }
}
