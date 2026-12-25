import Foundation
import Testing

@testable import RenzoCore

/// QA No 173.
@Test func diLuarBiayaBukanNamaToko() {
    let hasil = Pembaca.baca(
        judul: "", isi: "Total pembayaran Rp53.000, di luar biaya admin Rp2.500.", app: "Livin' by Mandiri", diterima: .now)
    #expect(hasil?.nominal == 53_000 && hasil?.namaTerbaca == nil)
}
