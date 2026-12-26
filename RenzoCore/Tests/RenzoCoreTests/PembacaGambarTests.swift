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
    (["Detail Transaksi", "Roti 25.000", "Subtotal 25.000", "Total 25.000"], nil),
    (["Rincian Pesanan", "Nasi Goreng", "1 x 25.000", "Subtotal 25.000"], nil),
    (["Struk Pembayaran", "Jl. Contoh 1", "Roti", "Subtotal 25.000"], nil),
    // Halaman app: ada status bar, atau baris kabar dan tombol.
    (["14.05", "4 Settings", "Pembayaran Berhasil", "Subtotal 30.000", "Total 30.000"], nil),
    (["14.05", "1 Settings", "Subtotal 30.000", "Total 30.000"], nil),
    (["4 Settings 14.05", "SUMBER REJEKI", "Subtotal 30.000"], nil),
    (["14.05", "4 App Store", "Subtotal 30.000"], nil),
    (["4 App Store 14.05", "Subtotal 30.000"], nil),
    (["14.05", "4 Settings", "Selamat Datang di Toko Uji Jaya", "Subtotal 30.000"], "Toko Uji Jaya"),
    (["14.05", "Warung Uji", "Subtotal 30.000"], "Warung Uji"),
    (["09.41 WhatsApp", "Pembayaran Berhasil", "Subtotal 30.000"], nil),
    (["Transaksi Sukses!", "SUMBER REJEKI", "Subtotal 25.000"], nil),
    (["Kembali ke Beranda", "SUMBER REJEKI", "Subtotal 25.000"], nil),
    (["Lihat Rincian", "SUMBER REJEKI", "Subtotal 25.000"], nil),
    // Struk kertas.
    (["TOKO CONTOH", "Roti 25.000", "Subtotal 25.000", "Total 25.000"], "Toko Contoh"),
    (["SUMBER REJEKI", "Jl. Contoh 1", "Roti 25.000", "Subtotal 25.000", "Tunai 50.000", "Kembali 25.000"], "Sumber Rejeki"),
    (["SUMBER REJEKI 2", "Kasir: 01", "Subtotal 25.000"], "Sumber Rejeki 2"),
    (["SELAMAT DATANG", "SUMBER REJEKI", "Roti 25.000", "Subtotal 25.000"], "Sumber Rejeki"),
    (["Selamat Datang di", "SUMBER REJEKI", "Subtotal 25.000"], "Sumber Rejeki"),
    (["Welcome", "Welcome to", "SUMBER REJEKI", "Subtotal 25.000"], "Sumber Rejeki"),
    (["Selamat Malam!", "SUMBER REJEKI", "Subtotal 25.000"], "Sumber Rejeki"),
    (["SELAMAT DATANG DI SUMBER REJEKI", "Subtotal 25.000"], "Sumber Rejeki"),
    (["Terima kasih sudah berbelanja", "SUMBER REJEKI", "Subtotal 25.000"], "Sumber Rejeki"),
    (["Thank You for Your Order", "SUMBER REJEKI", "Subtotal 25.000"], "Sumber Rejeki"),
    (["Toko Selamat", "Subtotal 25.000"], "Toko Selamat"),
    (["PAGI SORE", "Subtotal 25.000"], "Pagi Sore"),
    (["Kopi 5 Desa", "Subtotal 25.000"], "Kopi 5 Desa"),
    (["Bakso 1 Maret", "Subtotal 25.000"], "Bakso 1 Maret"),
    (["1 Maret 2026", "SUMBER REJEKI", "Subtotal 25.000"], "Sumber Rejeki"),
    (["Sabtu, 26 Desember 2026", "SUMBER REJEKI", "Subtotal 25.000"], "Sumber Rejeki"),
    (["Status Coffee", "Subtotal 25.000"], "Status Coffee"),
    (["Status", "Subtotal 25.000"], nil),
    (["Status Berhasil", "Subtotal 25.000"], nil),
    (["Jalan Kopi", "Subtotal 25.000"], nil),
]

/// Judul dan sapaan dari daftar QA, pada screenshot halaman app.
@Test(arguments: [
    "Top Up Berhasil", "Isi Saldo Berhasil", "Thank You", "Thank You for Your Order", "Pesananmu Sudah Dibayar",
    "Pembayaran Diterima", "Yay, pembayaran berhasil!", "Pembayaran ke Merchant Berhasil", "Pembayaran Online",
    "Kembali ke Beranda", "Lihat Rincian", "Belanja di Toko", "Terima kasih sudah berbelanja", "Hai, Budi!",
    "Halo Kak", "Good Morning",
])
func judulHalamanAppBukanNamaToko(judul: String) {
    let baris = ["14.05", judul, "Subtotal 30.000", "Total 30.000"]
    #expect(Pembaca.baca(baris: baris, diterima: .now)?.namaTerbaca == nil)
}

/// QA No 210: baris di atas nama toko pada foto struk kertas.
@Test(arguments: [
    "NOTA PENJUALAN", "Faktur Pembelian", "Bill", "SALES INVOICE", "Kuitansi Pembayaran", "Struk Tunai", "Receipt",
    "Invoice No. 12", "Selamat Berbelanja", "Selamat Menikmati!", "Kasir: Ani", "Cashier 01", "Meja 12", "Table: 5",
    "Telp 021-555111", "Tlp. 0812.3456.7890", "HP: 0812", "No. 123", "No. Meja 5", "NPWP: 01.234.567.8", "Tanggal:",
    "Jam 10", "Order #12", "Pelanggan: Budi", "Server: Ani", "Pelayan", "26/12/2026 Wib", "26-12-2026 WITA",
    "26 Des 2026 WIT", "INVOICE #A-12", "No Nota: A1234", "Nota No: A1234", "Nota No A1234", "INV-2026-001",
    "Invoice A-12", "Antrian: B", "Telp: 0812.3456.7890",
])
func barisDiAtasNamaTokoDilewati(baris: String) {
    let nama = { (isi: [String]) in Pembaca.baca(baris: isi + ["Subtotal 25.000"], diterima: .now)?.namaTerbaca }
    #expect(nama([baris, "SUMBER REJEKI"]) == "Sumber Rejeki")
    #expect(nama([baris]) == nil)
}

@Test(arguments: ["Meja Makan Contoh", "Order Kopi", "Nota Rasa", "Jam Gadang", "Nota Contoh", "7-Eleven Contoh", "Kopi 5 Desa"])
func namaTokoBerawalKataIsianTetapTerbaca(nama: String) {
    #expect(Pembaca.baca(baris: [nama, "Subtotal 25.000"], diterima: .now)?.namaTerbaca == nama)
}

/// SE No 76: ekor pola judul dokumen dulu memakan beberapa detik untuk satu baris ini.
@Test func barisPanjangTidakMembekukanPembaca() {
    let titik = String(repeating: ".", count: 64)
    let baris = "NOTA " + titik + String(repeating: "1", count: 64) + titik + ". x"
    #expect(baris.count == 200)
    let lama = ContinuousClock().measure { _ = Pembaca.baca(baris: [baris, "Subtotal 25.000"], diterima: .now) }
    #expect(lama < .seconds(1))
}

@Test(arguments: kasusNamaTeratas)
func barisTeratasBukanNamaToko(baris: [String], nama: String?) {
    #expect(Pembaca.baca(baris: baris, diterima: .now)?.namaTerbaca == nama)
}

@Test(arguments: [
    ("Merchant 26 Des 2026", nil), ("Nama Toko 26/12/2026", nil), ("Penerima 26 Desember 2026 12.30", nil),
    ("Merchant Hari Ini", nil), ("Toko Mei", "Toko Mei"), ("Toko Sumber 26", "Toko Sumber 26"),
] as [(String, String?)])
func labelDanWaktuSebarisBukanNama(atas: String, nama: String?) {
    #expect(Pembaca.baca(baris: [atas, "Subtotal 25.000"], diterima: .now)?.namaTerbaca == nama)
}
