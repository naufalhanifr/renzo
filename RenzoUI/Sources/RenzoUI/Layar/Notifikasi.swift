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
    @State private var kartu: PerluDicek?
    @State private var pesan: PesanToast?

    @Environment(\.hariIni) private var hariIni

    var body: some View {
        let kelompok = Dictionary(grouping: semua) { Calendar.renzo.startOfDay(for: $0.tanggal) }
            .sorted { $0.key > $1.key }
        HalamanIsian("Notifikasi", kembali: { tutup() }) {
            if semua.isEmpty {
                EmptyState(
                    ikon: "bell", judul: "Belum Ada Kabar", isi: "Kalau ada yang perlu kamu cek, muncul di sini.")
                .containerRelativeFrame(.vertical) { tinggi, _ in tinggi * 0.8 }
            }
            ForEach(kelompok, id: \.key) { hari, daftar in
                Tumpuk {
                    Text(judul(hari)).gaya(.body, Warna.teksSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    if hari == kelompok.first?.key, semua.contains(where: { !$0.dibaca }) {
                        Button { tandai(semua) } label: {
                            Text("Tandai semua sudah dibaca").gaya(.body).frame(minHeight: 44).contentShape(.rect)
                        }
                        .buttonStyle(.baris)
                        .padding(.vertical, -Spasi.s12)
                        .layoutPriority(1)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(daftar) { p in
                        Button { buka(p) } label: { baris(p, pemisah: p !== daftar.last) }
                            .buttonStyle(.baris)
                    }
                }
                .permukaan(Warna.card, elevasi: .satu)
            }
        }
        .toast($pesan)
        .kartuKonfirmasi($kartu)
        .detailBills($detail, hariIni: hariIni)
    }

    /// Sasaran yang sudah tidak ada tidak membuka apa-apa; untuk Perlu dicek diberi tahu sebabnya.
    private func buka(_ p: Pemberitahuan) {
        tandai([p])
        kartu = perluDicek.first { $0.id == p.sasaran }
        if p.jenis == .perluDicek, kartu == nil { pesan = PesanToast("Transaksi ini sudah diurus.", nada: .info) }
        detail = Kabar.jatuhTempo(p).flatMap { tempo in
            bills.first { $0.id == p.sasaran }.map { TempoBills(bills: $0, tempo: tempo) }
        }
    }

    private func baris(_ p: Pemberitahuan, pemisah: Bool) -> some View {
        HStack(spacing: Spasi.s12) {
            Ubin(ikon: p.jenis == .billsBesok || p.jenis == .billsTerlewat ? "bills" : "warning", ukuran: .baris)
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

    private func tandai(_ daftar: [Pemberitahuan]) {
        for p in daftar where !p.dibaca { p.dibaca = true }
        do { try context.save() } catch {
            context.rollback()
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}
