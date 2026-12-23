import Foundation
import Testing

@testable import RenzoCore

private func baca(_ isi: String) -> HasilBaca? {
    Pembaca.baca(judul: "Info", isi: isi, app: "Livin' by Mandiri", diterima: .now)
}

@Test(arguments: [
    "Biaya admin Rp1.000 telah didebet dari rekening Anda", "Biaya transaksi top up Rp1.000",
    "Biaya top up GoPay sebesar Rp1.000 berhasil", "Admin fee Rp2.500 telah didebet",
    "Biaya administrasi bulanan Rp12.500 telah dipotong dari rekening Anda",
])
func hanyaBiaya(isi: String) throws {
    let h = try #require(baca(isi))
    #expect(h.jenis == .pengeluaran && !h.masuk && h.pasti && h.namaTerbaca == nil && h.biaya == nil)
    #expect(h.judul == "Bayar Admin" && h.tebakanKategori == "Biaya Admin")
}

@Test(arguments: [
    "Pembayaran Rp1.000 berhasil", "Transfer Rp500.000 ke Budi Contoh berhasil, biaya admin Rp6.500",
    "Fee Rp1.500.000 telah diterima di rekening Anda", "Pengembalian biaya admin Rp2.500 ke rekening Anda",
    "Pembayaran biaya sekolah Rp500.000 berhasil",
])
func bukanHanyaBiaya(isi: String) {
    #expect(baca(isi)?.judul != "Bayar Admin")
}

@Test(arguments: [
    "Pembayaran sebesar Rp20.000 berhasil.", "Top up sebesar Rp20.000 berhasil.",
    "Pembayaran senilai Rp20.000 telah berhasil.", "Transfer sejumlah Rp20.000 berhasil.",
])
func keteranganNominalBukanNama(isi: String) {
    #expect(baca(isi)?.namaTerbaca == nil)
}
