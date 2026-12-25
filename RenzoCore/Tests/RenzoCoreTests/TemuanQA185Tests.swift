import Foundation
import Testing

@testable import RenzoCore

/// QA No 185.
@Test(arguments: [
    (["Total Belanja Rp 50.000", "Diskon -Rp 5.000", "Total Potong Saldo Rp 45.000"], 45_000),
    (["Total Harga Rp 100.000", "Diskon Rp 60.000", "Total Potong Saldo Rp 40.000"], 40_000),
    (["Total Rp 46.000", "Total Limit Tersisa Rp 5.000.000"], 46_000),
])
func totalPotongSaldo(baris: [String], nominal: Int) {
    #expect(Pembaca.baca(baris: baris, diterima: .now)?.nominal == nominal)
}
