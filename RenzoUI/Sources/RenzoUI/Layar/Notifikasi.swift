import RenzoCore
import SwiftData
import SwiftUI

/// Lonceng di header; titik merah selama ada yang belum dibaca.
struct TombolNotifikasi: View {
    @Environment(\.hariIni) private var hariIni
    @Query(filter: #Predicate<Pemberitahuan> { !$0.dibaca }) private var belumDibaca: [Pemberitahuan]
    @State private var buka = false

    var body: some View {
        TombolIkon(ikon: "bell", label: "Notifikasi", titik: !belumDibaca.isEmpty) { buka = true }
            .navigationDestination(isPresented: $buka) { DaftarNotifikasi() }
    }
}

private struct DaftarNotifikasi: View {
    @Environment(\.dismiss) private var tutup
    @Environment(\.modelContext) private var context
    @Query(sort: \Pemberitahuan.tanggal, order: .reverse) private var semua: [Pemberitahuan]
    @Query private var perluDicek: [PerluDicek]
    @Query private var bills: [Bills]
    @State private var detail: TempoBills?
    @State private var dilihat: Transaksi?
    @State private var kartu: PerluDicek?
    @State private var pesan: PesanToast?
    @State private var dialog = false
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    @Environment(\.hariIni) private var hariIni

    var body: some View {
        let kelompok = Dictionary(grouping: semua) { Calendar.renzo.startOfDay(for: $0.tanggal) }
            .sorted { $0.key > $1.key }
        HalamanIsian("Notifikasi", kembali: { tutup() }) {
            if semua.isEmpty {
                EmptyState(ikon: "bell", judul: "Belum Ada Kabar", isi: "Kabar dari Renzo muncul di sini.")
                    .setinggi(0.8)
            }
            // Lazy: barisnya bisa ratusan.
            LazyVStack(spacing: Spasi.s12) {
                ForEach(kelompok, id: \.key) { hari, daftar in
                    Text(judul(hari)).gaya(.body, Warna.teksSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    LazyVStack(spacing: 0) {
                        ForEach(daftar) { p in
                            Button { buka(p) } label: { baris(p, pemisah: p !== daftar.last) }
                                .buttonStyle(.baris)
                        }
                    }
                    .permukaan(Warna.card, elevasi: .satu)
                }
            }
        } atas: {
            // Huruf aksesibilitas: bertumpuk rata kiri, labelnya utuh (No 264).
            let besar = ukuranHuruf.isAccessibilitySize
            let susunan = besar
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spasi.s8))
                : AnyLayout(HStackLayout(spacing: Spasi.s12))
            susunan {
                tombolDaftar("Tandai semua dibaca", Warna.teksPrimary, aktif: semua.contains { !$0.dibaca }) {
                    tandai(semua)
                }
                if !besar { Spacer(minLength: 0) }
                tombolDaftar("Hapus semua", Warna.bahaya, aktif: !semua.isEmpty) { dialog = true }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Tingginya mengikuti teks, tidak ditekan ScrollView di bawahnya.
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Spasi.s16)
            // Teksnya 8 di bawah header; sisa tinggi 44 ketukan menumpang di jarak atas daftar.
            .padding(.top, Spasi.s8 - 10)
            .padding(.bottom, -10)
            .zIndex(1)
        }
        .lapisan(dialog) {
            Dialog(
                "Hapus semua notifikasi?",
                isi: "Semua baris di halaman ini dihapus. Transaksi, Bills, dan Perlu Dicek tetap ada.",
                bahaya: true
            ) {
                Button("Batal") { dialog = false }.buttonStyle(.kedua)
                Button("Hapus") {
                    dialog = false
                    Getar.hapus()
                    hapusSemua()
                }.buttonStyle(.utama)
            }
        }
        .toast($pesan)
        .kartuKonfirmasi($kartu)
        .detailBills($detail, hariIni: hariIni)
        .detailTransaksi($dilihat)
    }

    /// Sasaran yang sudah tidak ada tidak membuka apa-apa, hanya diberi tahu.
    private func buka(_ p: Pemberitahuan) {
        tandai([p])
        switch p.jenis {
        case .tercatat, .lunas:
            let id = p.sasaran ?? UUID()
            dilihat = try? context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })).first
            if dilihat == nil { pesan = PesanToast("Transaksi ini sudah dihapus.", nada: .info) }
        case .perluDicek:
            kartu = perluDicek.first { $0.id == p.sasaran }
            if kartu == nil { pesan = PesanToast("Transaksi ini sudah diurus.", nada: .info) }
        case .billsBesok, .billsTerlewat:
            detail = Kabar.jatuhTempo(p).flatMap { tempo in
                bills.first { $0.id == p.sasaran }.map { TempoBills(bills: $0, tempo: tempo) }
            }
            if detail == nil { pesan = PesanToast("\(p.judul.hasPrefix("Pemasukan") ? "Pemasukan" : "Bills") ini sudah dihapus.", nada: .info) }
        case .tidakTerbaca, .dilewati:
            break
        }
    }

    private func ikon(_ jenis: JenisPemberitahuan) -> String {
        switch jenis {
        case .tercatat: "check"
        case .lunas, .billsBesok, .billsTerlewat: "bills"
        case .dilewati: "info"
        case .perluDicek, .tidakTerbaca: "warning"
        }
    }

    private func baris(_ p: Pemberitahuan, pemisah: Bool) -> some View {
        HStack(spacing: Spasi.s12) {
            Ubin(ikon: ikon(p.jenis), ukuran: .baris)
            // Huruf aksesibilitas: jam turun ke bawah teks, supaya kata tidak patah di tengah.
            Tumpuk(jarak: Spasi.s12) {
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(p.judul).gaya(.body)
                    Text(p.isi.rpUtuh).gaya(.label, Warna.teksSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: Spasi.s8) {
                    Text(Tanggal.jam(p.tanggal)).gaya(.label, Warna.teksSecondary)
                    Circle().fill(Warna.bahaya).frame(width: 8, height: 8).opacity(p.dibaca ? 0 : 1)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(Spasi.s12)
        .overlay(alignment: .bottom) {
            if pemisah { Garis() }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityValue(p.dibaca ? "" : "Belum dibaca")
    }

    private func judul(_ hari: Date) -> String {
        let kalender = Calendar.renzo
        let selisih = kalender.dateComponents([.day], from: hari, to: kalender.startOfDay(for: hariIni)).day
        return switch selisih {
        case 0: "Hari ini"
        case 1: "Kemarin"
        default: Tanggal.tanpaHari(hari)
        }
    }

    private func tombolDaftar(
        _ label: String, _ warna: Color, aktif: Bool, aksi: @escaping () -> Void
    ) -> some View {
        Button(action: aksi) {
            Text(label).gaya(.body, aktif ? warna : Warna.teksDisabled).frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.baris)
        .disabled(!aktif)
    }

    private func hapusSemua() {
        do { try Kabar.hapusSemua(context) } catch {
            context.rollback()
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }

    private func tandai(_ daftar: [Pemberitahuan]) {
        for p in daftar where !p.dibaca { p.dibaca = true }
        do { try context.save() } catch {
            context.rollback()
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}
