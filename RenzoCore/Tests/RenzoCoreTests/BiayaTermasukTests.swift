import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Jumlah yang tercatat harus sama dengan uang yang keluar.
@Test(arguments: [
    // Nominal + biaya = total: terpisah.
    (["Nominal Rp 50.000", "Biaya Admin Rp 2.500", "Total Rp 52.500"], 50_000, 2_500),
    // Selain itu satu Pengeluaran sebesar total.
    (["Nominal Rp 52.500", "Biaya Admin Rp 2.500", "Total Rp 52.500"], 52_500, nil),
    (["Harga 50.000", "Biaya Pengiriman 12.000", "Biaya lainnya 2.000", "Diskon -4.000", "Total pembayaran 60.000"], 60_000, nil),
    (["Nominal Rp 50.000", "Total Rp 45.000", "Total Diskon Rp 5.000"], 45_000, nil),
    // Hanya nominal: seperti semula.
    (["Nominal Rp 50.000", "Biaya Admin Rp 2.500"], 50_000, 2_500),
    // Satu-satunya angka adalah biayanya.
    (["Transaksi Berhasil", "Biaya admin Rp2.500"], 2_500, nil),
    // Total yang bukan uang keluar tidak mengalahkan Nominal.
    (["Nominal Rp 50.000", "Total saldo Rp 1.250.000"], 50_000, nil),
    (["Dana masuk", "Nominal Rp 50.000", "Total saldo Rp 1.250.000"], 50_000, nil),
    (["Nominal Rp 50.000", "Biaya admin Rp 2.500", "Total saldo Rp 1.250.000"], 50_000, 2_500),
    (["Nominal Rp 50.000", "Total pengeluaran bulan ini Rp 900.000"], 50_000, nil),
    (["Nominal Rp 50.000", "Biaya admin Rp 0", "Total saldo Rp 1.250.000"], 50_000, nil),
    (["Nominal Rp 50.000", "Biaya admin Gratis", "Saldo Rp 1.250.000"], 50_000, nil),
    // Yang sudah benar.
    (["Harga 50.000", "Biaya layanan 1.000", "Biaya penanganan 2.500", "Total 53.500"], 53_500, nil),
    (["Nominal Rp 50.000", "Biaya Admin Rp 2.500", "Total Transaksi Rp 52.500"], 50_000, 2_500),
    (["Total Belanja 70.000", "Voucher -10.000", "Total Bayar 62.000"], 62_000, nil),
    (["Transfer Successful", "Admin fee Rp 2.500", "Total Amount Rp 52.500"], 52_500, nil),
    (["Price Rp 60.000", "Total Paid Rp 62.000"], 62_000, nil),
    (["Subtotal Rp 60.000", "Biaya layanan Rp 2.000", "Total Pesanan Rp 62.000"], 62_000, nil),
    (["Price Rp 60.000", "Total Payment Rp 62.000"], 62_000, nil),
    (["Price Rp 60.000", "Total (IDR) 62.000"], 62_000, nil),
    (["Price Rp 60.000", "Total (3 item) Rp 62.000"], 62_000, nil),
    (["Price Rp 60.000", "Total Harga Rp 62.000"], 62_000, nil),
    (["Pembayaran Berhasil", "Rp 50.000", "Total pengeluaran Rp 900.000"], 50_000, nil),
    (["Nominal Rp 50.000", "Total Tagihan Rp 1.250.000"], 50_000, nil),
    (["Nominal Rp 50.000", "Total Transaksi Bulan Ini Rp 1.250.000"], 50_000, nil),
    (["Total Belanja Rp 50.000", "Diskon -Rp 5.000", "Total Dibayar Rp 45.000"], 45_000, nil),
    (["Total Tagihan Rp 50.000", "Diskon -Rp 5.000", "Jumlah Bayar Rp 45.000"], 45_000, nil),
    (["Pembayaran Berhasil", "Total Biaya Rp 50.000"], 50_000, nil),
    (["Nominal Rp 50.000", "Diskon -Rp 5.000", "Total Bayar Rp 45.000"], 45_000, nil),
    (["Total Rp 52.500", "Nominal Rp 50.000", "Biaya admin Rp 2.500"], 50_000, 2_500),
    (["Total Harga Rp 50.000", "Ongkos Kirim Rp 10.000", "Total Biaya Rp 60.000"], 60_000, nil),
    (["Total Belanja Rp 50.000", "Diskon -Rp 5.000", "Total Biaya Rp 45.000"], 45_000, nil),
    (["Harga Rp 50.000", "Total Biaya Rp 12.000", "Total Bayar Rp 62.000"], 62_000, nil),
    (["Total Harga Rp 100.000", "Diskon -Rp 60.000", "Total Biaya Rp 40.000"], 40_000, nil),
    (["Total Harga Rp 100.000", "Disc Rp 60.000", "Total Biaya Rp 40.000"], 40_000, nil),
    (["DP Rp 60.000", "Total Rp 100.000", "Total Biaya Rp 40.000"], 40_000, nil),
    // "Total Biaya" yang hanya jumlah biayanya.
    (["Total Rp 52.500", "Total Biaya Rp 2.500"], 52_500, nil),
    (["Nominal Rp 50.000", "Total Biaya Rp 2.500"], 50_000, 2_500),
    (["Nominal Rp 62.000", "Biaya layanan Rp 2.000 sudah termasuk"], 62_000, nil),
    // Total lain yang bukan pembayaran tidak mengalahkan yang dibayar.
    (["Total Rp 46.000", "Total Limit Tersisa Rp 5.000.000"], 46_000, nil),
    (["Total Rp 46.000", "Total Sisa Saldo Rp 5.000.000"], 46_000, nil),
    (["Total Rp 46.000", "Total Transaksi Bulan Ini Rp 900.000"], 46_000, nil),
] as [([String], Int, Int?)])
func biayaDiGambar(baris: [String], nominal: Int, biaya: Int?) throws {
    let h = try #require(Pembaca.baca(baris: baris, diterima: .now))
    #expect(h.nominal == nominal && h.biaya == biaya)
}

@Test(arguments: [["Total saldo Rp 1.250.000"], ["Total poin", "Rp 900.000"]])
func totalLainTidakJadiNominal(baris: [String]) {
    #expect(Pembaca.baca(baris: baris, diterima: .now)?.nominal == nil)
}

@Test func nominalKosongTanpaBiaya() throws {
    let h = try #require(
        Pembaca.baca(baris: ["Price Rp 60.000", "Biaya layanan Rp 2.000", "Ongkir Rp 5.000"], diterima: .now))
    #expect(h.nominal == nil && h.biaya == nil)
}

@Test(arguments: ["Biaya admin Rp 0", "Biaya admin Gratis"])
func biayaNolBukanPetunjukKategori(baris: String) throws {
    let h = try #require(Pembaca.baca(baris: ["Nominal Rp 50.000", baris, "Total Rp 50.000"], diterima: .now))
    #expect(h.nominal == 50_000 && h.biaya == nil && h.tebakanKategori != "Admin")
}

@Test func barisBiayaBukanPetunjukKategori() throws {
    let h = try #require(
        Pembaca.baca(baris: ["Harga 50.000", "Biaya layanan 2.000", "Total pembayaran 52.000"], diterima: .now))
    #expect(h.tebakanKategori != "Admin")
}

@Test(arguments: [
    ("Total pembayaran Rp60.000 termasuk biaya layanan Rp2.000.", 60_000, nil),
    ("Pembayaran Rp60.000 berhasil, sudah termasuk biaya layanan Rp2.000.", 60_000, nil),
    ("Pembayaran Rp60.000 berhasil, include biaya admin Rp2.000.", 60_000, nil),
    ("Pembayaran Rp60.000 berhasil, belum termasuk biaya layanan Rp2.000.", 60_000, 2_000),
    ("Transfer Rp100.000 berhasil. Biaya admin Rp2.500.", 100_000, 2_500),
    ("Total pembayaran Rp50.000 berhasil, belum termasuk biaya admin Rp2.500.", 50_000, 2_500),
    ("Pembayaran Rp62.000 berhasil. Biaya layanan Rp2.000 sudah termasuk.", 62_000, nil),
    ("Pembayaran Rp62.000 berhasil. Biaya admin Rp2.000 (sudah termasuk).", 62_000, nil),
    ("Transfer Rp100.000 berhasil. Biaya admin Rp2.500 sudah termasuk PPN.", 100_000, 2_500),
] as [(String, Int, Int?)])
func biayaDiNotifikasi(isi: String, nominal: Int, biaya: Int?) throws {
    let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
    #expect(h.nominal == nominal && h.biaya == biaya && h.tebakanKategori != (biaya == nil ? "Admin" : "-"))
}

@Test(arguments: [
    (["Nominal Rp 100.000", "Keringanan Rp 60.000", "Total Biaya Rp 40.000"], 40_000, false),
    (["Nominal Rp 100.000", "Keringanan -60.000", "Total Biaya Rp 40.000"], 40_000, false),
    (["Total Harga Rp 100.000", "Keringanan Rp 60.000", "Total Biaya Rp 40.000"], 40_000, false),
    // Tidak bisa dibuktikan: angkanya seperti 0.3.1, dan ditandai.
    (["Nominal Rp 100.000", "Keringanan Rp 30.000", "Hadiah Rp 30.000", "Total Biaya Rp 40.000"], 100_000, true),
    (["Harga Rp 50.000", "Total Biaya Rp 2.500"], 2_500, true),
    (["Harga Rp 50.000", "Ongkir Rp 2.500", "Total Rp 52.500", "Total Biaya Rp 2.500"], 52_500, false),
])
func totalBiayaLewatHubunganAngka(_ baris: [String], _ nominal: Int, _ ragu: Bool) throws {
    let h = try #require(Pembaca.baca(baris: baris, diterima: .now))
    #expect(h.nominal == nominal)
    #expect(h.nominalRagu == ragu)
}


/// SE No 59: pembayaran berbiaya yang dilebur ke Transfer, lalu Transfernya dihapus.
@MainActor @Test func biayaIkutTerhapusBersamaTransferPengganti() throws {
    let wadah = try wadahUji()
    let context = wadah.mainContext
    try RenzoStore.isiAwal(context)
    let (bank, dompet) = (Pocket(nama: "Bank Uji", jenis: .bank), Pocket(nama: "Dompet Uji", jenis: .ewallet))
    context.insert(bank)
    context.insert(dompet)
    let kategori = try KelolaKategori.penampung(.pengeluaran, context)
    let bayar = PerluDicek(
        sumber: .notifikasi, nominal: 50_000, jenis: .pengeluaran, judul: "Bayar", tanggal: .now, pocket: bank,
        kategori: kategori)
    context.insert(bayar)
    let biaya = PerluDicek(
        sumber: .notifikasi, nominal: 2_500, jenis: .pengeluaran, judul: Pembaca.judulBiaya, tanggal: .now,
        pocket: bank, kategori: kategori)
    biaya.indukBiaya = bayar.id
    context.insert(biaya)
    let lama = try Pencatat.konfirmasi(bayar, context)
    let transfer = PerluDicek(
        sumber: .notifikasi, nominal: 50_000, jenis: .transfer, judul: "Transfer", tanggal: .now, pocket: bank,
        pocketTujuan: dompet)
    transfer.gantikan = lama.id
    context.insert(transfer)
    let baru = try Pencatat.konfirmasi(transfer, context)
    #expect(try context.fetchCount(FetchDescriptor<Transaksi>()) == 2)
    _ = try Pencatat.hapusTransaksi(baru, context)
    #expect(try context.fetchCount(FetchDescriptor<Transaksi>()) == 0)
}
