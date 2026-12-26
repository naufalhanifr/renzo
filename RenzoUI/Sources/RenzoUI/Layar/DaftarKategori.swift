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
        let daftar = semua.filter { $0.jenis == jenis.kategori && $0.induk == nil && !$0.dihapus }.urutPilihan
        HalamanIsian("Kategori", kembali: { tutup() }) {
            SegmentedControl(Jenis.allCases, terpilih: $jenis)
            VStack(spacing: 0) {
                ForEach(daftar) { k in
                    if !k.terhapus {
                        BarisDaftarKategori(
                            kategori: k, keterangan: k.subAktif.map(\.nama).joined(separator: ", "),
                            pemisah: k !== daftar.last
                        ) { dibuka = k }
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

private struct BarisDaftarKategori: View {
    let kategori: Kategori
    var keterangan = ""
    let pemisah: Bool
    let buka: () -> Void

    var body: some View {
        Button(action: buka) {
            HStack(spacing: Spasi.s12) {
                Ubin(ikon: kategori.ikon, ukuran: .baris).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(kategori.nama).gaya(.body).kataUtuh(kategori.nama)
                    if !keterangan.isEmpty {
                        Text(keterangan).gaya(.label, Warna.teksSecondary).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary)
            }
            .padding(.vertical, Spasi.s12)
            .overlay(alignment: .bottom) { if pemisah { Warna.pemisah.frame(height: 1) } }
            .contentShape(.rect)
        }
        .buttonStyle(.baris)
    }
}

private struct BarisIkon: View {
    let ikon: String
    let buka: () -> Void

    var body: some View {
        Button(action: buka) {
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
}

private func teksGalat(_ galat: GalatKategori) -> String? {
    switch galat {
    case .namaKosong: "Isi nama dulu."
    case .namaSudahDipakai: "Nama ini sudah dipakai."
    default: nil
    }
}

private func teksTerpakai(_ nama: String, _ jumlah: Int) -> String {
    "\(nama) masih dipakai \(jumlah) transaksi, jadi belum bisa dihapus."
}

/// "Tambah Kategori" dan "Edit Kategori".
private struct FormKategori: View {
    @Environment(\.modelContext) private var context
    @Environment(\.billsBerubah) private var billsBerubah
    @Environment(\.dismiss) private var tutup
    @State private var nama: String
    @State private var jenis: JenisKategori
    @State private var ikon: String
    @State private var galat: GalatKategori?
    @State private var dialog = false
    @State private var pilihIkon = false
    @State private var pesan: PesanToast?
    @State private var subBaru = ["Lainnya"]
    @State private var subDibuka: Kategori?
    @State private var tambahSub = false
    @Query private var bills: [Bills]
    @Query private var perluDicek: [PerluDicek]
    /// Dibaca lewat query supaya daftar sub digambar ulang sesudah ditambah, dipindah, atau dihapus.
    @Query private var semua: [Kategori]
    let milik: Kategori?
    /// Dipanggil setelah formnya tertutup dan Kategori-nya dihapus.
    let dihapus: @MainActor (PesanToast?) -> Void

    init(_ milik: Kategori?, jenis: JenisKategori, dihapus: @escaping @MainActor (PesanToast?) -> Void = { _ in }) {
        self.milik = milik
        self.dihapus = dihapus
        _nama = State(initialValue: milik?.nama ?? "")
        _jenis = State(initialValue: jenis)
        _ikon = State(initialValue: milik?.ikon ?? "katLainnya")
    }

    private func label(_ jenis: JenisKategori) -> String { jenis == .pengeluaran ? "Pengeluaran" : "Pemasukan" }

    var body: some View {
        HalamanIsian(milik == nil ? "Tambah Kategori" : "Edit Kategori", kembali: { tutup() }) {
            JudulBagian("Kategori")
            KartuBaris {
                if milik?.bawaan == true {
                    BarisIsian("Nama", nilai: nama, pemisah: true, panah: false, redup: true)
                } else {
                    BarisTeks("Nama", contoh: "Isi nama", teks: $nama, pemisah: true, galat: galat != nil && !subKembar)
                }
                if milik == nil {
                    BarisPilih(
                        "Jenis", pilihan: [JenisKategori.pengeluaran, .pemasukan], nilai: $jenis, pemisah: true,
                        nama: label)
                } else {
                    BarisIsian("Jenis", nilai: label(jenis), pemisah: true, panah: false, redup: true)
                }
                BarisIkon(ikon: ikon) { pilihIkon = true }
            }
            // Core hanya bisa menolak nama: baris sub yang kosong dibuang sebelum disimpan.
            if !subKembar { teksDitolak }
            if milik == nil {
                JudulBagian("Sub Kategori")
                KartuBaris {
                    ForEach(subBaru.indices, id: \.self) { i in
                        BarisTeks(
                            "Nama", contoh: "Isi nama", teks: $subBaru[i], pemisah: i < subBaru.count - 1,
                            suara: "Nama Sub Kategori")
                    }
                }
                if subKembar { teksDitolak }
                Button("Tambah Sub") { subBaru.append("") }.buttonStyle(.kedua)
            }
            if let milik, !milik.terhapus { daftarSub(milik) }
        } kanan: {
            if let milik, !milik.bawaan {
                TombolIkon(ikon: "trash", label: "Hapus Kategori") { mintaHapus(milik) }
            }
        } aksi: {
            Button("Simpan", action: simpan)
                .buttonStyle(.utama)
                .tunggu(kurang)
        }
        .onChange(of: nama) { galat = nil }
        .onChange(of: subBaru) { galat = nil }
        .onChange(of: galat) { if galat != nil { Getar.galat() } }
        .geserGalat(galat)
        .navigationDestination(isPresented: $pilihIkon) { PilihIkon(terpilih: $ikon) }
        .navigationDestination(item: $subDibuka) { k in FormSub(k, di: k.utama) { pesan = $0 } }
        .navigationDestination(isPresented: $tambahSub) { if let milik { FormSub(nil, di: milik) } }
        .lapisan(dialog) { konfirmasi }
        .toast($pesan)
    }

    private var kurang: String? {
        if nama.trimmingCharacters(in: .whitespaces).isEmpty { return "Isi Nama dulu." }
        return milik == nil && subTerisi.isEmpty ? "Isi nama Sub Kategori dulu." : nil
    }

    private var subTerisi: [String] { subBaru.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
    /// Pesan "sudah dipakai" ditaruh di dekat daftar sub bila yang kembar ada di sana.
    private var subKembar: Bool { Set(subTerisi.map { $0.lowercased() }).count < subTerisi.count }

    @ViewBuilder private var teksDitolak: some View {
        if let teks = galat.flatMap(teksGalat) {
            Text(teks).gaya(.label, Warna.bahaya)
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity.animation(Gerak.pudar))
        }
    }

    private func mintaHapus(_ kategori: Kategori) {
        let jumlah = ([kategori] + kategori.sub).reduce(0) { $0 + $1.transaksi.count }
        if jumlah > 0 { pesan = PesanToast(teksTerpakai(kategori.nama, jumlah), nada: .bahaya) } else { dialog = true }
    }

    @ViewBuilder private func daftarSub(_ milik: Kategori) -> some View {
        let sub = semua.filter { $0.induk === milik && !$0.dihapus }.urutPilihan
        JudulBagian("Sub Kategori")
        if !sub.isEmpty {
            VStack(spacing: 0) {
                ForEach(sub) { k in
                    BarisDaftarKategori(kategori: k, pemisah: k !== sub.last) { subDibuka = k }
                }
            }
            .padding(.horizontal, Spasi.s12)
            .permukaan(Warna.card, elevasi: .satu)
        }
        Button("Tambah Sub") { tambahSub = true }.buttonStyle(.kedua)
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
        let sub = kategori.subAktif
        let semuanya = [kategori] + sub
        var akibat: [String] = []
        if !sub.isEmpty { akibat.append("Sub-nya ikut terhapus.") }
        let budgetSub = sub.contains { $0.budget != nil }
        if kategori.budget != nil {
            akibat.append("Budget \(kategori.nama)\(budgetSub ? " dan sub-nya" : "") terhapus.")
        } else if budgetSub {
            akibat.append("Budget sub-nya terhapus.")
        }
        akibat += akibatPindah(semuanya, bills, perluDicek, context)
        return akibat.isEmpty ? "Kategori ini belum dipakai." : akibat.joined(separator: " ")
    }

    private func hapus(_ kategori: Kategori) {
        dialog = false
        // Ditutup dulu, supaya layar ini tidak membaca Kategori yang sudah dihapus.
        tutup()
        let nama = kategori.nama
        let context = context
        let billsBerubah = billsBerubah
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            do {
                try KelolaKategori.hapus(kategori, context)
                dihapus(toastHapus("Kategori dihapus", context, tampil: dihapus, sesudah: billsBerubah))
            } catch let galat as GalatKategoriTerpakai {
                // Transaksinya masuk sesudah dialog dibuka.
                dihapus(PesanToast(teksTerpakai(nama, galat.jumlah), nada: .bahaya))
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
                _ = try KelolaKategori.buat(nama: nama, jenis: jenis, ikon: ikon, sub: subTerisi, context)
            }
            tutup()
        } catch let error as GalatKategori {
            galat = error
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}

@MainActor private func akibatPindah(
    _ dibuang: [Kategori], _ bills: [Bills], _ perluDicek: [PerluDicek], _ context: ModelContext
) -> [String] {
    var akibat: [String] = []
    let jumlah = bills.filter { b in dibuang.contains { b.kategori === $0 } }.count
    if jumlah > 0, let jenis = dibuang.first?.jenis,
        let tujuan = (try? KelolaKategori.penampung(jenis, context)) ?? nil
    {
        akibat.append("\(jumlah) \(jenis == .pemasukan ? "jadwal Pemasukan" : "Bills") pindah ke \(tujuan.jalur).")
    }
    let dicek = Pencatat.tampil(perluDicek).filter { p in dibuang.contains { p.kategori === $0 } }.count
    if dicek > 0 { akibat.append("\(dicek) Perlu Dicek perlu dipilih Kategorinya lagi.") }
    return akibat
}

/// "Tambah Sub" dan "Edit Sub".
private struct FormSub: View {
    @Environment(\.modelContext) private var context
    @Environment(\.billsBerubah) private var billsBerubah
    @Environment(\.dismiss) private var tutup
    @State private var nama: String
    @State private var ikon: String
    @State private var galat: GalatKategori?
    @State private var dialog = false
    @State private var pilihIkon = false
    @State private var pesan: PesanToast?
    @Query private var bills: [Bills]
    @Query private var perluDicek: [PerluDicek]
    let milik: Kategori?
    let induk: Kategori
    let dihapus: @MainActor (PesanToast?) -> Void

    init(_ milik: Kategori?, di induk: Kategori, dihapus: @escaping @MainActor (PesanToast?) -> Void = { _ in }) {
        self.milik = milik
        self.dihapus = dihapus
        self.induk = induk
        _nama = State(initialValue: milik?.nama ?? "")
        _ikon = State(initialValue: milik?.ikon ?? induk.ikon)
    }

    private var satuSatunya: Bool { milik?.induk.map { $0.subAktif.count <= 1 } ?? false }
    private var bisaDiubah: Bool { milik?.bawaan != true }

    var body: some View {
        HalamanIsian(milik == nil ? "Tambah Sub" : "Edit Sub", kembali: { tutup() }) {
            KartuBaris {
                if bisaDiubah {
                    BarisTeks("Nama", contoh: "Isi nama", teks: $nama, pemisah: true, galat: galat != nil)
                } else {
                    BarisIsian("Nama", nilai: nama, pemisah: true, panah: false, redup: true)
                }
                BarisIkon(ikon: ikon) { pilihIkon = true }
            }
            if let teks = galat.flatMap(teksGalat) {
                Text(teks).gaya(.label, Warna.bahaya)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity.animation(Gerak.pudar))
            }
            if satuSatunya, let asal = milik?.induk {
                Text("Ini satu-satunya sub di \(asal.nama), jadi tidak bisa dihapus. Tambah sub lain dulu.")
                    .gaya(.label, Warna.teksSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } kanan: {
            if milik != nil, bisaDiubah, !satuSatunya {
                TombolIkon(ikon: "trash", label: "Hapus Sub Kategori") { mintaHapus() }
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

    private func mintaHapus() {
        guard let milik else { return }
        if milik.transaksi.isEmpty { dialog = true } else {
            pesan = PesanToast(teksTerpakai(milik.nama, milik.transaksi.count), nada: .bahaya)
        }
    }

    private func akibatHapus(_ sub: Kategori) -> String {
        var akibat: [String] = []
        if sub.budget != nil { akibat.append("Budget \(sub.nama) terhapus.") }
        akibat += akibatPindah([sub], bills, perluDicek, context)
        return akibat.isEmpty ? "Sub Kategori ini belum dipakai." : akibat.joined(separator: " ")
    }

    private func hapus(_ sub: Kategori) {
        dialog = false
        // Ditutup dulu, supaya layar ini tidak membaca sub yang sudah dihapus.
        tutup()
        let nama = sub.nama
        let context = context
        let billsBerubah = billsBerubah
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            do {
                try KelolaKategori.hapus(sub, context)
                dihapus(toastHapus("Sub Kategori dihapus", context, tampil: dihapus, sesudah: billsBerubah))
            } catch let galat as GalatKategoriTerpakai {
                dihapus(PesanToast(teksTerpakai(nama, galat.jumlah), nada: .bahaya))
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
                _ = try KelolaKategori.buatSub(nama: nama, di: induk, ikon: ikon, context)
            }
            tutup()
        } catch let error as GalatKategori {
            galat = error
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}
