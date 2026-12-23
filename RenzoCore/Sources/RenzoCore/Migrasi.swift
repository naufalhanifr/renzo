import Foundation
import SwiftData

/// Kategori satu tingkat menjadi dua tingkat dengan daftar bawaan baru. Hanya penunjuk Kategori yang berubah:
/// nominal, Saldo, dan jumlah Transaksi tidak disentuh. Berlaku juga untuk store kosong dan cadangan lama.
enum Migrasi {
    // shortcut: cadangan di atas batas impor (20 MB atau 50.000 Perlu dicek) gagal diperiksa, jadi tidak migrasi;
    // naikkan batasnya bila data sebesar itu mungkin.
    static let berkas = "sebelum-kategori.renzocadangan"
    static let umurBerkas: TimeInterval = 30 * 86_400

    private typealias Daftar = [(nama: String, ikon: String, sub: [String])]

    private static let pengeluaran: Daftar = [
        ("Makan", "katMakan", ["Makan di Luar", "Pesan Antar", "Ngopi", "Jajan"]),
        ("Belanja Harian", "kat-shopping-cart", ["Supermarket", "Pasar", "Kebutuhan Rumah"]),
        ("Belanja", "katBelanja", ["Pakaian", "Elektronik", "Online"]),
        ("Transport", "katTransport", ["Bensin", "Parkir", "Tol", "Ojek Online", "Angkutan Umum", "Servis"]),
        ("Tagihan", "katTagihan", ["Listrik", "Air", "Internet", "Pulsa"]),
        ("Rumah", "kat-house", ["Sewa", "Perbaikan", "Perabot"]),
        ("Kesehatan", "katKesehatan", ["Obat", "Dokter", "Olahraga"]),
        ("Perawatan Diri", "kat-scissors", ["Potong Rambut", "Skincare"]),
        ("Hiburan", "katHiburan", ["Langganan", "Nonton", "Game", "Liburan"]),
        ("Pendidikan", "kat-graduation-cap", ["Sekolah", "Kursus", "Buku"]),
        ("Keluarga dan Sosial", "kat-users", ["Orang Tua", "Anak", "Hadiah", "Donasi"]),
        ("Keuangan", "kat-wallet", ["Cicilan", "Asuransi", "Pajak"]),
        ("Lainnya", "katLainnya", ["Lainnya", "Admin"]),
    ]
    private static let pemasukan: Daftar = [
        ("Gaji", "katGaji", ["Gaji Bulanan", "Bonus", "THR"]),
        ("Usaha", "kat-store", ["Freelance", "Penjualan"]),
        ("Investasi", "kat-trending-up", ["Bunga", "Dividen"]),
        ("Lainnya", "katLainnya", ["Hadiah", "Cashback", "Lainnya"]),
    ]
    private static let ikonSub = [
        "Pesan Antar": "kat-scooter", "Jajan": "kat-donut", "Ngopi": "katKopi", "Admin": "katBiaya", "Listrik": "katTagihan", "Freelance": "katGaji", "Penjualan": "katGaji",
    ]
    /// Kategori bawaan lama yang menjadi sub: baris LAMA-nya dipindah, jadi Transaksi, Bills, dan Budget ikut.
    private static let pindahan: [(jenis: JenisKategori, nama: String, induk: String)] = [
        (.pengeluaran, "Ngopi", "Makan"), (.pengeluaran, "Listrik", "Tagihan"), (.pengeluaran, "Admin", "Lainnya"),
        (.pemasukan, "Freelance", "Usaha"), (.pemasukan, "Penjualan", "Usaha"),
    ]

    /// Belum ada sub bertanda "lainnya": belum pernah dimigrasi. Sub buatan pemilik tidak pernah bertanda.
    static func perlu(_ context: ModelContext) throws -> Bool {
        !(try context.fetch(FetchDescriptor<Kategori>()).contains { $0.tanda == "lainnya" })
    }

    /// Tidak menyimpan; pemanggil menyimpan semuanya dalam satu `save()`.
    static func ubah(_ context: ModelContext) throws {
        guard try perlu(context) else { return }
        var semua = try context.fetch(FetchDescriptor<Kategori>())
        func buat(_ nama: String, _ jenis: JenisKategori, _ ikon: String, _ urutan: Int, _ induk: Kategori?) -> Kategori {
            let k = Kategori(
                nama: nama, jenis: jenis, ikon: ikon, bawaan: induk == nil && nama == "Lainnya", urutan: urutan)
            context.insert(k)
            k.induk = induk
            semua.append(k)
            return k
        }
        func atas(_ nama: String, _ jenis: JenisKategori) -> Kategori? {
            semua.first { $0.jenis == jenis && $0.induk == nil && NamaTeks.sama($0.nama, nama) }
        }
        let adaLama = !semua.isEmpty

        for (jenis, daftar) in [(JenisKategori.pengeluaran, pengeluaran), (.pemasukan, pemasukan)] {
            // Urutan lama milik pemilik dipertahankan; yang baru menyusul, "Lainnya" tetap paling akhir.
            var urutan = semua.filter { $0.jenis == jenis && $0.induk == nil }.map(\.urutan).max() ?? -1
            for d in daftar where atas(d.nama, jenis) == nil {
                urutan += 1
                _ = buat(d.nama, jenis, d.ikon, urutan, nil)
            }
            if adaLama, let lainnya = atas("Lainnya", jenis) { lainnya.urutan = urutan + 1 }
        }

        for p in pindahan {
            guard
                let induk = atas(p.induk, p.jenis),
                // "Admin" yang dinamai "Biaya Admin" lagi oleh pemilik tetap dikenali dari ikonnya.
                let lama = atas(p.nama, p.jenis)
                    ?? (p.nama == "Admin"
                        ? semua.first { $0.induk == nil && $0.ikon == "katBiaya" && NamaTeks.sama($0.nama, "Biaya Admin") }
                        : nil),
                !semua.contains(where: { $0.induk === lama })
            else { continue }
            lama.induk = induk
            if p.nama == "Admin" { lama.tanda = "admin" }
        }

        for (jenis, daftar) in [(JenisKategori.pengeluaran, pengeluaran), (.pemasukan, pemasukan)] {
            for d in daftar {
                guard let induk = atas(d.nama, jenis), !induk.dihapus else { continue }
                for (urutan, nama) in d.sub.enumerated() {
                    let punya = semua.contains {
                        $0.induk === induk && (NamaTeks.sama($0.nama, nama) || nama == "Admin" && $0.tanda == "admin")
                    }
                    if punya { continue }
                    let sub = buat(nama, jenis, ikonSub[nama] ?? d.ikon, urutan, induk)
                    if nama == "Admin" { sub.tanda = "admin" }
                }
            }
        }

        // Yang menunjuk Kategori (bukan sub) pindah ke sub "Lainnya"-nya.
        let transaksi = try context.fetch(FetchDescriptor<Transaksi>())
        let bills = try context.fetch(FetchDescriptor<Bills>())
        let dicek = try context.fetch(FetchDescriptor<PerluDicek>())
        for k in semua.filter({ $0.induk == nil && !$0.dihapus }) {
            let t = transaksi.filter { $0.kategori === k }
            let b = bills.filter { $0.kategori === k }
            let p = dicek.filter { $0.kategori === k }
            let subnya = semua.filter { $0.induk === k }
            var lainnya = subnya.first { NamaTeks.sama($0.nama, "Lainnya") && !$0.dihapus }
            if lainnya == nil, subnya.isEmpty || !t.isEmpty || !b.isEmpty || !p.isEmpty {
                lainnya = buat(
                    "Lainnya", k.jenis, k.ikon, (subnya.map(\.urutan).max() ?? -1) + 1, k)
            }
            guard let lainnya else { continue }
            lainnya.tanda = "lainnya"
            for satu in t { satu.kategori = lainnya }
            for satu in b { satu.kategori = lainnya }
            for satu in p { satu.kategori = lainnya }
        }
        for t in transaksi where t.kategori == nil && (t.jenis == .pengeluaran || t.jenis == .pemasukan) {
            t.kategori = try KelolaKategori.penampung(t.jenis == .pemasukan ? .pemasukan : .pengeluaran, context)
        }
    }

    /// Migrasi store di HP. Cadangan otomatis ditulis dulu; gagal ditulis atau tidak bisa dipulihkan berarti tidak
    /// ada yang diubah, dan dicoba lagi saat dibuka berikutnya.
    static func jalankan(_ context: ModelContext, folder: URL, sekarang: Date = .now) throws {
        let tujuan = folder.appendingPathComponent(berkas)
        let dibuat = try? tujuan.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        if let dibuat, sekarang.timeIntervalSince(dibuat) > umurBerkas { try? FileManager.default.removeItem(at: tujuan) }
        // Store kosong diisi `isiAwal`; tidak ada yang perlu dicadangkan.
        guard try context.fetchCount(FetchDescriptor<Kategori>()) > 0, try perlu(context) else { return }
        let data = try Cadangan.ekspor(context, otomatis: true)
        guard Cadangan.bisaDipulihkan(data) else { throw GalatCadangan.rusak }
        // Perlindungan sama dengan basis datanya: notifikasi bisa datang selagi HP terkunci.
        try data.write(to: tujuan, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        try ubah(context)
        try context.save()
    }
}
