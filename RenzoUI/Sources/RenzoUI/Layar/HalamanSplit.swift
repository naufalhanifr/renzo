import RenzoCore
import SwiftData
import SwiftUI

/// Halaman "Split Bill": yang belum lunas dan yang sudah lunas.
struct LayarSplit: View {
    @Environment(\.dismiss) private var tutup
    @Query private var transaksi: [Transaksi]
    @Query private var bagian: [BagianSplit]
    @State private var baru = false
    @State private var mau: (() -> Void)?
    @State private var pilih = false
    @State private var catat = false
    @State private var kartu: PerluDicek?
    /// Id yang sudah ada saat "Transaksi Baru" diketuk, untuk mengenali yang baru tersimpan.
    @State private var sebelum: Set<UUID>?
    @State private var catatNanti = false
    @State private var terlihat = false
    @State private var bagi: Transaksi?
    @State private var pesananBaru: PesananSplit?
    @State private var dilihat: Transaksi?
    @State private var pesan: PesanToast?
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    var body: some View {
        let daftar = SplitBill.daftar(transaksi, bagian)
        HalamanIsian("Split Bill", kembali: { tutup() }) {
            if daftar.isEmpty {
                EmptyState(ikon: "kat-users", judul: "Belum ada split", isi: "Bagi tagihan dengan teman, lalu lihat siapa yang sudah bayar.")
            }
            kelompok("Belum lunas", daftar.filter { !$0.lunas })
            kelompok("Sudah lunas", daftar.filter(\.lunas))
        } aksi: {
            Button("Split Baru") {
                sebelum = nil
                baru = true
            }
            .buttonStyle(.utama)
        }
        .lembar(tampil: $baru, selesai: {
            mau?()
            mau = nil
        }) {
            VStack(alignment: .leading, spacing: Spasi.s12) {
                Text("Split Baru").gaya(.subtitle).accessibilityAddTraits(.isHeader)
                BarisMenu("receipt", "Pilih Transaksi", "Pakai pengeluaran yang sudah tercatat") {
                    mau = { pilih = true }
                    baru = false
                }
                BarisMenu("plus", "Transaksi Baru", "Scan struk atau isi sendiri, lalu di-split") {
                    mau = transaksiBaru
                    baru = false
                }
            }
        }
        .navigationDestination(isPresented: $pilih) {
            PilihTransaksi {
                catatNanti = true
                pilih = false
            } tersimpan: {
                pilih = false
                pesan = PesanToast("Split Bill tersimpan")
            }
        }
        .menuCatat(tampil: $catat, kartu: $kartu, terbaca: $pesananBaru)
        .kartuKonfirmasi($kartu)
        .bagiTagihan($bagi, pesanan: pesananBaru) { pesan = PesanToast("Split Bill tersimpan") }
        .detailSplit($dilihat)
        .onAppear {
            terlihat = true
            if catatNanti {
                catatNanti = false
                transaksiBaru()
            } else {
                cekBaru()
            }
        }
        .onDisappear { terlihat = false }
        .onChange(of: transaksi.count) { cekBaru() }
        .onChange(of: kartu) { cekBaru() }
        .toast($pesan)
    }

    private func transaksiBaru() {
        sebelum = Set(transaksi.map(\.id))
        pesananBaru = nil
        catat = true
    }

    private func cekBaru() {
        guard terlihat, kartu == nil, let sebelum,
            let t = transaksi.first(where: { $0.jenis == .pengeluaran && !sebelum.contains($0.id) })
        else { return }
        self.sebelum = nil
        bagi = t
    }

    @ViewBuilder private func kelompok(_ judul: String, _ daftar: [RingkasanSplit]) -> some View {
        if !daftar.isEmpty {
            JudulBagian(judul)
            KartuBaris {
                ForEach(daftar) { s in
                    Button {
                        sebelum = nil
                        // Toast lama muncul lagi sepulang dari detail dan menutupi "Undo".
                        pesan = nil
                        dilihat = s.transaksi
                    } label: {
                        baris(s, pemisah: s.id != daftar.last?.id)
                    }
                    .buttonStyle(.baris)
                }
            }
        }
    }

    private func baris(_ s: RingkasanSplit, pemisah: Bool) -> some View {
        let t = s.transaksi
        let teman = s.orang.count - 1
        return HStack(spacing: Spasi.s12) {
            Ubin(ikon: t.kategori?.ikon ?? "katLainnya", ukuran: .baris)
            Tumpuk(jarak: Spasi.s8) {
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(t.judul).gaya(.bodyMedium)
                    Text(
                        s.lunas
                            ? "\(teman) orang · \(Tanggal.tanpaHari(t.tanggal))"
                            : "\(s.sudahBayar) dari \(s.perluBayar) sudah bayar"
                    )
                    .gaya(.label, Warna.teksSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: ukuranHuruf.isAccessibilitySize ? .leading : .trailing, spacing: Spasi.s4) {
                    Text(Rupiah.teks(s.lunas ? s.sudahKembali : s.belumKembali)).gaya(.bodyMedium).nominalUtuh()
                    if s.lunas {
                        Lencana(teks: "Lunas", nada: .sukses)
                    } else {
                        Text("belum kembali").gaya(.label, Warna.teksSecondary)
                    }
                }
            }
        }
        .padding(Spasi.s12)
        .overlay(alignment: .bottom) { if pemisah { Garis() } }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Pengeluaran yang belum punya split, per hari.
private struct PilihTransaksi: View {
    @Environment(\.dismiss) private var tutup
    @Query private var transaksi: [Transaksi]
    @Query private var bagian: [BagianSplit]
    let baru: () -> Void
    let tersimpan: () -> Void
    @State private var bagi: Transaksi?

    private var hari: [RiwayatHari] {
        let sudah = Set(bagian.map(\.transaksi))
        let bisa = transaksi.filter { $0.jenis == .pengeluaran && !sudah.contains($0.id) }
        return Dictionary(grouping: bisa) { Calendar.renzo.startOfDay(for: $0.tanggal) }
            .map { hari, t in
                RiwayatHari(
                    id: hari, baris: t.sorted { $0.tanggal > $1.tanggal }.map(RiwayatHari.Baris.transaksi), masuk: 0,
                    keluar: t.reduce(0) { $0 + $1.nominal - Pencatat.totalRefund($1) })
            }
            .sorted { $0.id > $1.id }
    }

    var body: some View {
        let daftar = hari
        HalamanIsian("Pilih Transaksi", kembali: { tutup() }) {
            if daftar.isEmpty {
                EmptyState(ikon: "receipt", judul: "Belum ada transaksi", isi: "Pengeluaran yang belum di-split akan muncul di sini.")
            }
            LazyVStack(spacing: Spasi.s12) {
                ForEach(daftar) { h in KartuHari(hari: h) { bagi = $0 } }
            }
        } aksi: {
            if daftar.isEmpty { Button("Transaksi Baru", action: baru).buttonStyle(.utama) }
        }
        .bagiTagihan($bagi, selesai: tersimpan)
    }
}
