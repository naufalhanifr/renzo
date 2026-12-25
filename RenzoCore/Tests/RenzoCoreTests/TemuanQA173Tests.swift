import Foundation
import Testing

@testable import RenzoCore

/// QA No 173.
@Test func diLuarBiayaBukanNamaToko() {
    let hasil = Pembaca.baca(
        judul: "", isi: "Total pembayaran Rp53.000, di luar biaya admin Rp2.500.", app: "Livin' by Mandiri", diterima: .now)
    #expect(hasil?.nominal == 53_000 && hasil?.namaTerbaca == nil)
}

/// QA No 134: "digunakan" dan "diunduh" bukan tanda belum bayar.
@Test(arguments: [
    "Autodebet Rp150.000 berhasil dari rekening yang digunakan.", "Autodebet Rp150.000 berhasil. Bukti bisa diunduh.",
])
func autodebetDenganKataDi(isi: String) {
    #expect(!KelolaBills.bukanPembayaran(isi))
    #expect(KelolaBills.autodebet(isi, namaTerbaca: nil))
}
