import Foundation
import RenzoCore
import SwiftData
import Testing

@MainActor struct KelolaM2Tests {
    let context: ModelContext

    init() throws {
        context = ModelContext(try wadahUji())
        try RenzoStore.isiAwal(context)
    }

    func kategori(_ nama: String) throws -> Kategori {
        try #require(try context.fetch(FetchDescriptor<Kategori>()).first { $0.nama == nama && $0.jenis == .pengeluaran && $0.induk == nil })
    }

    func catat(_ pocket: Pocket, _ kategori: Kategori?, _ nominal: Int = 10_000) -> Transaksi {
        let t = Transaksi(
            jenis: .pengeluaran, nominal: nominal, judul: "Bayar", tanggal: tgl(2026, 12, 19), pocket: pocket,
            kategori: kategori)
        context.insert(t)
        return t
    }

    @Test func ubahPocketMemvalidasiTanpaMenghitungDiriSendiri() throws {
        let gopay = try KelolaPocket.buat(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, aplikasi: ["GoPay"], context)
        _ = try KelolaPocket.buat(nama: "OVO", jenis: .ewallet, saldoAwal: 0, context)
        try KelolaPocket.ubah(gopay, nama: "gopay", jenis: .ewallet, saldoAwal: 5_000, aplikasi: ["Gojek"], context)
        #expect(gopay.nama == "gopay" && gopay.saldoAwal == 5_000 && gopay.aplikasi.map(\.namaApp) == ["Gojek"])
        #expect(throws: GalatPocket.namaSudahDipakai) {
            try KelolaPocket.ubah(gopay, nama: "OVO", jenis: .ewallet, saldoAwal: 0, aplikasi: [], context)
        }
    }

    /// PRD §2 Hapus Pocket (keputusan pemilik 2026-12-31): yang ber-Transaksi ditandai Dihapus, Transaksinya tetap.
    @Test func sembunyikanMelepasAppDanHapusSelaluBisa() throws {
        let gopay = try KelolaPocket.buat(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, aplikasi: ["GoPay"], context)
        let t = catat(gopay, nil)
        try context.save()
        try KelolaPocket.sembunyikan(gopay, context)
        #expect(gopay.disembunyikan && gopay.aplikasi.isEmpty)
        #expect(try KelolaPocket.hapus(gopay, context))
        #expect(gopay.dihapus && gopay.disembunyikan && t.pocket === gopay)
        try KelolaPocket.tampilkan(gopay, context)
        #expect(gopay.disembunyikan)

        // Nama boleh dipakai Pocket baru, selalu Pocket terpisah. CSV menandai yang lama.
        let baru = try KelolaPocket.buat(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, context)
        #expect(baru !== gopay && !baru.dihapus)
        #expect(String(decoding: try Cadangan.csv(context), as: UTF8.self).contains("\"GoPay (Dihapus)\""))

        // Transaksi lamanya tetap bisa diubah tanpa mengganti Pocket.
        t.judul = "Ubah"
        try context.save()

        // Cadangan membawa tandanya, dengan versi 7 supaya app lama menolaknya.
        let data = try Cadangan.ekspor(context)
        #expect(try (JSONSerialization.jsonObject(with: data) as? [String: Any])?["versi"] as? Int == 7)
        try Cadangan.impor(data, context)
        let pulih = try context.fetch(FetchDescriptor<Pocket>()).filter { $0.nama == "GoPay" }
        #expect(pulih.count == 2 && pulih.filter(\.dihapus).count == 1 && pulih.allSatisfy { $0.disembunyikan == $0.dihapus })

        let kosong = try KelolaPocket.buat(nama: "Jago", jenis: .bank, saldoAwal: 0, context)
        #expect(try KelolaPocket.hapus(kosong, context))
        #expect(try !context.fetch(FetchDescriptor<Pocket>()).contains { $0.nama == "Jago" })
    }

    @Test(arguments: [70_000, 130_000, -5_000])
    func sesuaikanSaldo(sebenarnya: Int) throws {
        let p = try KelolaPocket.buat(nama: "Tunai", jenis: .tunai, saldoAwal: 100_000, context)
        _ = try KelolaPocket.sesuaikanSaldo(p, menjadi: sebenarnya, context)
        #expect(Hitung.saldo(p) == sebenarnya)
        #expect(try KelolaPocket.sesuaikanSaldo(p, menjadi: sebenarnya, context) == nil)
    }

    @Test func kategoriBaruSebelumLainnyaDanNamaUnikPerJenis() throws {
        let buku = try KelolaKategori.buat(nama: "Buku", jenis: .pengeluaran, ikon: "katLainnya", context)
        #expect(try buku.urutan < kategori("Lainnya").urutan)
        #expect(throws: GalatKategori.namaSudahDipakai) {
            try KelolaKategori.buat(nama: "buku", jenis: .pengeluaran, ikon: "katLainnya", context)
        }
        _ = try KelolaKategori.buat(nama: "Buku", jenis: .pemasukan, ikon: "katGaji", context)
        #expect(throws: GalatKategori.bawaan) {
            try KelolaKategori.ubah(kategori("Lainnya"), nama: "Lain", ikon: "katLainnya", context)
        }
    }
}
