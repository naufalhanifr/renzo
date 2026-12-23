#if DEBUG
import Foundation
import SwiftData

/// Data palsu untuk pratinjau dan uji. Angkanya sama dengan layar Figma (Riwayat Home, Stats, Pocket, Bills).
public enum ContohData {
    /// 19 Des 2026, 14.00.
    public static var hariIni: Date { tgl(12, 19, 14, 0) }

    public static func isi(_ context: ModelContext) throws {
        func kabar(_ jenis: JenisPemberitahuan, _ judul: String, _ isi: String, _ sasaran: UUID, _ tanggal: Date) {
            let baris = Pemberitahuan(jenis: jenis, judul: judul, isi: isi, tanggal: tanggal)
            baris.sasaran = sasaran
            context.insert(baris)
        }
        // Ditulis dengan daftar lama lalu dimigrasi, seperti pemilik lama: nama di layar tetap sama dengan Figma.
        let lama: [(JenisKategori, [(String, String)])] = [
            (.pengeluaran, [
                ("Makan", "katMakan"), ("Belanja", "katBelanja"), ("Transport", "katTransport"),
                ("Listrik", "katTagihan"), ("Ngopi", "katKopi"), ("Kesehatan", "katKesehatan"),
                ("Hiburan", "katHiburan"), ("Admin", "katBiaya"), ("Lainnya", "katLainnya"),
            ]),
            (.pemasukan, [
                ("Gaji", "katGaji"), ("Freelance", "katGaji"), ("Penjualan", "katGaji"), ("Lainnya", "katLainnya"),
            ]),
        ]
        if try context.fetchCount(FetchDescriptor<Kategori>()) == 0 {
            for (jenis, daftar) in lama {
                for (urutan, (nama, ikon)) in daftar.enumerated() {
                    context.insert(
                        Kategori(nama: nama, jenis: jenis, ikon: ikon, bawaan: nama == "Lainnya", urutan: urutan))
                }
            }
        }
        _ = try RenzoStore.pengaturan(context)
        try RenzoStore.pengaturan(context).pembukaanSelesai = true
        let kategori = try context.fetch(FetchDescriptor<Kategori>())
        func k(_ nama: String, _ jenis: JenisKategori = .pengeluaran) -> Kategori {
            kategori.first { $0.nama == nama && $0.jenis == jenis }!
        }

        var semuaPocket: [Pocket] = []
        func pocket(_ nama: String, _ jenis: JenisPocket, _ app: [String] = []) -> Pocket {
            let p = Pocket(nama: nama, jenis: jenis, urutan: semuaPocket.count)
            context.insert(p)
            for namaApp in app { context.insert(AplikasiNotifikasi(namaApp: namaApp, pocket: p)) }
            semuaPocket.append(p)
            return p
        }
        let tunai = pocket("Tunai", .tunai)
        let mandiri = pocket("Mandiri", .bank, ["Livin' by Mandiri"])
        let jago = pocket("Jago", .bank, ["Jago"])
        let bca = pocket("BCA", .bank, ["BCA mobile"])
        let seabank = pocket("SeaBank", .bank, ["SeaBank"])
        let gopay = pocket("GoPay", .ewallet, ["GoPay", "Gojek"])
        let ovo = pocket("OVO", .ewallet, ["OVO"])
        let bni = pocket("BNI", .bank)
        bni.disembunyikan = true

        func bills(
            _ jenis: JenisBills, _ nama: String, _ nominal: Int, _ jatuhTempo: Date, _ p: Pocket, _ kat: Kategori
        ) -> Bills {
            let b = Bills(
                jenis: jenis, nama: nama, nominal: nominal, jatuhTempoPertama: jatuhTempo, pocket: p, kategori: kat)
            context.insert(b)
            return b
        }
        let listrik = bills(.bills, "Listrik", 800_000, tgl(9, 24), mandiri, k("Listrik"))
        _ = bills(.bills, "Internet", 385_000, tgl(12, 28), mandiri, k("Lainnya"))
        let iuran = bills(.bills, "Iuran RT", 55_000, tgl(9, 15), mandiri, k("Lainnya"))
        let pdam = bills(.bills, "Air PDAM", 120_000, tgl(9, 5), mandiri, k("Lainnya"))
        // Detail Subs di Figma menulis Mandiri, tetapi rincian Mandiri di Detail Pocket tidak memuat Hiburan.
        // Dibayar dari Jago supaya angka Per Pocket tetap cocok.
        let musik = bills(.subs, "Nada Musik", 55_000, tgl(12, 1), jago, k("Hiburan"))
        let film = bills(.subs, "Layar Film", 65_000, tgl(9, 4), jago, k("Hiburan"))
        let awan = bills(.subs, "Awan Simpan", 54_000, tgl(9, 9), jago, k("Hiburan"))

        func keluar(
            _ tanggal: Date, _ nama: String?, _ nominal: Int, _ kat: String, _ p: Pocket, _ sumber: Sumber = .notifikasi
        ) {
            context.insert(
                Transaksi(
                    jenis: .pengeluaran, nominal: nominal, judul: "Bayar " + (nama ?? kat),
                    tanggal: tanggal, pocket: p, kategori: k(kat), namaTerbaca: nama, sumber: sumber))
        }
        func masuk(_ tanggal: Date, _ judul: String, _ nominal: Int, _ kat: String, _ p: Pocket) {
            context.insert(
                Transaksi(
                    jenis: .pemasukan, nominal: nominal, judul: judul, tanggal: tanggal, pocket: p,
                    kategori: k(kat, .pemasukan), sumber: .notifikasi))
        }
        func bayar(_ b: Bills, _ bulan: Int, _ hari: Int) {
            context.insert(
                Transaksi(
                    jenis: .pengeluaran, nominal: b.nominal, judul: "Bayar " + b.nama, tanggal: tgl(bulan, hari, 8, 30),
                    pocket: b.pocket, kategori: b.kategori, namaTerbaca: b.nama, bills: b,
                    jatuhTempoDibayar: tgl(bulan, hari), sumber: .notifikasi))
        }

        // 19 dan 18 Des: sama persis dengan Home Daily.
        masuk(tgl(12, 19, 13, 40), "Proyek Freelance", 1_200_000, "Freelance", mandiri)
        keluar(tgl(12, 19, 12, 30), "Warung Sederhana", 45_000, "Makan", gopay)
        keluar(tgl(12, 19, 10, 5), "Minimarket Harapan", 127_000, "Belanja", gopay)
        keluar(tgl(12, 18, 16, 40), "Kedai Kopi Pagi", 28_000, "Ngopi", tunai, .manual)
        context.insert(
            Transaksi(
                jenis: .pengeluaran, nominal: 286_000, judul: "Transfer ke Andi", tanggal: tgl(12, 18, 13, 15),
                pocket: gopay, kategori: k("Lainnya"), namaTerbaca: "Andi", sumber: .notifikasi))
        keluar(tgl(12, 18, 7, 50), nil, 50_000, "Makan", tunai, .manual)

        // 1–17 Des: jumlah per hari, per Kategori, dan per Pocket mengikuti Stats dan Detail Pocket.
        keluar(tgl(12, 17, 15, 20), "Kopi Susu Tetangga", 65_000, "Ngopi", jago)
        keluar(tgl(12, 17, 12, 10), "Soto Pak Lurah", 55_000, "Makan", tunai, .manual)
        context.insert(
            Transaksi(
                jenis: .transfer, nominal: 500_000, judul: "Tunai ke Mandiri", tanggal: tgl(12, 17, 18, 15),
                pocket: tunai, pocketTujuan: mandiri))
        keluar(tgl(12, 16, 16, 0), "Warung Kopi Sudut", 54_000, "Ngopi", tunai, .manual)
        keluar(tgl(12, 16, 8, 0), "Ojek Pangkalan", 36_000, "Transport", tunai, .manual)
        keluar(tgl(12, 15, 16, 30), "Kedai Teduh", 92_000, "Ngopi", seabank)
        keluar(tgl(12, 15, 12, 5), "Nasi Padang Raya", 84_500, "Makan", tunai, .manual)
        keluar(tgl(12, 15, 8, 15), "Parkir Stasiun", 83_500, "Transport", mandiri)
        keluar(tgl(12, 14, 16, 10), "Kedai Kopi Pagi", 28_000, "Ngopi", tunai, .manual)
        keluar(tgl(12, 14, 12, 30), "Bakso Simpang", 98_000, "Makan", tunai, .manual)
        keluar(tgl(12, 14, 10, 0), "Fotokopi Cahaya", 194_000, "Lainnya", jago)
        keluar(tgl(12, 12, 19, 0), "Bioskop Bintang", 626_000, "Hiburan", seabank)
        keluar(tgl(12, 12, 17, 0), "Kopi Halte Utara", 85_000, "Ngopi", jago)
        keluar(tgl(12, 12, 14, 0), "Toko Kain Melati", 483_000, "Belanja", seabank)
        keluar(tgl(12, 12, 9, 0), "Loket Kereta", 506_000, "Transport", jago)
        keluar(tgl(12, 11, 16, 0), "Kedai Teduh", 72_000, "Ngopi", seabank)
        keluar(tgl(12, 11, 19, 30), "Ayam Bakar Kota", 198_000, "Makan", ovo)
        masuk(tgl(12, 10, 10, 20), "Komisi Penjualan", 1_200_000, "Penjualan", mandiri)
        keluar(tgl(12, 10, 12, 10), "Warung Bu Tini", 83_500, "Makan", mandiri)
        keluar(tgl(12, 10, 19, 0), "Mi Ayam Gang Dua", 46_500, "Makan", tunai, .manual)
        bayar(awan, 12, 9)
        keluar(tgl(12, 9, 15, 45), "Kedai Kopi Pagi", 28_000, "Ngopi", tunai, .manual)
        keluar(tgl(12, 9, 7, 30), "Angkot", 28_000, "Transport", tunai, .manual)
        keluar(tgl(12, 8, 15, 0), "Kopi Susu Tetangga", 96_000, "Ngopi", jago)
        keluar(tgl(12, 8, 12, 0), "Dapur Ibu", 64_000, "Makan", jago)
        keluar(tgl(12, 8, 18, 0), "Toko Sepatu Langkah", 316_000, "Belanja", mandiri)
        keluar(tgl(12, 7, 12, 30), "Sate Taman", 139_000, "Makan", seabank)
        keluar(tgl(12, 7, 19, 0), "Dapur Ibu", 101_000, "Makan", mandiri)
        masuk(tgl(12, 6, 11, 0), "Proyek Freelance", 2_460_000, "Freelance", bca)
        bayar(pdam, 12, 5)
        keluar(tgl(12, 5, 16, 0), "Warung Kopi Sudut", 64_000, "Ngopi", tunai, .manual)
        keluar(tgl(12, 5, 19, 0), "Restoran Keluarga", 915_500, "Makan", mandiri)
        keluar(tgl(12, 5, 14, 0), "Swalayan Hemat", 374_000, "Belanja", mandiri)
        keluar(tgl(12, 5, 13, 45), "Kantong Swalayan", 6_500, "Lainnya", mandiri)
        keluar(tgl(12, 5, 9, 0), "Ojek Pangkalan", 30_000, "Transport", tunai, .manual)
        bayar(film, 12, 4)
        keluar(tgl(12, 4, 12, 0), "Bakso Simpang", 55_000, "Makan", tunai, .manual)
        keluar(tgl(12, 3, 16, 20), "Kedai Teduh", 88_000, "Ngopi", seabank)
        keluar(tgl(12, 3, 12, 0), "Ayam Bakar Kota", 52_000, "Makan", ovo)
        keluar(tgl(12, 3, 8, 0), "Pom Bensin Jaya", 110_000, "Transport", mandiri)
        keluar(tgl(12, 2, 12, 0), "Geprek Kampus", 37_000, "Makan", gopay)
        keluar(tgl(12, 2, 19, 0), "Nasi Padang Raya", 53_000, "Makan", tunai, .manual)
        masuk(tgl(12, 1, 9, 0), "Gaji", 12_000_000, "Gaji", mandiri)
        bayar(musik, 12, 1)
        keluar(tgl(12, 1, 17, 0), "Kopi Halte Utara", 56_000, "Ngopi", jago)
        keluar(tgl(12, 1, 12, 0), "Soto Pak Lurah", 23_000, "Makan", tunai, .manual)
        keluar(tgl(12, 1, 10, 0), "Servis Motor Abadi", 356_500, "Transport", mandiri)
        keluar(tgl(12, 1, 13, 0), "Laundry Bersih", 293_500, "Lainnya", mandiri)

        // Jul–Nov: hanya jumlah per bulan dan riwayat Bills yang ada di Figma.
        let bulanLalu: [(bulan: Int, masuk: Int, keluar: Int)] = [
            (7, 15_400_000, 6_180_000), (8, 15_400_000, 7_500_000), (9, 15_400_000, 6_898_000),
            (10, 15_400_000, 7_300_000), (11, 15_400_000, 6_420_000),
        ]
        for b in bulanLalu {
            masuk(tgl(b.bulan, 1, 9, 0), "Gaji", b.masuk, "Gaji", mandiri)
            var sisa = b.keluar
            if b.bulan >= 9 {
                let rutin = [(listrik, 24), (iuran, 15), (pdam, 5), (film, 4), (awan, 9)]
                    + (b.bulan >= 10 ? [(musik, 1)] : [])
                for (tagihan, hari) in rutin {
                    bayar(tagihan, b.bulan, hari)
                    sisa -= tagihan.nominal
                }
            }
            keluar(tgl(b.bulan, 10, 12, 0), "Dapur Ibu", sisa / 2, "Makan", mandiri)
            keluar(tgl(b.bulan, 20, 12, 0), "Swalayan Hemat", sisa - sisa / 2, "Belanja", mandiri)
        }

        for (nama, nominal, sumber, tanggal) in [
            ("Toko Sumber Rejeki", 38_000, Sumber.screenshot, tgl(12, 19, 8, 12)),
            ("Bengkel Maju", 150_000, .notifikasi, tgl(12, 18, 17, 40)),
            ("Warung Pojok", 27_000, .notifikasi, tgl(12, 17, 12, 2)),
        ] {
            let dicek = PerluDicek(
                sumber: sumber, nominal: nominal, jenis: .pengeluaran, judul: "Bayar " + nama, tanggal: tanggal,
                pocket: gopay, kategori: k("Lainnya"), namaTerbaca: nama)
            context.insert(dicek)
            kabar(.perluDicek, "Transaksi Perlu Dicek", "Bayar \(nama) · \(Rupiah.teks(nominal))", dicek.id, tanggal)
        }
        kabar(.billsTerlewat, "Bills Terlewat", "Iuran RT · Rp 55.000", iuran.id, tgl(12, 16, 9, 0))
        kabar(.billsBesok, "Bills Jatuh Tempo Besok", "Iuran RT · Rp 55.000", iuran.id, tgl(12, 14, 9, 0))

        for (nama, nominal) in [
            ("Makan", 2_000_000), ("Belanja", 2_000_000), ("Transport", 1_500_000), ("Hiburan", 1_000_000),
            ("Ngopi", 900_000),
        ] {
            context.insert(Budget(kategori: k(nama), nominal: nominal))
        }

        // Saldo awal dihitung mundur dari Saldo di layar Pocket.
        for (p, saldo) in [
            (tunai, 750_000), (mandiri, 18_350_000), (jago, 9_420_000), (bca, 6_540_000), (seabank, 3_100_000),
            (gopay, 1_275_000), (ovo, 485_000), (bni, 1_200_000),
        ] {
            p.saldoAwal = saldo - Hitung.saldo(p)
        }
        try Migrasi.ubah(context)
        try context.save()
    }

    private static func tgl(_ bulan: Int, _ hari: Int, _ jam: Int = 0, _ menit: Int = 0, tahun: Int = 2026) -> Date {
        Calendar.renzo.date(from: DateComponents(year: tahun, month: bulan, day: hari, hour: jam, minute: menit))!
    }
}
#endif
