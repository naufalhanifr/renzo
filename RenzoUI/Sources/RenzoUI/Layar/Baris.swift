import RenzoCore
import SwiftData
import SwiftUI

extension BarisTransaksi {
    init(_ t: Transaksi, denganTanggal: Bool = false, pemisah: Bool) {
        let golongan: String? = switch t.jenis {
        case .pengeluaran: t.kategori?.utama.nama
        case .pemasukan: t.kategori?.utama.nama ?? "Pemasukan"
        case .transfer: "Transfer"
        // Penyeimbang menyebut Bills pembayarannya.
        case .penyesuaian: t.modelContext.flatMap { KelolaBills.pembayaran(penyeimbang: t, $0)?.bills?.nama }
        case .refund: "Refund"
        }
        let pocket = t.jenis == .transfer ? nil : t.pocket?.nama
        self.init(
            ikon: t.jenis == .penyesuaian ? "edit20" : t.jenis == .transfer ? "transfer" : t.kategori?.ikon ?? "katLainnya", judul: t.judul,
            subjudul: golongan ?? "", nominal: t.jenis.teks(t.nominal), warna: t.jenis.warna, pemisah: pemisah,
            jam: denganTanggal ? Tanggal.tanpaHari(t.tanggal) : Tanggal.jam(t.tanggal), pocket: pocket)
    }

    /// Di Detail Kategori sub-nya sudah jadi judul kelompok: cukup "Pocket · tanggal".
    init(diSub t: Transaksi, pemisah: Bool) {
        self.init(
            ikon: t.kategori?.ikon ?? t.refundDari?.kategori?.ikon ?? "katLainnya", judul: t.judul, subjudul: "",
            nominal: t.jenis.teks(t.nominal), warna: t.jenis.warna, pemisah: pemisah,
            jam: Tanggal.pendek(t.tanggal), pocket: t.pocket?.nama)
    }

    /// `denganTanggal`: daftar yang tidak dikelompokkan per hari.
    init(_ p: PerluDicek, denganTanggal: Bool = false, pemisah: Bool) {
        let sumber = switch p.sumber {
        case .notifikasi: "Notifikasi"
        case .screenshot: "Dari screenshot"
        case .struk: "Dari struk"
        case .manual: "Manual"
        }
        self.init(
            // Transfer dan Refund masih menyimpan Kategori lamanya; yang dipakai milik jenisnya sekarang.
            ikon: p.jenis == .transfer
                ? "transfer" : (p.jenis == .refund ? p.refundDari?.kategori : p.kategori)?.ikon ?? "katLainnya",
            judul: p.judul.isEmpty ? "Pilih Jenis" : p.judul,
            subjudul: sumber,
            nominal: p.nominal.map(Rupiah.teks) ?? "Rp –", warna: Warna.teksSecondary,
            perluDicek: !denganTanggal, pemisah: pemisah,
            jam: denganTanggal ? Tanggal.lengkap(p.tanggal) : Tanggal.jam(p.tanggal))
        // Tanggal dan jamnya turun bila tidak muat di samping sumbernya, tidak dipotong.
        turun = true
    }
}

extension PersistentModel {
    /// Baris milik objek yang baru dihapus masih sempat digambar ulang sebelum daftarnya diperbarui; membaca
    /// isiannya saat itu menutup app. Periksa ini sebelum menyentuh apa pun selain `persistentModelID`.
    var terhapus: Bool { isDeleted || modelContext == nil }
}

/// Untuk layar yang memegang satu data yang bisa dihapus dari luar (popup, notifikasi): begitu hilang, `isi` tidak
/// dibaca lagi dan layarnya menutup sendiri. `nil`: tidak memegang apa pun.
struct SelamaAda<Isi: View>: View {
    let data: (any PersistentModel)?
    @ViewBuilder let isi: () -> Isi
    @Environment(\.dismiss) private var tutup

    var body: some View {
        if data?.terhapus == true { Warna.page.onAppear { tutup() } } else { isi() }
    }
}
