import Foundation
import RenzoCore
import SwiftData
import Testing

@MainActor struct KategoriTests {
    let context: ModelContext
    let pocket: Pocket
    let periode = Periode(tanggalMulai: 1, memuat: tgl(2026, 12, 19))

    init() throws {
        context = ModelContext(try wadahUji())
        try RenzoStore.isiAwal(context)
        pocket = try KelolaPocket.buat(nama: "Tunai", jenis: .tunai, saldoAwal: 0, context)
    }

    func kategori(_ nama: String, _ jenis: JenisKategori = .pengeluaran) throws -> Kategori {
        try #require(try context.fetch(FetchDescriptor<Kategori>()).first { $0.nama == nama && $0.jenis == jenis })
    }

    func catat(_ kategori: Kategori, _ nominal: Int) throws -> Transaksi {
        let t = Transaksi(
            jenis: .pengeluaran, nominal: nominal, judul: "Bayar", tanggal: tgl(2026, 12, 19), pocket: pocket,
            kategori: kategori)
        context.insert(t)
        try context.save()
        return t
    }

    func budget(_ kategori: Kategori, _ nominal: Int) throws -> Budget {
        let b = Budget(kategori: kategori, nominal: nominal)
        context.insert(b)
        try context.save()
        return b
    }

    @Test func subUnikPerKategoriDanNamaTampil() throws {
        let hobi = try KelolaKategori.buat(nama: "Hobi", jenis: .pengeluaran, ikon: "katLainnya", context)
        let lain = try #require(hobi.subAktif.first)
        #expect(lain.namaTampil == "Hobi" && lain.jalur == "Hobi › Lainnya" && !hobi.bisaDipilih && lain.bisaDipilih)
        let buku = try KelolaKategori.buatSub(nama: "Buku", di: hobi, ikon: "katLainnya", context)
        #expect(hobi.subAktif.map(\.nama) == ["Lainnya", "Buku"])
        #expect(buku.namaTampil == "Buku")
        #expect(throws: GalatKategori.namaSudahDipakai) {
            try KelolaKategori.buatSub(nama: "buku", di: hobi, ikon: "katLainnya", context)
        }
        #expect(throws: GalatKategori.tujuanTidakSah) {
            try KelolaKategori.buatSub(nama: "Novel", di: buku, ikon: "katLainnya", context)
        }
        // Nama yang sama di Kategori lain boleh.
        _ = try KelolaKategori.buatSub(nama: "Buku", di: kategori("Makan"), ikon: "katLainnya", context)
    }

    @Test func ubahSekaligusPindah() throws {
        let asal = try kategori("Makan")
        let tujuan = try KelolaKategori.buat(nama: "Uji Tujuan", jenis: .pengeluaran, ikon: "katLainnya", context)
        let sub = try KelolaKategori.buatSub(nama: "Uji A", di: asal, ikon: "katLainnya", context)
        _ = try KelolaKategori.buatSub(nama: "Uji B", di: asal, ikon: "katLainnya", context)
        _ = try KelolaKategori.buatSub(nama: "Uji C", di: tujuan, ikon: "katLainnya", context)
        // Ditolak karena nama di tujuan: nama, ikon, dan Kategori tetap.
        #expect(throws: GalatKategori.namaSudahDipakai) {
            try KelolaKategori.ubah(sub, nama: "Uji C", ikon: "katKopi", ke: tujuan, context)
        }
        #expect(sub.nama == "Uji A" && sub.ikon == "katLainnya" && sub.induk === asal)
        // Bentrok hanya di asal: boleh, karena ikut pindah.
        try KelolaKategori.ubah(sub, nama: "Uji B", ikon: "katKopi", ke: tujuan, context)
        #expect(sub.nama == "Uji B" && sub.ikon == "katKopi" && sub.induk === tujuan)
        // Sub terakhir: ditolak utuh.
        let akhir = try KelolaKategori.buat(nama: "Uji Satu", jenis: .pengeluaran, ikon: "katLainnya", context)
        let satu = try #require(akhir.subAktif.first)
        #expect(throws: GalatKategori.subTerakhir) {
            try KelolaKategori.ubah(satu, nama: "Uji Lain", ikon: "katKopi", ke: tujuan, context)
        }
        #expect(satu.nama == "Lainnya" && satu.induk === akhir)
    }

    @Test func pindahSub() throws {
        let hobi = try KelolaKategori.buat(
            nama: "Hobi", jenis: .pengeluaran, ikon: "katLainnya", subPertama: "Buku", context)
        let buku = try #require(hobi.subAktif.first)
        let makan = try kategori("Makan")
        #expect(throws: GalatKategori.subTerakhir) { try KelolaKategori.pindah(buku, ke: makan, context) }
        #expect(throws: GalatKategori.subTerakhir) { try KelolaKategori.hapus(buku, context) }
        let game = try KelolaKategori.buatSub(nama: "Game", di: hobi, ikon: "katLainnya", context)
        #expect(throws: GalatKategori.tujuanTidakSah) {
            try KelolaKategori.pindah(game, ke: kategori("Gaji", .pemasukan), context)
        }
        _ = try KelolaKategori.buatSub(nama: "Game", di: makan, ikon: "katLainnya", context)
        #expect(throws: GalatKategori.namaSudahDipakai) { try KelolaKategori.pindah(game, ke: makan, context) }
        try KelolaKategori.pindah(buku, ke: makan, context)
        #expect(buku.induk === makan && buku.jalur == "Makan › Buku")
    }

    @Test func hapusMenyimpanTransaksiDanMemindahkanBills() throws {
        let hobi = try KelolaKategori.buat(
            nama: "Hobi", jenis: .pengeluaran, ikon: "katLainnya", subPertama: "Buku", context)
        let buku = try #require(hobi.subAktif.first)
        let t = try catat(buku, 20_000)
        _ = try budget(hobi, 100_000)
        _ = try budget(buku, 50_000)
        let bills = Bills(
            jenis: .subs, nama: "Majalah", nominal: 30_000, jatuhTempoPertama: tgl(2026, 12, 1), pocket: pocket,
            kategori: buku)
        context.insert(bills)
        try context.save()
        context.delete(t)
        try context.save()
        try KelolaKategori.hapus(hobi, context)
        #expect(buku.dihapus && hobi.dihapus)
        #expect(bills.kategori?.nama == "Lainnya")
        #expect(try context.fetch(FetchDescriptor<Budget>()).isEmpty)
        #expect(!DaftarPilihan.kategori([hobi, buku], terpilih: nil).isi.contains { _ in true })

        let lagi = try KelolaKategori.buat(
            nama: "hobi", jenis: .pengeluaran, ikon: "katLainnya", subPertama: "Game", context)
        #expect(lagi === hobi && !hobi.dihapus && hobi.subAktif.map(\.nama) == ["Game"] && buku.dihapus)
        #expect(try KelolaKategori.buatSub(nama: "Buku", di: hobi, ikon: "katLainnya", context) === buku)
        #expect(!buku.dihapus)
    }

    @Test func hapusDitolakSelagiAdaTransaksi() throws {
        let hobi = try KelolaKategori.buat(
            nama: "Hobi", jenis: .pengeluaran, ikon: "katLainnya", subPertama: "Buku", context)
        let buku = try #require(hobi.subAktif.first)
        let game = try KelolaKategori.buatSub(nama: "Game", di: hobi, ikon: "katLainnya", context)
        let t = [try catat(buku, 1_000), try catat(buku, 2_000), try catat(game, 3_000)]
        let b = try budget(hobi, 100_000)
        #expect(throws: GalatKategoriTerpakai(jumlah: 3)) { try KelolaKategori.hapus(hobi, context) }
        #expect(throws: GalatKategoriTerpakai(jumlah: 2)) { try KelolaKategori.hapus(buku, context) }
        #expect(!hobi.dihapus && !buku.dihapus && !game.dihapus && hobi.budget === b && !context.hasChanges)
        context.delete(t[2])
        try context.save()
        try KelolaKategori.hapus(game, context)
        #expect(game.dihapus && !hobi.dihapus)
    }

    /// Sub yang dihapus sebelum 0.2.1 masih bisa memegang Transaksi.
    @Test func transaksiDiSubTerhapusIkutDihitung() throws {
        let hobi = try KelolaKategori.buat(nama: "Hobi", jenis: .pengeluaran, ikon: "katLainnya", context)
        let buku = try KelolaKategori.buatSub(nama: "Buku", di: hobi, ikon: "katLainnya", context)
        _ = try catat(buku, 1_000)
        buku.dihapus = true
        try context.save()
        #expect(throws: GalatKategoriTerpakai(jumlah: 1)) { try KelolaKategori.hapus(hobi, context) }
    }

    @Test func buatDenganBeberapaSubSekaliSimpan() throws {
        let hobi = try KelolaKategori.buat(
            nama: "Hobi", jenis: .pengeluaran, ikon: "katLainnya", sub: ["Buku", " Game ", "Lainnya"], context)
        #expect(hobi.subAktif.map(\.nama) == ["Buku", "Game", "Lainnya"] && !context.hasChanges)
        let sebelum = try context.fetchCount(FetchDescriptor<Kategori>())
        for (sub, galat) in [
            (["Cat", "cat"], GalatKategori.namaSudahDipakai), (["Cat", "  "], .namaKosong), ([], .namaKosong),
        ] {
            #expect(throws: galat) {
                try KelolaKategori.buat(nama: "Seni", jenis: .pengeluaran, ikon: "katLainnya", sub: sub, context)
            }
        }
        #expect(throws: GalatKategori.namaSudahDipakai) {
            try KelolaKategori.buat(nama: "hobi", jenis: .pengeluaran, ikon: "katLainnya", sub: ["Cat"], context)
        }
        #expect(try context.fetchCount(FetchDescriptor<Kategori>()) == sebelum && !context.hasChanges)
    }

    @Test func namaMilikBarisTerhapusPunyaGalatSendiri() throws {
        let hobi = try KelolaKategori.buat(nama: "Hobi", jenis: .pengeluaran, ikon: "katLainnya", context)
        try KelolaKategori.hapus(hobi, context)
        #expect(throws: GalatKategori.namaMilikDihapus) {
            try KelolaKategori.ubah(kategori("Makan"), nama: "hobi", ikon: "katLainnya", context)
        }
        let makan = try kategori("Makan")
        let buku = try KelolaKategori.buatSub(nama: "Komik", di: makan, ikon: "katLainnya", context)
        _ = try KelolaKategori.buatSub(nama: "Kopi", di: makan, ikon: "katLainnya", context)
        try KelolaKategori.hapus(buku, context)
        let transport = try kategori("Transport")
        let lain = try KelolaKategori.buatSub(nama: "Komik", di: transport, ikon: "katLainnya", context)
        _ = try KelolaKategori.buatSub(nama: "Solar", di: transport, ikon: "katLainnya", context)
        #expect(throws: GalatKategori.namaMilikDihapus) { try KelolaKategori.pindah(lain, ke: makan, context) }
    }

    @Test func penampungDanBiayaAdminMengikutiTanda() throws {
        let penampung = try #require(try KelolaKategori.penampung(.pengeluaran, context))
        #expect(penampung.induk?.nama == "Lainnya" && penampung.tanda == "lainnya")
        let admin = try kategori("Admin")
        try KelolaKategori.ubah(admin, nama: "Potongan", ikon: "katLainnya", context)
        func tebakAdmin() throws -> Kategori? {
            try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Admin", context)
        }
        #expect(try tebakAdmin() === admin)
        try KelolaKategori.hapus(admin, context)
        #expect(try tebakAdmin() === penampung)
    }

    @Test func budgetDanStatsMenjumlahkanSub() throws {
        let hobi = try KelolaKategori.buat(
            nama: "Hobi", jenis: .pengeluaran, ikon: "katLainnya", subPertama: "Buku", context)
        let buku = try #require(hobi.subAktif.first)
        let game = try KelolaKategori.buatSub(nama: "Game", di: hobi, ikon: "katLainnya", context)
        let semua = [try catat(buku, 20_000), try catat(game, 30_000)]
        let induk = try budget(hobi, 100_000)
        let anak = try budget(game, 40_000)
        #expect(Hitung.pemakaianBudget(induk, semua, di: periode) == 50_000)
        #expect(Hitung.pemakaianBudget(anak, semua, di: periode) == 30_000)
        let total = Hitung.totalBudget([induk, anak], semua, di: periode)
        #expect(total.batas == 100_000 && total.terpakai == 50_000)
        context.delete(induk)
        hobi.budget = nil
        try context.save()
        let tanpaInduk = Hitung.totalBudget([anak], semua, di: periode)
        #expect(tanpaInduk.batas == 40_000 && tanpaInduk.terpakai == 30_000)
        #expect(Hitung.perKategori(semua, jenis: .pengeluaran, di: periode).map(\.total) == [50_000])
        #expect(Hitung.perSub(semua, di: hobi, periode: periode).map(\.kategori.nama) == ["Game", "Buku"])
        #expect(Hitung.cari("hobi", di: semua).count == 2)
        #expect(String(decoding: try Cadangan.csv(context), as: UTF8.self).contains("Hobi › Game"))
    }
}
