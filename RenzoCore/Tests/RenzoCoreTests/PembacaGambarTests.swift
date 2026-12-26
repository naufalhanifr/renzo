import Foundation
import Testing

@testable import RenzoCore

@Test func buktiTransfer() {
    let h = Pembaca.baca(
        baris: [
            "Transfer Berhasil", "19 Des 2026 12:30", "Nama Penerima", "BUDI CONTOH", "Nominal Rp 50.000",
            "Biaya Admin Rp 2.500", "Total Rp 52.500",
        ], diterima: .now)
    #expect(h?.nominal == 50_000 && h?.biaya == 2_500 && h?.namaTerbaca == "Budi Contoh")
    #expect(h?.tanggal == tgl(2026, 12, 19, 12, 30))
}

@Test func strukBelanja() {
    let h = Pembaca.baca(
        baris: [
            "TOKO KARANGAN", "Kasir: 01", "19/12/2026 09:15", "Roti 12.000", "Susu 18.000", "Subtotal 30.000",
            "TOTAL 30.000", "Tunai 50.000", "Kembali 20.000",
        ], diterima: .now)
    #expect(h?.nominal == 30_000 && h?.namaTerbaca == "Toko Karangan" && h?.jenis == .pengeluaran)
}

@Test(arguments: [["Transaksi Gagal", "Rp 50.000"], ["Halo"], []])
func gambarBukanTransaksi(baris: [String]) { #expect(Pembaca.baca(baris: baris, diterima: .now) == nil) }

/// Satu kasus: baris gambar dan nama toko yang diharapkan.
private let kasusNamaTeratas: [([String], String?)] = [
    (["◀ WhatsApp", "Subtotal 30.000", "Total 30.000"], nil),
    (["• Settings", "Subtotal 30.000", "Total 30.000"], nil),
    (["‹ Settings", "< Pesan", "Subtotal 30.000", "Total 30.000"], nil),
    (["09.41 WhatsApp", "Pembayaran Berhasil", "Subtotal 30.000", "Total 30.000"], nil),
    (["Detail Transaksi", "Roti 25.000", "Subtotal 25.000", "Total 25.000"], nil),
    (["Rincian Pesanan", "Nasi Goreng", "1 x 25.000", "Subtotal 25.000"], nil),
    (["Transaksi Sukses!", "Metode Pembayaran", "Kartu Debit", "Subtotal 25.000"], nil),
    (["Struk Pembayaran", "Jl. Contoh 1", "Roti", "Subtotal 25.000"], nil),
    (["◀ WhatsApp", "Pembayaran Berhasil", "SUMBER REJEKI", "Subtotal 30.000"], "Sumber Rejeki"),
    (["TOKO CONTOH", "Roti 25.000", "Subtotal 25.000", "Total 25.000"], "Toko Contoh"),
    (["SUMBER REJEKI", "Jl. Contoh 1", "Roti 25.000", "Subtotal 25.000"], "Sumber Rejeki"),
    (["10:15", "SUMBER REJEKI 2", "Kasir: 01", "Subtotal 25.000"], "Sumber Rejeki 2"),
    (["SELAMAT DATANG", "SUMBER REJEKI", "Roti 25.000", "Subtotal 25.000"], "Sumber Rejeki"),
    (["Selamat Datang di", "SUMBER REJEKI", "Subtotal 25.000"], "Sumber Rejeki"),
    (["Welcome", "Welcome to", "SUMBER REJEKI", "Subtotal 25.000"], "Sumber Rejeki"),
    (["Selamat Malam!", "SUMBER REJEKI", "Subtotal 25.000"], "Sumber Rejeki"),
    (["SELAMAT DATANG DI SUMBER REJEKI", "Subtotal 25.000"], "Sumber Rejeki"),
    (["Toko Selamat", "Subtotal 25.000"], "Toko Selamat"),
    (["PAGI SORE", "Subtotal 25.000"], "Pagi Sore"),
]

@Test(arguments: kasusNamaTeratas)
func barisTeratasBukanNamaToko(baris: [String], nama: String?) {
    #expect(Pembaca.baca(baris: baris, diterima: .now)?.namaTerbaca == nama)
}
