import CoreGraphics
import Testing

@testable import RenzoCore

/// QA No 179: banner notifikasi yang ikut terpotret tidak pernah membuktikan halaman hasil.
private let banner = ["Pembayaran berhasil", "Pembayaran Rp87.000 berhasil"]

@Test func halamanPesananDiBalikBannerTidakDipakai() {
    let baris = banner + ["Rp87.000", "Penerima: Ibu Contoh"]
    #expect(Pembaca.namaDariLayar(baris: baris, nominal: 87_000, tertutup: 2) == nil)
}

@Test(arguments: [
    ["Pembayaran Berhasil", "Rp87.000", "Penerima: Ibu Contoh"],
    ["Transaksi Berhasil", "Rp87.000", "Penerima", "Ibu Contoh", "ID Pesanan 123456", "Lihat Resi"],
])
func halamanHasilDiBawahBannerTetapTerbaca(badan: [String]) {
    #expect(Pembaca.namaDariLayar(baris: banner + badan, nominal: 87_000, tertutup: 2) == "Ibu Contoh")
}

/// Banner tetap boleh menolak, dan nominal atau nama yang hanya ada di banner tidak dipakai.
@Test(arguments: [
    (["Rincian Pesanan", "x"], ["Pembayaran Berhasil", "Rp87.000", "Penerima: Ibu Contoh"]),
    (["Rp87.000", "x"], ["Pembayaran Berhasil", "Penerima: Ibu Contoh"]),
    (["Penerima: Ibu Contoh", "x"], ["Pembayaran Berhasil", "Rp87.000"]),
])
func bannerHanyaMenolak(atas: [String], badan: [String]) {
    #expect(Pembaca.namaDariLayar(baris: atas + badan, nominal: 87_000, tertutup: 2) == nil)
}

@Test(arguments: ["Pesanan selesai", "Paket berhasil dikirim", "Pengiriman selesai"])
func kataSelesaiSoalPesananBukanBukti(kata: String) {
    #expect(Pembaca.namaDariLayar(baris: [kata, "Rp87.000", "Penerima: Ibu Contoh"], nominal: 87_000) == nil)
    #expect(Pembaca.halamanHasil(["Pembayaran pesanan berhasil"]))
}

@Test func daerahBannerMengikutiUkuranTeks() {
    // Jarak dari atas layar: 0,06; 0,13; 0,19; 0,30; 0,44; 0,50.
    let baris = [0.94, 0.87, 0.81, 0.70, 0.56, 0.50].map { (teks: "x", atas: CGFloat($0)) }
    #expect(PembacaGambar.tertutup(baris, ukuran: .biasa) == 2)
    #expect(PembacaGambar.tertutup(baris, ukuran: .sedang) == 3)
    #expect(PembacaGambar.tertutup(baris, ukuran: .besar) == 5)
}
