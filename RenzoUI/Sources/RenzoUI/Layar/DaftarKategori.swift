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
    @Query(sort: \Kategori.urutan) private var semua: [Kategori]
    @State private var jenis = Jenis.pengeluaran
    @State private var dibuka: Kategori?
    @State private var tambah = false

    var body: some View {
        let daftar = semua.filter { $0.jenis == jenis.kategori }
        HalamanIsian("Kategori", kembali: { tutup() }) {
            SegmentedControl(Jenis.allCases, terpilih: $jenis)
            VStack(spacing: 0) {
                ForEach(daftar) { k in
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
            .padding(.horizontal, Spasi.s12)
            .permukaan(Warna.card, elevasi: .satu)
        } aksi: {
            Button("Tambah Kategori") { tambah = true }.buttonStyle(.utama)
        }
        .navigationDestination(item: $dibuka) { FormKategori($0, jenis: $0.jenis) }
        .navigationDestination(isPresented: $tambah) { FormKategori(nil, jenis: jenis.kategori) }
    }
}

/// "Tambah Kategori" dan "Edit Kategori".
private struct FormKategori: View {
    private static let ikonPilihan = [
        ("katBelanja", "Belanja"), ("katMakan", "Makan"), ("katTransport", "Transport"), ("katTagihan", "Tagihan"),
        ("katKopi", "Kopi"), ("katKesehatan", "Kesehatan"), ("katHiburan", "Hiburan"), ("katLainnya", "Lainnya"),
    ]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @State private var nama: String
    @State private var jenis: JenisKategori
    @State private var ikon: String
    @State private var galat: GalatKategori?
    @State private var dialog = false
    @State private var pesan: PesanToast?
    @Query private var bills: [Bills]
    @Query private var perluDicek: [PerluDicek]
    let milik: Kategori?

    init(_ milik: Kategori?, jenis: JenisKategori) {
        self.milik = milik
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
                    BarisPilih("Jenis", pilihan: [JenisKategori.pengeluaran, .pemasukan], nilai: $jenis, nama: label)
                } else {
                    BarisIsian("Jenis", nilai: label(jenis), panah: false, redup: true)
                }
            }
            if galat == .namaKosong || galat == .namaSudahDipakai {
                Text(galat == .namaKosong ? "Isi nama dulu." : "Nama ini sudah dipakai.")
                    .gaya(.label, Warna.bahaya)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity.animation(Gerak.pudar))
            }
            Text("Ikon").gaya(.body, Warna.teksSecondary).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                ForEach(Self.ikonPilihan, id: \.0) { aset, nama in
                    let dipilih = ikon == aset
                    Button { ikon = aset } label: {
                        Image(ikon: aset)
                            .foregroundStyle(dipilih ? Warna.teksOnPrimary : Warna.ikonPrimary)
                            .frame(width: 36, height: 36)
                            .background(dipilih ? Warna.aksi : Warna.card, in: .circle)
                            .overlay { Circle().strokeBorder(Warna.garisSubtle) }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.baris)
                    .accessibilityLabel("Ikon \(nama)")
                    .accessibilityAddTraits(dipilih ? .isSelected : [])
                }
            }
            .animation(Gerak.pudar, value: ikon)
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
        .lapisan(dialog) { konfirmasi }
        .toast($pesan)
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
            try? KelolaKategori.hapus(kategori, context)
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
