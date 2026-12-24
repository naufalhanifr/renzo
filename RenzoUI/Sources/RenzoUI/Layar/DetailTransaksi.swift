import RenzoCore
import SwiftData
import SwiftUI
import UserNotifications

extension View {
    /// Membuka "Detail transaksi". Penghapusan dilakukan setelah layarnya tertutup.
    func detailTransaksi(_ dibuka: Binding<Transaksi?>) -> some View {
        modifier(AlurDetail(dibuka: dibuka))
    }
}

private struct AlurDetail: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(\.billsBerubah) private var billsBerubah
    @Binding var dibuka: Transaksi?
    @State private var dibuang: Transaksi?
    @State private var pesan: PesanToast?

    func body(content: Content) -> some View {
        content
            .navigationDestination(item: $dibuka) { t in
                DetailTransaksi(transaksi: t) {
                    dibuang = t
                    dibuka = nil
                }
                // Baru dihapus setelah layarnya benar-benar tertutup.
                .onDisappear(perform: hapus)
            }
            .toast($pesan)
    }

    private func hapus() {
        guard let t = dibuang else { return }
        dibuang = nil
        pesan = hapusTransaksi(t, context, billsBerubah) { pesan = $0 }
    }
}

/// Dipanggil setelah Detail tertutup.
@MainActor func hapusTransaksi(
    _ t: Transaksi, _ context: ModelContext, _ billsBerubah: @escaping @MainActor () -> Void,
    tampil: @escaping @MainActor (PesanToast?) -> Void
) -> PesanToast {
    do {
        let id = try Pencatat.hapusTransaksi(t, context).map(\.uuidString)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: id)
        let pesan = toastHapus("Transaksi dihapus", context, tampil: tampil, sesudah: billsBerubah)
        // Yang dihapus bisa pembayaran Bills: tempo itu belum lunas lagi.
        billsBerubah()
        return pesan
    } catch GalatCatat.penyeimbang {
        return PesanToast(teksPenyeimbang, nada: .bahaya)
    } catch {
        return PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
    }
}

let teksPenyeimbang = "Penyesuaian ini mengikuti pembayaran Bills. Ubah atau hapus pembayarannya."
private let teksPenyeimbangMasuk = "Penyesuaian ini mengikuti pemasukan terjadwal. Ubah atau hapus pemasukannya."

struct DetailTransaksi: View {
    @Environment(\.dismiss) private var tutup
    @Environment(\.modelContext) private var context
    @Environment(\.billsBerubah) private var billsBerubah
    @State private var lepas = false
    @State private var edit = false
    @State private var dialog = false
    @State private var pesan: PesanToast?
    let transaksi: Transaksi
    let hapus: () -> Void

    private var akibatHapus: String {
        let refund = Pencatat.totalRefund(transaksi)
        let ikut = refund > 0 ? "Refund \(Rupiah.teks(refund)) ikut terhapus. " : ""
        let biaya = (try? Pencatat.biayaTercatat(transaksi, context)).flatMap { $0 }
        let admin = biaya.map { "Biaya admin \(Rupiah.teks($0.nominal)) ikut terhapus." } ?? ""
        return "Saldo Pocket dihitung ulang. \(ikut)\(admin)".rpUtuh
    }

    var body: some View { SelamaAda(data: transaksi) { rincian } }

    @ViewBuilder private var rincian: some View {
        let t = transaksi
        // Penyeimbang "udah termasuk di Saldo" hanya berubah lewat pembayarannya.
        let pembayaran = t.jenis == .penyesuaian ? KelolaBills.pembayaran(penyeimbang: t, context) : nil
        let bills = (pembayaran ?? t).bills
        HalamanIsian("Detail Transaksi", kembali: { tutup() }) {
            Text(t.jenis.teks(t.nominal)).gaya(.display, t.jenis.warna).lineLimit(1).minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity)
                // Di atas jarak wadah 12: nominal ke kartu jadi 24.
                .padding(.bottom, Spasi.s12)
            KartuBaris {
                baris("Nama", t.judul)
                if t.jenis == .transfer {
                    baris("Dari", t.pocket?.nama)
                    baris("Ke", t.pocketTujuan?.nama)
                } else {
                    if t.jenis != .penyesuaian {
                        baris("Kategori", t.kategori?.utama.nama)
                        if let sub = t.kategori, sub.induk != nil { baris("Sub Kategori", sub.nama) }
                    }
                    baris("Pocket", t.pocket?.nama)
                }
                baris("Cara Catat", caraCatat)
                baris("Tanggal", Tanggal.lengkap(t.tanggal), pemisah: bills != nil)
                if let bills { baris(bills.pemasukan ? "Jadwal" : "Bills", bills.nama, pemisah: false) }
            }
            if pembayaran != nil {
                Text(bills?.pemasukan == true ? teksPenyeimbangMasuk : teksPenyeimbang).gaya(.label, Warna.teksSecondary).frame(maxWidth: .infinity, alignment: .leading)
            }
        } kanan: {
            // Refund dan Penyesuaian dibuat ulang, bukan diubah.
            if t.jenis != .refund && t.jenis != .penyesuaian {
                TombolIkon(ikon: "edit", label: "Edit transaksi") { edit = true }
            }
            if pembayaran == nil { TombolIkon(ikon: "trash", label: "Hapus transaksi") { dialog = true } }
        } aksi: {
            if let b = t.bills {
                Button(b.pemasukan ? "Lepas dari Jadwal" : "Lepas dari Bills") { lepas = true }.buttonStyle(.kedua)
            }
        }
        .lapisan(lepas) {
            if let b = t.bills {
                Dialog(
                    "Lepas dari \(b.nama)?",
                    isi: "Transaksi ini tetap ada. \(b.nama) kembali "
                        + (b.pemasukan ? "belum masuk" : "belum lunas, nominalnya kembali seperti sebelumnya,")
                        + " dan nama dari notifikasinya dilupakan."
                ) {
                    Button("Batal") { lepas = false }.buttonStyle(.kedua)
                    Button("Lepas", action: lepaskan).buttonStyle(.utama)
                }
            }
        }
        .lapisan(dialog) {
            Dialog("Hapus Transaksi?", isi: akibatHapus, bahaya: true) {
                Button("Batal") { dialog = false }.buttonStyle(.kedua)
                Button("Hapus") {
                    Getar.hapus()
                    hapus()
                }.buttonStyle(.utama)
            }
        }
        .navigationDestination(isPresented: $edit) { CatatManual(ubah: transaksi) { pesan = $0 }.equatable() }
        .toast($pesan)
    }

    private func lepaskan() {
        lepas = false
        do {
            try KelolaBills.lepas(transaksi, context)
            billsBerubah()
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }

    private var caraCatat: String {
        switch transaksi.sumber {
        case .notifikasi: "Notifikasi"
        case .screenshot: "Dari screenshot"
        case .struk: "Dari struk"
        case .manual: "Manual"
        }
    }

    private func baris(_ label: String, _ nilai: String?, pemisah: Bool = true) -> some View {
        BarisIsian(label, nilai: nilai ?? "–", pemisah: pemisah, panah: false)
    }
}
