import Foundation
import RenzoCore
import SwiftData
import Testing

@MainActor struct KelolaM2Tests {
    let context: ModelContext

    init() throws {
        context = ModelContext(try RenzoStore.container(inMemory: true))
        try RenzoStore.isiAwal(context)
    }

    func kategori(_ nama: String) throws -> Kategori {
        try #require(try context.fetch(FetchDescriptor<Kategori>()).first { $0.nama == nama && $0.jenis == .pengeluaran })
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

    @Test func sembunyikanMelepasAppDanHapusHanyaTanpaTransaksi() throws {
        let gopay = try KelolaPocket.buat(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, aplikasi: ["GoPay"], context)
        _ = catat(gopay, nil)
        try context.save()
        try KelolaPocket.sembunyikan(gopay, context)
        #expect(gopay.disembunyikan && gopay.aplikasi.isEmpty)
        #expect(try !KelolaPocket.hapus(gopay, context))
        let kosong = try KelolaPocket.buat(nama: "Jago", jenis: .bank, saldoAwal: 0, context)
        #expect(try KelolaPocket.hapus(kosong, context))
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

    @Test func hapusKategoriMemindahkanIsiKeLainnya() throws {
        let p = try KelolaPocket.buat(nama: "Tunai", jenis: .tunai, saldoAwal: 0, context)
        let makan = try kategori("Makan")
        let t = catat(p, makan)
        context.insert(Budget(kategori: makan, nominal: 500_000))
        try context.save()
        try KelolaKategori.hapus(makan, context)
        #expect(t.kategori?.nama == "Lainnya")
        #expect(try context.fetch(FetchDescriptor<Budget>()).isEmpty)
    }
}
