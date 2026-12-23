import RenzoCore
import SwiftData
import SwiftUI

/// Kategori Pengeluaran dan Pemasukan.
struct DaftarKategori: View {
    private enum Jenis: String, CaseIterable {
        case pengeluaran = "Pengeluaran", pemasukan = "Pemasukan"
        var kategori: JenisKategori { self == .pengeluaran ? .pengeluaran : .pemasukan }
    }

    @Environment(\.dismiss) private var tutup
    @Query private var semua: [Kategori]
    @State private var jenis = Jenis.pengeluaran
    @State private var dibuka: Kategori?
    @State private var tambah = false
    @State private var pesan: PesanToast?

    var body: some View {
        let daftar = semua.filter { $0.jenis == jenis.kategori }.urutPilihan
        HalamanIsian("Kategori", kembali: { tutup() }) {
            SegmentedControl(Jenis.allCases, terpilih: $jenis)
            VStack(spacing: 0) {
                ForEach(daftar) { k in
                    if !k.terhapus {
                        Button { dibuka = k } label: {
                            HStack(spacing: Spasi.s12) {
                                Ubin(ikon: k.ikon, ukuran: .baris)
                                Text(k.nama).gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
                                Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary)
                            }
                            .padding(.vertical, Spasi.s12)
                            .overlay(alignment: .bottom) { if k !== daftar.last { Warna.pemisah.frame(height: 1) } }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.baris)
                    }
                }
            }
            .padding(.horizontal, Spasi.s12)
            .permukaan(Warna.card, elevasi: .satu)
        } aksi: {
            Button("Tambah Kategori") { tambah = true }.buttonStyle(.utama)
        }
        .toast($pesan)
        .navigationDestination(item: $dibuka) { k in FormKategori(k, jenis: k.jenis) { pesan = $0 } }
        .navigationDestination(isPresented: $tambah) { FormKategori(nil, jenis: jenis.kategori) }
    }
}

/// "Tambah Kategori" dan "Edit Kategori".
private struct FormKategori: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @State private var nama: String
    @State private var jenis: JenisKategori
    @State private var ikon: String
    @State private var galat: GalatKategori?
    @State private var dialog = false
    @State private var pilihIkon = false
    @State private var pesan: PesanToast?
    @Query private var bills: [Bills]
    @Query private var perluDicek: [PerluDicek]
    let milik: Kategori?
    /// Dipanggil setelah formnya tertutup dan Kategori-nya dihapus.
    let dihapus: (PesanToast) -> Void

    init(_ milik: Kategori?, jenis: JenisKategori, dihapus: @escaping (PesanToast) -> Void = { _ in }) {
        self.milik = milik
        self.dihapus = dihapus
        _nama = State(initialValue: milik?.nama ?? "")
        _jenis = State(initialValue: jenis)
        _ikon = State(initialValue: milik?.ikon ?? "katLainnya")
    }

    private func label(_ jenis: JenisKategori) -> String { jenis == .pengeluaran ? "Pengeluaran" : "Pemasukan" }

    var body: some View {
        HalamanIsian(milik == nil ? "Tambah Kategori" : "Edit Kategori", kembali: { tutup() }) {
            KartuBaris {
                if milik?.bawaan == true {
                    BarisIsian("Nama", nilai: nama, pemisah: true, panah: false, redup: true)
                } else {
                    BarisTeks(
                        "Nama", contoh: "Isi nama", teks: $nama, pemisah: true,
                        galat: galat == .namaKosong || galat == .namaSudahDipakai)
                }
                if milik == nil {
                    BarisPilih(
                        "Jenis", pilihan: [JenisKategori.pengeluaran, .pemasukan], nilai: $jenis, pemisah: true,
                        nama: label)
                } else {
                    BarisIsian("Jenis", nilai: label(jenis), pemisah: true, panah: false, redup: true)
                }
                barisIkon
            }
            if galat == .namaKosong || galat == .namaSudahDipakai {
                Text(galat == .namaKosong ? "Isi nama dulu." : "Nama ini sudah dipakai.")
                    .gaya(.label, Warna.bahaya)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity.animation(Gerak.pudar))
            }
        } kanan: {
            if let milik, !milik.bawaan {
                TombolIkon(ikon: "trash", label: "Hapus Kategori") { dialog = true }
            }
        } aksi: {
            Button("Simpan", action: simpan)
                .buttonStyle(.utama)
                .tunggu(nama.trimmingCharacters(in: .whitespaces).isEmpty ? "Isi Nama dulu." : nil)
        }
        .onChange(of: nama) { galat = nil }
        .onChange(of: galat) { if galat != nil { Getar.galat() } }
        .geserGalat(galat)
        .navigationDestination(isPresented: $pilihIkon) { PilihIkon(terpilih: $ikon) }
        .lapisan(dialog) { konfirmasi }
        .toast($pesan)
    }

    private var barisIkon: some View {
        Button { pilihIkon = true } label: {
            HStack(spacing: Spasi.s12) {
                Text("Ikon").gaya(.body, Warna.teksSecondary).frame(maxWidth: .infinity, alignment: .leading)
                BulatIkon(aset: ikon, dipilih: true, sisi: 36)
                Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary)
            }
            .padding(.horizontal, Spasi.s12)
            .padding(.vertical, Spasi.s6)
            .contentShape(.rect)
        }
        .buttonStyle(.baris)
        .accessibilityLabel("Ikon")
        .accessibilityValue(KelompokIkon.semua.flatMap(\.isi).first { $0.aset == ikon }?.nama ?? "")
    }

    @ViewBuilder private var konfirmasi: some View {
        if let milik {
            Dialog("Hapus \(milik.nama)?", isi: akibatHapus(milik), bahaya: true) {
                Button("Batal") { dialog = false }.buttonStyle(.kedua)
                Button("Hapus") {
                    Getar.hapus()
                    hapus(milik)
                }.buttonStyle(.utama)
            }
        }
    }

    private func akibatHapus(_ kategori: Kategori) -> String {
        // Hanya akibat yang benar-benar terjadi yang disebut.
        let pindah = [
            (kategori.transaksi.count, "Transaksi"), (bills.filter { $0.kategori === kategori }.count, "Bills"),
            (perluDicek.filter { $0.kategori === kategori }.count, "Perlu dicek"),
        ].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
        var akibat: [String] = []
        if !pindah.isEmpty {
            akibat.append(pindah.formatted(.list(type: .and).locale(Locale(identifier: "id_ID"))) + " pindah ke Lainnya")
        }
        if kategori.budget != nil { akibat.append("Budget \(kategori.nama) terhapus") }
        return akibat.isEmpty ? "Kategori ini belum dipakai." : akibat.joined(separator: " dan ") + "."
    }

    private func hapus(_ kategori: Kategori) {
        dialog = false
        // Ditutup dulu, supaya layar ini tidak membaca Kategori yang sudah dihapus.
        tutup()
        let context = context
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            do {
                try KelolaKategori.hapus(kategori, context)
                dihapus(PesanToast("Kategori dihapus", nada: .info))
            } catch {
                dihapus(PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya))
            }
        }
    }

    private func simpan() {
        do {
            if let milik {
                try KelolaKategori.ubah(milik, nama: nama, ikon: ikon, context)
            } else {
                _ = try KelolaKategori.buat(nama: nama, jenis: jenis, ikon: ikon, context)
            }
            tutup()
        } catch let error as GalatKategori {
            galat = error
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}
