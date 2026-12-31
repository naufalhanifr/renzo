import RenzoCore
import SwiftData
import SwiftUI
import UserNotifications

extension Pocket {
    /// Di Detail dan form Transaksi: Pocket yang dihapus tetap disebut, bertanda (PRD §2 Hapus Pocket).
    var namaTampil: String { dihapus ? "\(nama) · Dihapus" : nama }
}

extension View {
    /// Membuka "Detail transaksi". Penghapusan dilakukan setelah layarnya tertutup.
    func detailTransaksi(_ dibuka: Binding<Transaksi?>) -> some View {
        modifier(AlurDetail(dibuka: dibuka))
    }
}

/// Layar paling bawah tentang `transaksi`. Menghapusnya dari layar di atas: `tutup` semua layar itu sekaligus, baru
/// hapus, lalu `tampil` toast di sini. Layar di tengah tumpukan tidak selalu bisa menutup dirinya sendiri.
struct ToastInduk {
    let transaksi: Transaksi
    let tutup: @MainActor () -> Void
    let tampil: @MainActor (PesanToast?) -> Void
}

extension EnvironmentValues {
    @Entry var toastInduk: ToastInduk?
}

private struct AlurDetail: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(\.billsBerubah) private var billsBerubah
    @Environment(\.toastInduk) private var induk
    @Binding var dibuka: Transaksi?
    @State private var dibuang: Transaksi?
    @State private var pesan: PesanToast?

    func body(content: Content) -> some View {
        content
            .navigationDestination(item: $dibuka) { t in
                DetailTransaksi(transaksi: t) {
                    dibuang = t
                    if let induk, induk.transaksi === t { induk.tutup() } else { dibuka = nil }
                }
                // Baru dihapus setelah layarnya benar-benar tertutup.
                .onDisappear(perform: hapus)
                .environment(\.toastInduk, induk?.transaksi === t ? induk : ToastInduk(transaksi: t, tutup: { dibuka = nil }) { pesan = $0 })
            }
            .toast($pesan)
    }

    private func hapus() {
        guard let t = dibuang else { return }
        dibuang = nil
        let sendiri: @MainActor (PesanToast?) -> Void = { pesan = $0 }
        let tampil = induk?.transaksi === t ? induk!.tampil : sendiri
        tampil(hapusTransaksi(t, context, billsBerubah, tampil: tampil))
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
    @Query private var bagian: [BagianSplit]
    @Query private var semua: [Transaksi]
    @State private var bagi: Transaksi?
    @State private var splitDilihat: Transaksi?
    @State private var sambung = false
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
        let kembali = transaksi.refund.reduce(0) { $0 + $1.nominal }
        let ikut =
            SplitBill.punyaSplit(transaksi)
            ? (kembali > 0 ? "Split Bill dan uang kembali \(Rupiah.teks(kembali)) ikut terhapus. " : "Split Bill ikut terhapus. ")
            : refund > 0 ? "Refund \(Rupiah.teks(refund)) ikut terhapus. " : ""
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
        let split = SplitBill.ringkasan(t, bagian)
        let bisaSambung =
            t.jenis == .pemasukan && t.bills == nil && t.kompensasi == nil
            && SplitBill.daftar(semua, bagian).contains { !$0.lunas }
        HalamanIsian("Detail Transaksi", kembali: { tutup() }) {
            Text(t.jenis.teks(t.nominal)).gaya(.display, t.jenis.warna).nominalUtuh()
                .frame(maxWidth: .infinity)
                // Di atas jarak wadah 12: nominal ke kartu jadi 24.
                .padding(.bottom, Spasi.s12)
            KartuBaris {
                baris("Nama", t.judul)
                if t.jenis == .transfer {
                    baris("Dari", t.pocket?.namaTampil)
                    baris("Ke", t.pocketTujuan?.namaTampil)
                } else {
                    if t.jenis != .penyesuaian {
                        baris("Kategori", t.kategori?.utama.nama)
                        if let sub = t.kategori, sub.induk != nil { baris("Sub Kategori", sub.nama) }
                    }
                    baris("Pocket", t.pocket?.namaTampil)
                }
                baris("Cara Catat", caraCatat)
                baris("Tanggal", Tanggal.lengkap(t.tanggal), pemisah: bills != nil)
                if let bills { baris(bills.pemasukan ? "Jadwal" : "Bills", bills.nama, pemisah: false) }
            }
            if let split {
                KartuBaris {
                    Button {
                        // Toast lama muncul lagi sepulang dari detail split dan menutupi "Undo".
                        pesan = nil
                        splitDilihat = t
                    } label: {
                        BarisIsian(
                            "Split Bill",
                            nilai: split.lunas ? "Lunas" : "\(split.sudahBayar) dari \(split.perluBayar) sudah bayar", pemisah: true)
                    }
                    .buttonStyle(.baris)
                    BarisIsian("Sudah kembali", nilai: Rupiah.teks(split.sudahKembali), pemisah: true, panah: false)
                    BarisIsian("Dihitung pengeluaran", nilai: Rupiah.teks(split.pengeluaran), pemisah: false, panah: false)
                }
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
            if t.jenis == .pengeluaran && split == nil {
                Button("Split Bill") { bagi = t }.buttonStyle(.kedua)
            }
            if bisaSambung {
                Button("Sambungkan ke Split Bill") { sambung = true }.buttonStyle(.kedua)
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
        .bagiTagihan($bagi) { pesan = PesanToast("Split Bill tersimpan") }
        .detailSplit($splitDilihat)
        .navigationDestination(isPresented: $sambung) { SambungSplit(pemasukan: transaksi) { pesan = $0 } }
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
