import SwiftUI

/// Nomor versi app, dari Bundle app.
let versiApp = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

/// Isi "Yang Baru", versi terbaru di atas. Isi saat menaikkan `MARKETING_VERSION`; diperiksa tes app.
public let yangBaru: [(versi: String, perubahan: [String])] = [
    (
        "0.5.5",
        [
            "Stats kini dibuka dengan Kategori, lalu Tren. Aman Dibelanjakan dan Bebas Periode dihapus.",
            "Popup Konfirmasi bisa dipilih: Tiap Transaksi atau Hanya Back Tap.",
            "Back Tap membuka kartu yang sudah menunggu di Perlu Dicek, bukan membuat kartu kedua.",
            "Popup konfirmasi kini punya tombol Jangan Dicatat.",
        ]
    ),
    (
        "0.5.4",
        [
            "Pocket yang sudah punya Transaksi kini bisa dihapus. Transaksinya tetap tersimpan dan Total Saldo tidak berubah.",
            "Hapus dan Sembunyikan Pocket kini dua tombol terpisah di Detail Pocket.",
        ]
    ),
    (
        "0.5.3",
        [
            "Tren bisa dilihat per hari, minggu, bulan, dan tahun.",
            "Tab Jadwal di Stats kini juga berisi jadwal Pemasukan.",
            "VoiceOver membacakan baris transaksi tanpa jeda kosong.",
        ]
    ),
    (
        "0.5.2",
        [
            "Bills dan jadwal Pemasukan yang sudah dibayar langsung menampilkan tanggal berikutnya.",
            "Nama toko dibaca dari layar juga saat notifikasi bank tidak menyebut bayar ke siapa.",
            "Halaman Notifikasi punya tombol Tandai semua dibaca dan Hapus semua.",
        ]
    ),
    (
        "0.5.1",
        [
            "Pemasukan dari jadwal yang ditandai Sudah masuk sekarang tampil di Daily.",
            "Uang masuk dari notifikasi bank tidak lagi tercatat dua kali dengan jadwalnya.",
            "Pembayaran Bills yang terlambat tetap dikenali selama Bills masih tampil Terlewat.",
            "Notifikasi \"Udah ada catatan yang mirip\" langsung membuka kartu yang dimaksud.",
        ]
    ),
    (
        "0.5.0",
        [
            "Split Bill: bagi tagihan, lalu lihat siapa yang sudah bayar.",
            "Uang yang kembali dari teman mengurangi Pengeluaran.",
        ]
    ),
    (
        "0.4.0",
        [
            "Nama toko diisi dari layar bila notifikasinya tidak menyebutnya.",
            "Nama tampil di popup, ketuk untuk menggantinya di Renzo.",
            "Screenshot halaman hasil melengkapi catatan yang sudah ada.",
            "Pasang ulang Catat Renzo: hapus yang lama, lalu tambah lagi dari Setup Shortcuts.",
        ]
    ),
    (
        "0.3.1",
        [
            "Biaya yang sudah masuk total tidak dicatat dua kali.",
            "Biaya admin terlihat di kartu sebelum kamu konfirmasi.",
            "Transfer antar rekening sendiri lebih mudah dikenali.",
        ]
    ),
    (
        "0.3.0",
        [
            "Jadwal: Bills dan Pemasukan yang ditunggu di satu tempat.",
            "Ganti Jenis langsung di popup, sisanya lewat Ubah di Renzo.",
            "Renzo mengingat nama kamu dan Kategori yang paling sering dipakai.",
            "Ketuk Kategori di Stats, lihat isinya per Sub Kategori.",
            "Semua notifikasi Renzo masuk ke halaman Notifikasi.",
            "Kartu Perlu Dicek berikutnya langsung terbuka, dan diingatkan jam 20.00.",
        ]
    ),
    (
        "0.2.1",
        [
            "Grafik di Stats bisa diketuk.",
            "Tambah Kategori bisa langsung beberapa Sub Kategori.",
            "Baris transaksi menulis Pocket, Kategori, dan jam.",
            "Kategori yang masih dipakai tidak bisa dihapus.",
            "Ketuk menu di bawah, layarnya tampil dari atas.",
            "Isi layar tidak lagi tertutup menu bawah.",
            "Mengganti Jenis satu transaksi tidak lagi mengubah transaksi dari orang lain.",
            "Nama Kategori yang sudah dihapus bisa dipakai lagi.",
        ]
    ),
    (
        "0.2.0",
        [
            "Semua transaksi dari notifikasi kamu konfirmasi dulu, termasuk Bills.",
            "Satu bank dengan beberapa Pocket dikenali dari nama kantongnya.",
            "Form Bills dibagi jadi Tagihan dan Jadwal.",
            "Kategori dan Sub Kategori jadi dua baris di form.",
            "Bagian Tentang di More.",
        ]
    ),
    (
        "0.1.0",
        [
            "Catat dari notifikasi bank, screenshot, dan foto struk.",
            "Bills dengan pengingat sehari sebelum jatuh tempo.",
            "Budget per Kategori dan sub Kategori.",
        ]
    ),
]

struct TentangRenzo: View {
    @Environment(\.dismiss) private var tutup

    private let fitur = [
        ("bell", "Dari Notifikasi", "Notifikasi bank dan e-wallet dibaca, kamu tinggal konfirmasi."),
        ("receipt20", "Dari Screenshot dan Struk", "Nominal dan nama tokonya diisi otomatis."),
        ("calendar", "Bills dan Budget", "Diingatkan sebelum jatuh tempo, dan kelihatan sisa batas belanjanya."),
        ("lock", "Tersimpan di iPhone Ini", "Catatanmu tidak dikirim ke Renzo."),
    ]

    var body: some View {
        HalamanIsian("Tentang Renzo", kembali: { tutup() }) {
            VStack(spacing: Spasi.s8) {
                LogoBerputar()
                Group {
                    Text("Renzo").gaya(.title, Warna.teksSecondary).accessibilityAddTraits(.isHeader)
                    Text("Versi \(versiApp)").gaya(.body, Warna.teksSecondary)
                    Text("Renzo mencatat keuanganmu tanpa perlu mengetik satu per satu.")
                        .gaya(.body, Warna.teksSecondary)
                }
                .multilineTextAlignment(.center)
                KartuBaris {
                    ForEach(fitur, id: \.1) { ikon, judul, isi in
                        HStack(spacing: Spasi.s12) {
                            Ubin(ikon: ikon, ukuran: .baris)
                            VStack(alignment: .leading, spacing: Spasi.s2) {
                                Text(judul).gaya(.bodyMedium)
                                Text(isi).gaya(.label, Warna.teksSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(Spasi.s12)
                        .accessibilityElement(children: .combine)
                        if judul != fitur.last?.1 { Garis() }
                    }
                }
            }
        }
    }
}

struct LayarYangBaru: View {
    @Environment(\.dismiss) private var tutup

    var body: some View {
        HalamanIsian("Yang Baru", kembali: { tutup() }) {
            ForEach(yangBaru, id: \.versi) { rilis in
                JudulBagian(rilis.versi)
                KartuBaris {
                    VStack(alignment: .leading, spacing: Spasi.s8) {
                        ForEach(rilis.perubahan, id: \.self) { teks in
                            HStack(alignment: .firstTextBaseline, spacing: Spasi.s8) {
                                Text("•").gaya(.body, Warna.teksSecondary).accessibilityHidden(true)
                                Text(teks).gaya(.body, Warna.teksSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .padding(Spasi.s12)
                }
            }
        }
    }
}
