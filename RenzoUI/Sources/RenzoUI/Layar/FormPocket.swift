import RenzoCore
import SwiftData
import SwiftUI

/// Isian Pocket baru, dipakai "Tambah Pocket" dan pembukaan.
struct IsianPocket {
    var jenis = JenisPocket.bank
    var nama = ""
    var saldoAwal: Int?
    var aplikasi: Set<String> = []
    var galat: GalatPocket?

    var lengkap: Bool { !nama.trimmingCharacters(in: .whitespaces).isEmpty }

    var keteranganAplikasi: String { aplikasi.isEmpty ? "Pilih app" : "\(aplikasi.count) terhubung" }

    var pesanGalat: String? {
        // Pilihan app tetap diingat; dijelaskan sebelum disimpan bahwa Tunai tidak memakainya.
        switch jenis == .tunai && !aplikasi.isEmpty ? .tunaiTanpaAplikasi : galat {
        case nil: nil
        case .namaKosong: "Isi nama dulu."
        case .namaSudahDipakai: "Nama ini sudah dipakai."
        case .saldoAwalNegatif: "Saldo awal tidak boleh minus."
        // Sisanya hanya Tunai: satu app sekarang boleh di banyak Pocket.
        case .some: "Pocket Tunai tidak bisa disambungkan ke app."
        }
    }

    /// Mengembalikan `true` bila tersimpan.
    mutating func simpan(_ context: ModelContext) -> Bool {
        do {
            try KelolaPocket.buat(
                nama: nama, jenis: jenis, saldoAwal: saldoAwal ?? 0,
                aplikasi: jenis == .tunai ? [] : aplikasi, context)
            return true
        } catch {
            galat = error as? GalatPocket
            return false
        }
    }
}

extension IsianPocket {
    /// Mengembalikan `true` bila tersimpan.
    mutating func ubah(_ pocket: Pocket, _ context: ModelContext) -> Bool {
        do {
            try KelolaPocket.ubah(
                pocket, nama: nama, jenis: jenis, saldoAwal: pocket.saldoAwal,
                aplikasi: jenis == .tunai ? [] : aplikasi, context)
            return true
        } catch {
            galat = error as? GalatPocket
            return false
        }
    }
}

extension JenisPocket {
    var label: String {
        switch self {
        case .tunai: "Tunai"
        case .bank: "Bank"
        case .ewallet: "E-wallet"
        }
    }
}

/// Baris Nama, Saldo awal, dan Aplikasi notifikasi.
struct BarisPocketBaru: View {
    @Binding var isian: IsianPocket
    /// Saldo awal hanya diisi sekali, saat Pocket dibuat.
    var tanpaSaldo = false
    let pilihApp: () -> Void

    var body: some View {
        BarisTeks(
            "Nama", contoh: "Isi nama", teks: $isian.nama, pemisah: true,
            galat: isian.galat == .namaKosong || isian.galat == .namaSudahDipakai)
        if !tanpaSaldo {
            BarisNominal("Saldo Awal", nilai: $isian.saldoAwal, pemisah: isian.jenis != .tunai)
        }
        if isian.jenis != .tunai {
            Button(action: pilihApp) { BarisIsian("Aplikasi Notifikasi", nilai: isian.keteranganAplikasi, kosong: isian.aplikasi.isEmpty) }
                .buttonStyle(.baris)
        }
    }
}

struct TambahPocket: View {
    private enum Pilihan: String, CaseIterable {
        case tunai = "Tunai", bank = "Bank", ewallet = "E-wallet"
        var jenis: JenisPocket { self == .tunai ? .tunai : self == .bank ? .bank : .ewallet }
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @State private var isian: IsianPocket
    @State private var pilihApp = false
    let tersimpan: () -> Void

    /// Diisi untuk "Edit Pocket".
    var milik: Pocket?

    init(aplikasiAwal: Set<String> = [], tersimpan: @escaping () -> Void = {}) {
        let ewallet = !aplikasiAwal.isDisjoint(with: AplikasiDidukung.daftar(.ewallet))
        _isian = State(initialValue: IsianPocket(jenis: ewallet ? .ewallet : .bank, aplikasi: aplikasiAwal))
        self.tersimpan = tersimpan
    }

    init(ubah pocket: Pocket, tersimpan: @escaping () -> Void) {
        milik = pocket
        _isian = State(
            initialValue: IsianPocket(
                jenis: pocket.jenis, nama: pocket.nama, saldoAwal: pocket.saldoAwal,
                aplikasi: Set(pocket.aplikasi.map(\.app))))
        self.tersimpan = tersimpan
    }

    var body: some View {
        HalamanIsian(milik == nil ? "Tambah Pocket" : "Edit Pocket", kembali: { tutup() }) {
            if milik == nil {
                Text("Pocket adalah tempat kamu menyimpan uang. Saldo awal diisi sekali, setelah itu dihitung dari transaksi.")
                    .gaya(.body, Warna.teksSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            SegmentedControl(
                Pilihan.allCases,
                terpilih: Binding(
                    get: { Pilihan.allCases.first { $0.jenis == isian.jenis }! },
                    set: { isian.jenis = $0.jenis }))
            KartuBaris { BarisPocketBaru(isian: $isian, tanpaSaldo: milik != nil) { pilihApp = true } }
            if let pesan = isian.pesanGalat {
                Text(pesan).gaya(.label, Warna.bahaya).frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity.animation(Gerak.pudar))
            }
        } aksi: {
            Button("Simpan") {
                if milik.map({ isian.ubah($0, context) }) ?? isian.simpan(context) {
                    tersimpan()
                    tutup()
                }
            }
            .buttonStyle(.utama)
            .tunggu(isian.lengkap ? nil : "Isi Nama dulu.")
        }
        .onChange(of: isian.nama) { isian.galat = nil }
        .onChange(of: isian.galat) { if isian.galat != nil { Getar.galat() } }
        .geserGalat(isian.galat)
        .navigationDestination(isPresented: $pilihApp) {
            PilihAplikasi(awal: isian.aplikasi, milik: milik) { isian.aplikasi = $0 }
        }
    }
}
