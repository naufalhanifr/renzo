import Foundation
import Testing

@testable import RenzoCore

/// Uang hadiah atau cashback yang sudah diterima tidak hilang tanpa kabar; pemilik yang memutuskan.
@Test(arguments: [
    "Kamu menerima hadiah Rp50.000.", "Kamu menerima hadiah Rp50.000 berhasil.", "Kamu menerima Rp50.000 sebagai hadiah.",
    "Hadiah Rp50.000 diterima.", "Dana hadiah Rp50.000 masuk.", "Hadiah Rp50.000 telah dikreditkan.",
    "Kamu menerima kiriman hadiah Rp50.000 dari ANI UJI.", "Kamu menerima cashback Rp50.000.",
])
func hadiahDiterimaBelumPasti(isi: String) throws {
    let h = try #require(Pembaca.baca(judul: "Info", isi: isi, app: "GoPay", diterima: .now))
    // Arahnya tidak ditebak: kartu "belum pasti", Jenisnya dipilih pemilik.
    #expect(h.nominal == 50_000 && !h.pasti)
}

@Test(arguments: [
    "Kamu dapat hadiah Rp50.000.", "Kamu mendapat hadiah Rp50.000.", "Kamu menerima voucher cashback Rp50.000",
    "Kamu bisa menerima hadiah Rp50.000", "Hadiah Rp50.000 menanti, klaim sekarang",
    "Cashback hingga Rp50.000 masuk ke akunmu", "Hadiah Rp50.000 akan masuk ke akunmu.",
    "Jika kamu menang, hadiah Rp50.000 diterima.", "Undian: hadiah Rp50.000 diterima pemenang.",
    "Kamu menerima kupon hadiah Rp50.000.", "Cashback koin Rp50.000 masuk.",
    "Ayo belanja biar cashback Rp50.000 diterima.",
])
func ajakanHadiahTetapDibuang(isi: String) {
    #expect(Pembaca.baca(judul: "Info", isi: isi, app: "GoPay", diterima: .now) == nil)
}
