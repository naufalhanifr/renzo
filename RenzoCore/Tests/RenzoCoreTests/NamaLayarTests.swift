import Foundation
import SwiftData
import Synchronization
import Testing

@testable import RenzoCore

@Test(arguments: [
    (["Pembayaran Berhasil", "Rp 45.000", "Penerima", "WARUNG CONTOH"], "Warung Contoh"),
    (["Transaksi berhasil", "Total Rp45.000", "Merchant: Kedai Uji", "Merchant PAN 936000000000"], "Kedai Uji"),
    // Banner bank atau popup Renzo di atas layar lain: bukan bukti cocok, dan teksnya bukan nama.
    (["Bank Uji", "Pembayaran Rp45.000 berhasil", "Ani", "besok jadi ke rumah?"], nil),
    (["Bayar Makan", "Rp45.000", "Konfirmasi", "Nanti"], nil),
    (["Pembayaran Rp45.000 berhasil", "Penerima", "WARUNG CONTOH"], nil),
    // Nominal lain, gagal, atau dua nama.
    (["Rp 46.000", "Penerima", "Warung Contoh"], nil),
    (["Pembayaran gagal", "Rp 45.000", "Penerima", "Warung Contoh"], nil),
    (["Rp 45.000", "Penerima Warung Contoh", "Merchant Kedai Uji"], nil),
] as [([String], String?)])
func namaDariLayar(baris: [String], nama: String?) {
    #expect(Pembaca.namaDariLayar(baris: baris, nominal: 45_000) == nama)
}

/// "25/12/2026 10:00", waktu di gambar.
private func cap(_ waktu: Date) -> String {
    let k = Calendar.renzo.dateComponents([.day, .month, .year, .hour, .minute], from: waktu)
    return "\(k.day!)/\(k.month!)/\(k.year!) " + String(format: "%02d:%02d", k.hour!, k.minute!)
}

@MainActor @Suite struct NamaLayarTests {
    let container: ModelContainer
    let context: ModelContext
    let mandiri = Pocket(nama: "Mandiri", jenis: .bank)
    let jam = cap(.now)
    var halaman: [String] {
        ["Mandiri", "Pembayaran Berhasil", "Nominal Rp 45.000", "Penerima", "WARUNG CONTOH", "Biaya admin Rp 2.500", jam]
    }

    init() throws {
        container = try wadahUji()
        context = container.mainContext
        try RenzoStore.isiAwal(context)
        context.insert(mandiri)
        context.insert(AplikasiNotifikasi(namaApp: "Livin' by Mandiri", pocket: mandiri))
        try context.save()
    }

    private func catat(_ isi: String = "Pembayaran Rp45.000 berhasil.", menit: Double = 0) throws -> [Pencatat.HasilCatat] {
        let app = "Livin' by Mandiri"
        let hasil = try #require(
            Pembaca.baca(judul: "", isi: isi, app: app, diterima: .now.addingTimeInterval(menit * 60 - 120)))
        return try Pencatat.catatOtomatis(hasil, judul: "", isi: isi, app: app, context)
    }

    private func jumlah() throws -> Int {
        try context.fetchCount(FetchDescriptor<PerluDicek>()) + context.fetchCount(FetchDescriptor<Transaksi>())
    }

    @Test func dipotretHanyaPengeluaranTanpaNama() throws {
        #expect(try Pencatat.perluLayar(catat(), context) != nil)
        #expect(try Pencatat.perluLayar(catat("Pembayaran Rp45.000 ke Kedai Uji berhasil.", menit: 10), context) == nil)
        #expect(try Pencatat.perluLayar(catat("Dana masuk Rp45.000.", menit: 20), context) == nil)
        #expect(try Pencatat.perluLayar(catat("Biaya admin Rp2.500.", menit: 30), context) == nil)
    }

    @Test func hanyaNamaYangDipakai() throws {
        let p = try #require(try Pencatat.perluLayar(catat(), context))
        let (tanggal, pocket) = (p.tanggal, p.pocket)
        #expect(try Pencatat.lengkapiDariLayar(p, baris: halaman, context))
        #expect(p.judul == "Bayar Warung Contoh" && p.namaTerbaca == "Warung Contoh")
        #expect(p.nominal == 45_000 && p.jenis == .pengeluaran && p.tanggal == tanggal && p.pocket === pocket)
        #expect(try jumlah() == 1)
    }

    @Test func duaNominalSamaTidakDitebak() throws {
        let a = try #require(try Pencatat.perluLayar(catat(), context))
        _ = try catat("Pembayaran Rp45.000 sukses.", menit: 1)
        #expect(try !Pencatat.lengkapiDariLayar(a, baris: halaman, context))
        #expect(a.namaTerbaca == nil)
    }

    @Test(arguments: [false, true])
    func screenshotManualMelengkapi(sudahTercatat: Bool) throws {
        try NamaLayarTerpakai.$suite.withValue(UUID().uuidString) {
            let p = try #require(try Pencatat.perluLayar(catat(), context))
            p.kategori = try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context)
            if sudahTercatat { try Pencatat.konfirmasi(p, context) }
            let hasil = try #require(Pembaca.baca(baris: halaman, diterima: .now))
            let pertama = try Pencatat.lengkapiDariGambar(hasil, baris: halaman, context)
            switch pertama {
            case .menunggu(let q): #expect(!sudahTercatat && q.judul == "Bayar Warung Contoh")
            case .tercatat(let t): #expect(sudahTercatat && t.judul == "Bayar Warung Contoh")
            default: Issue.record("tidak dilengkapi")
            }
            #expect(try Pencatat.lengkapiDariGambar(hasil, baris: halaman, context) != nil)
            #expect(try jumlah() == 1)
        }
    }

    /// Satu app dengan dua Pocket: gambar menyebut app-nya, bukan nama Pocket.
    @Test(arguments: [false, true])
    func appDuaPocketTetapDilengkapi(sudahTercatat: Bool) throws {
        try NamaLayarTerpakai.$suite.withValue(UUID().uuidString) {
            mandiri.nama = "Mandiri Harian"
            let jajan = Pocket(nama: "Mandiri Jajan", jenis: .bank)
            context.insert(jajan)
            context.insert(AplikasiNotifikasi(namaApp: "Livin' by Mandiri\u{1F}\(jajan.id)", pocket: jajan))
            try context.save()
            _ = try catat("Dana Rp 45.000,00 didebit dari rek. ****1234.")
            let p = try #require(try context.fetch(FetchDescriptor<PerluDicek>()).first)
            if sudahTercatat {
                p.pocket = mandiri
                p.kategori = try Pencatat.kategoriDisarankan(
                    nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context)
                try Pencatat.konfirmasi(p, context)
            }
            let hasil = try #require(Pembaca.baca(baris: halaman, diterima: .now))
            #expect(try Pencatat.lengkapiDariGambar(hasil, baris: halaman, context) != nil)
            #expect(try jumlah() == 1)
        }
    }

    private let qris = ["Pembayaran QRIS Berhasil", "Nominal Rp 45.000", "Sumber Dana", "Penerima", "WARUNG CONTOH"]

    private func bagikan(_ asli: [String]) throws -> Pencatat.NamaLengkap? {
        let baris = asli + [jam]
        let hasil = try #require(Pembaca.baca(baris: baris, diterima: .now))
        return try NamaLayarTerpakai.$suite.withValue(UUID().uuidString) {
            try Pencatat.lengkapiDariGambar(hasil, baris: baris, context)
        }
    }

    @Test func halamanTanpaNamaBankSatuCalon() throws {
        _ = try catat()
        #expect(try bagikan(qris + ["12 Jan 2001 10:00"]) == nil)
        #expect(try bagikan(qris + ["Jago"]) == nil)
        context.insert(AplikasiNotifikasi(namaApp: "Jago", pocket: Pocket(nama: "Kantong", jenis: .bank)))
        #expect(try bagikan(qris + ["Jago"]) == nil)
        #expect(try bagikan(qris) != nil)
    }

    @Test func halamanTanpaNamaBankDuaCalon() throws {
        _ = try catat()
        _ = try catat("Pembayaran Rp45.000 sukses.", menit: 1)
        #expect(try bagikan(qris) == nil)
    }

    @Test func kirimanKeOrangJadiTransferKe() throws {
        let p = try #require(try Pencatat.perluLayar(catat(), context))
        let transfer = ["Transfer Berhasil", "Nominal Rp 45.000", "Penerima", "BUDI CONTOH", "Biaya transfer Rp 2.500"]
        #expect(try Pencatat.lengkapiDariLayar(p, baris: transfer, context))
        #expect(p.judul == "Transfer ke Budi Contoh" && p.jenis == .pengeluaran)
    }

    @Test func judulYangDieditTidakDiganti() throws {
        let p = try #require(try Pencatat.perluLayar(catat(), context))
        p.kategori = try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context)
        let t = try Pencatat.konfirmasi(p, context)
        t.judul = "Makan siang tim"
        try context.save()
        let hasil = try #require(Pembaca.baca(baris: halaman, diterima: .now))
        #expect(try Pencatat.lengkapiDariGambar(hasil, baris: halaman, context) == nil)
        #expect(t.judul == "Makan siang tim")
    }
}

extension NamaLayarTests {
    @Test func namaDiketikTidakDitimpa() throws {
        try NamaDiketik.$suite.withValue(UUID().uuidString) {
            let p = try #require(try Pencatat.perluLayar(catat(), context))
            #expect(try !Pencatat.ketikNama("   ", untuk: p, context))
            #expect(try !Pencatat.ketikNama(p.judul, untuk: p, context))
            #expect(try Pencatat.ketikNama("  kopi tim  ", untuk: p, context))
            #expect(p.judul == "Kopi Tim" && p.namaTerbaca == nil)
            #expect(try !Pencatat.lengkapiDariLayar(p, baris: halaman, context))
            let kategori = try #require(
                try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context))
            try Pencatat.pilihKategori(kategori, untuk: p, context)
            try Pencatat.ubahJenis(p, menjadi: .pemasukan, context)
            try Pencatat.ubahJenis(p, menjadi: .pengeluaran, context)
            p.kategori = kategori
            #expect(try Pencatat.konfirmasi(p, context).judul == "Kopi Tim")
        }
    }

    @Test func namaDiketikDibatasi() throws {
        try NamaDiketik.$suite.withValue(UUID().uuidString) {
            let p = try #require(try Pencatat.perluLayar(catat(), context))
            try Pencatat.ketikNama(String(repeating: "a", count: 300), untuk: p, context)
            #expect(p.judul.count == 100)
        }
    }

    @Test func namaDiketikDiMirip() throws {
        try NamaDiketik.$suite.withValue(UUID().uuidString) {
            let pertama = try #require(try Pencatat.perluLayar(catat(), context))
            let kategori = try #require(
                try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context))
            pertama.kategori = kategori
            try Pencatat.konfirmasi(pertama, context)
            let p = try #require(try Pencatat.perluLayar(catat(menit: 1), context))
            p.kategori = kategori
            #expect(try Pencatat.mirip(p, context) != nil)
            let sebelum = try jumlah()
            #expect(try Pencatat.ketikNama("kopi tim", untuk: p, context))
            // Tetap Mirip dan belum mencatat apa pun; "Beda, simpan" memakai nama yang diketik.
            #expect(try Pencatat.mirip(p, context) != nil)
            #expect(try jumlah() == sebelum)
            #expect(try Pencatat.konfirmasiGabung(p, context).0.judul == "Kopi Tim")
        }
    }
}

extension NamaLayarTests {
    @Test(arguments: ["Tanggal", "Sumber Dana", "Bank Tujuan"])
    func labelBukanNama(_ label: String) {
        #expect(Pembaca.namaDariLayar(baris: ["Berhasil", "Rp 45.000", "Penerima", label], nominal: 45_000) == nil)
    }

    @Test(arguments: ["Mandiri", "BCA", "Ani Contoh"])
    func rekeningSendiriBukanToko(_ nama: String) throws {
        context.insert(IngatanJenis(sidik: "sendiri:Ani Contoh", jenis: .transfer))
        let p = try #require(try Pencatat.perluLayar(catat(), context))
        #expect(try !Pencatat.lengkapiDariLayar(p, baris: ["Berhasil", "Rp 45.000", "Penerima", nama], context))
        #expect(p.namaTerbaca == nil)
    }

    @Test(arguments: ["Kartu Kredit", "Maybank", "SPayLater", "Uang Tunai", "Bank Contoh"])
    func sumberDanaLain(_ sumber: String) throws {
        _ = try catat()
        let baris = ["Pembayaran QRIS Berhasil", "Nominal Rp 45.000", sumber, "Penerima", "WARUNG CONTOH"]
        let hasil = try #require(Pembaca.baca(baris: baris, diterima: .now))
        #expect(try Pencatat.lengkapiDariGambar(hasil, baris: baris, context) == nil)
    }

    @Test func kategoriPilihanTetap() throws {
        let p = try #require(try Pencatat.perluLayar(catat(), context))
        let kategori = try #require(
            try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Belanja", context))
        try Pencatat.pilihKategori(kategori, untuk: p, context)
        try #require(try Pencatat.lengkapiDariLayar(p, baris: halaman, context))
        #expect(p.kategori === kategori)
    }
}

extension NamaLayarTests {
    private func lengkapi(_ baris: [String]) throws -> Pencatat.NamaLengkap? {
        let hasil = try #require(Pembaca.baca(baris: baris, diterima: .now))
        return try NamaLayarTerpakai.$suite.withValue(UUID().uuidString) {
            try Pencatat.lengkapiDariGambar(hasil, baris: baris, context)
        }
    }

    private var bukti: [String] { ["Pembayaran QRIS Berhasil", "Nominal Rp 45.000", "Penerima", "WARUNG CONTOH"] }

    private func kartu(menit: Double = 0) throws -> PerluDicek {
        try #require(try Pencatat.perluLayar(catat(menit: menit), context))
    }

    @Test func gambarTanpaTanggalTerbaca() throws {
        let p = try kartu()
        let k = Calendar.renzo.dateComponents([.day, .month, .year], from: .now - 86_400)
        let (h, b, t) = (k.day!, k.month!, k.year!)
        let nama = ["Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des"][b - 1]
        for tanggal in [[], ["\(h)-\(b)-\(t) 10:00"], ["\(h) \(nama) \(t % 100) 10:00"], ["\(t)-\(b)-\(h) 10:00"]] {
            #expect(try lengkapi(bukti + tanggal) == nil)
        }
        #expect(p.namaTerbaca == nil)
    }

    @Test(arguments: [(-180.0, false), (-60, true), (60, true), (180, false)])
    func selangGambarDuaMenit(_ selisih: Double, _ kena: Bool) throws {
        let p = try kartu()
        #expect(try (lengkapi(bukti + [cap(p.tanggal + selisih)]) != nil) == kena)
    }

    @Test func duaCalonBerjarakEmpatMenit() throws {
        let p = try kartu(menit: -4)
        let kedua = try #require(try catat().first)
        guard case .butuhKartu(let q) = kedua else { return }
        #expect(try lengkapi(bukti + [cap(q.tanggal)]) == nil)
        #expect(p.namaTerbaca == nil && q.namaTerbaca == nil)
    }

    @Test func halamanTanpaBerhasil() throws {
        let p = try kartu()
        let baris = ["Rincian Pesanan", "Nominal Rp 45.000", "Penerima", "WARUNG CONTOH", jam]
        #expect(try !Pencatat.lengkapiDariLayar(p, baris: baris, context))
        #expect(try lengkapi(baris) == nil)
    }

    private func jadwal(_ p: PerluDicek) throws -> Bills {
        let kategori = try #require(
            try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context))
        return try KelolaBills.simpan(
            IsianBills(
                jenis: .bills, nama: "Warung Contoh", nominal: 45_000, jatuhTempoPertama: p.tanggal, pocket: mandiri,
                kategori: kategori, berakhirSetelah: nil, sudahDibayarAwal: 0), context)
    }

    @Test func kategoriKosongDiisiDariBills() throws {
        let p = try kartu()
        let b = try jadwal(p)
        #expect(p.kategori == nil)
        #expect(try Pencatat.lengkapiDariLayar(p, baris: halaman, context))
        #expect(p.judul == KelolaBills.judul(b) && p.kategori === b.kategori)
    }

    @Test func billsDilepasTidakTersambungLagi() throws {
        let p = try kartu()
        let b = try jadwal(p)
        let belanja = try #require(
            try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Belanja", context))
        let lain = try #require(belanja.subAktif.first)
        try Pencatat.pilihKategori(lain, untuk: p, context)
        #expect(p.kategori === lain)
        #expect(try Pencatat.lengkapiDariLayar(p, baris: halaman, context))
        #expect(p.kategori === lain && p.kategori !== b.kategori)
        #expect(try Pencatat.konfirmasi(p, context).bills == nil)
    }

    @Test(arguments: [true, false])
    func kabarTerjadwalDitarik(_ dikonfirmasi: Bool) throws {
        let p = try kartu()
        let id = p.id.uuidString
        let ditarik = Mutex<[String]>([])
        try Kabar.$tarik.withValue({ baru in ditarik.withLock { $0 += baru } }) {
            if dikonfirmasi {
                p.kategori = try #require(
                    try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context))
                try Pencatat.konfirmasi(p, context)
            } else {
                try Pencatat.lewati(p, context)
            }
        }
        #expect(ditarik.withLock { $0 }.contains(id))
    }
}

@Test(arguments: [
    ("10:15\nPembayaran Berhasil\n09:05 WIB, 23 Des 2026", 9, 5),
    ("10:15\nPembayaran Berhasil\n23 Des 2026\nWaktu\n09:05", 9, 5),
    ("08:00 23/12/2026 09:05", 9, 5),
    ("10:15 5G\n23 Des 2026, 09.05.33", 9, 5),
    ("10:15 5G\n23/12/2026 09:05 PM", 21, 5),
    ("10:15 5G\n09:05, 23 Des 2026", 9, 5),
    ("10:15 5G\nBuka 08:00 - 22:00\n23 Des 2026, 09:05", 9, 5),
    ("10:15 5G\nPembayaran Berhasil\n23 Des 2026", 10, 15),
])
func jamPalingDekatTanggal(_ teks: String, jam: Int, menit: Int) throws {
    let waktu = try #require(Pembaca.tanggal(teks, .renzo))
    let k = Calendar.renzo.dateComponents([.hour, .minute], from: waktu)
    #expect(k.hour == jam && k.minute == menit)
}

extension NamaLayarTests {
    /// Jam status bar (saat screenshot dibuka) di baris pertama, jam struk di samping tanggalnya.
    @Test(arguments: [(0.0, 0.0, true), (0, -1800, false), (600, 0, true)])
    func jamStatusBarBukanJamStruk(_ dibuka: Double, _ struk: Double, _ kena: Bool) throws {
        let p = try kartu()
        let jamBar = String(cap(p.tanggal + dibuka).suffix(5))
        #expect(try (lengkapi([jamBar] + bukti + [cap(p.tanggal + struk)]) != nil) == kena)
    }

    @Test func statusBarTidakDianggapJamStruk() throws {
        let p = try kartu()
        let bar = String(cap(p.tanggal).suffix(5))
        func bagian(_ waktu: Date) -> (tanggal: String, jam: String) {
            let c = cap(waktu).split(separator: " ")
            return (String(c[0]), String(c[1]))
        }
        let (lama, ini) = (bagian(p.tanggal - 1800), bagian(p.tanggal))
        #expect(try lengkapi([bar] + bukti + [ini.tanggal]) == nil)
        // Tanggal tepat di bawah status bar, jam struknya berlabel beberapa baris kemudian.
        #expect(try lengkapi([bar, lama.tanggal] + bukti + ["Waktu", lama.jam]) == nil)
        #expect(try lengkapi([bar, ini.tanggal] + bukti + ["Waktu", ini.jam]) != nil)
    }

    @Test func barisPertamaBertanggalTidakDibuang() throws {
        let p = try kartu()
        let c = cap(p.tanggal).split(separator: " ")
        #expect(try lengkapi(["\(c[1]) WIB, \(c[0])"] + bukti) != nil)
    }
}

private let buktiQris = ["Pembayaran QRIS Berhasil", "Rp 45.000", "Penerima", "WARUNG CONTOH"]

@Test(arguments: [
    ["ID Pesanan 123", "Biaya pengiriman Rp 0", "Alamat Merchant Jl Contoh", "Lihat Resi", "Bagikan Resi"],
    ["Pengiriman uang berhasil", "Total Pesanan Rp 45.000"],
])
func halamanHasilDenganKataMirip(_ lain: [String]) {
    #expect(Pembaca.namaDariLayar(baris: buktiQris + lain, nominal: 45_000) == "Warung Contoh")
}

@Test(arguments: [
    "Rincian Pesanan", "Pesanan sedang diantar", "Alamat Pengiriman", "Lacak Pesanan", "Checkout", "Keranjang Saya",
    "Alamat: Jalan Contoh 1", "Pesanan: 2 nasi", "Format Order", "Ketik pesan", "Tulis pesan",
])
func halamanPesananBukanSumberNama(_ tanda: String) {
    #expect(Pembaca.namaDariLayar(baris: buktiQris + [tanda], nominal: 45_000) == nil)
}

@Test(arguments: [
    ("10:15\nBerhasil\nRp 45.000\n23 Des 2026, 09.05.33", true),
    ("10:15\nBerhasil\nRp 45.000\n23 Des 2026\n09:05", true),
    ("10:15\nBerhasil\n23 Des 2026\nRp 45.000\nWaktu\n09:05", true),
    ("10:15\n23 Des 2026\nRp 45.000", false),
    ("Files 18.40\n23 Des 2026\nRp 45.000", false),
    ("Files\n18:40\n23 Des 2026\nRp 45.000", false),
    ("10:15\nWarung Contoh\nBuka 08:00 - 22:00\n23 Des 2026\nRp 45.000", false),
    ("10:15\nBerhasil\nRp 45.000\n23 Des 2026", false),
    ("10:15\nBerhasil\n23 Des 2026\nJarak 1.20 km", false),
    ("10:15\nBerhasil\n23 Des 2026\nPajak 10.00%", false),
    ("10:15\nBerhasil\n23 Des 2026\nEstimasi tiba 18:30", false),
    ("10:15\nBerhasil\n23 Des 2026\nWaktu cetak 18:20", false),
    ("10:15\nBerhasil\n23 Des 2026\nWaktu transaksi 18:20 WIB", true),
])
func jamPastiAtauTidak(_ teks: String, _ pasti: Bool) throws {
    #expect(try #require(Pembaca.waktu(teks, .renzo)).pasti == pasti)
}

extension NamaLayarTests {
    private var struk: [String] { ["Mandiri", "Pembayaran Berhasil", "Nominal Rp 45.000", "Penerima", "KEDAI LAIN"] }

    private func gambar(_ baris: [String]) throws -> PerluDicek {
        let hasil = try #require(Pembaca.baca(baris: baris, diterima: .now))
        return try #require(try Pencatat.simpanDariGambar(hasil, baris: baris, sumber: .screenshot, context))
    }

    /// Tengah hari, supaya "tanggal yang sama" tidak bergantung jam tes dijalankan.
    private var siang: Date { Calendar.renzo.startOfDay(for: .now) - 43_200 }

    private func tercatatSiang() throws {
        let p = try kartu()
        p.tanggal = siang
        p.kategori = try #require(
            try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context))
        try Pencatat.konfirmasi(p, context)
    }

    @Test(arguments: [true, false])
    func strukTanpaJamMiripSeharian(_ tanpaJam: Bool) throws {
        try tercatatSiang()
        let c = cap(siang + 3600).split(separator: " ")
        let p = try gambar(struk + (tanpaJam ? [String(c[0])] : [cap(siang + 3600)]))
        #expect(try (Pencatat.mirip(p, context) != nil) == tanpaJam)
        // Gambar yang sama tidak masuk dua kali.
        #expect(try gambar(struk + (tanpaJam ? [String(c[0])] : [cap(siang + 3600)])) === p)
    }

    @Test func notifikasiSesudahGambarTanpaJam() throws {
        let p = try gambar(struk + [String(cap(.now).split(separator: " ")[0])])
        let q = try kartu()
        q.dibuat = p.dibuat + 1
        q.tanggal = Calendar.renzo.startOfDay(for: p.tanggal) + 80_000
        #expect(try Pencatat.miripMenunggu(q, context)?.id == p.id)
    }

    @Test func strukKemarinNotifikasiLewatTengahMalam() throws {
        let kemarin = Calendar.renzo.startOfDay(for: .now) - 43_200
        let p = try gambar(struk + [String(cap(kemarin).split(separator: " ")[0])])
        let q = try kartu()
        q.dibuat = p.dibuat + 1
        q.tanggal = Calendar.renzo.startOfDay(for: .now) + 180
        #expect(try Pencatat.miripMenunggu(q, context)?.id == p.id)
    }
}

/// QA No 183: "I" besar terbaca "l" kecil.
@Test(arguments: [
    ("luran Warga Contoh", "Iuran Warga Contoh"), ("Toko lndah", "Toko Indah"), ("laundry kita", "laundry kita"), ("laundry Contoh", "laundry Contoh"), ("lbu Contoh", "Ibu Contoh"),
    ("lndah", "lndah"), ("Al Baraka", "Al Baraka"),
])
func hurufIBesar(terbaca: String, nama: String) {
    let layar = ["Berhasil", "Rp 45.000", "Penerima", terbaca]
    #expect(Pembaca.namaDariLayar(baris: layar, nominal: 45_000) == nama)
    #expect(Pembaca.baca(baris: layar, diterima: .now)?.namaTerbaca == nama)
}

/// QA No 177: nama dua baris di kolom kanan. Koordinat Vision: y dari bawah.
@Test func namaDuaBarisKolomKanan() {
    func k(_ teks: String, _ x: Double, _ y: Double, tinggi: Double = 0.02) -> (teks: String, kotak: CGRect) {
        (teks, CGRect(x: x, y: y, width: 0.9 - x, height: tinggi))
    }
    func label(_ teks: String, _ y: Double) -> (teks: String, kotak: CGRect) {
        (teks, CGRect(x: 0.05, y: y, width: 0.2, height: 0.02))
    }
    let utuh = ["Penerima Warung Contoh Empat"]
    #expect(PembacaGambar.susun([k("Warung Contoh", 0.6, 0.515), label("Penerima", 0.5), k("Empat", 0.8, 0.488)]) == utuh)
    #expect(PembacaGambar.susun([label("Penerima", 0.5), k("Warung Contoh", 0.6, 0.502), k("Empat", 0.8, 0.475)]) == utuh)
    // Keterangan berhuruf kecil, atau baris berlabel sendiri, bukan bagian nama.
    #expect(
        PembacaGambar.susun([label("Penerima", 0.5), k("Warung Contoh", 0.6, 0.5), k("Jakarta", 0.75, 0.48, tinggi: 0.013)])
            == ["Penerima Warung Contoh", "Jakarta"])
    #expect(
        PembacaGambar.susun([
            label("Penerima", 0.5), k("Warung Contoh", 0.6, 0.5), label("Metode", 0.46), k("Saldo", 0.8, 0.46),
        ]) == ["Penerima Warung Contoh", "Metode Saldo"])
}

/// QA No 177: label di atas nilai dua baris. Bank atau label di baris kedua tidak digabung.
@Test(arguments: [("Empat", "Warung Contoh Empat"), ("Bank Uji", nil), ("Metode", nil)] as [(String, String?)])
func namaDuaBarisDiBawahLabel(kedua: String, gabung: String?) {
    func k(_ teks: String, _ y: Double) -> (teks: String, kotak: CGRect) { (teks, CGRect(x: 0.05, y: y, width: 0.3, height: 0.02)) }
    let hasil = PembacaGambar.susun([k("Penerima", 0.53), k("Warung Contoh", 0.5), k(kedua, 0.473)])
    #expect(hasil == (gabung.map { ["Penerima", $0] } ?? ["Penerima", "Warung Contoh", kedua]))
}

/// Hanya Back Tap (PRD §4.2): notifikasi yang sudah menyebut nama menunggu di Perlu Dicek, lalu halaman hasilnya
/// membuka kartu itu sendiri, bukan kartu kedua yang tampil sebagai Mirip.
extension NamaLayarTests {
    private func bernama(_ nama: String = "Warung Contoh", menit: Double = 0, isi: String = "berhasil") throws
        -> PerluDicek
    {
        _ = try catat("Pembayaran Rp45.000 ke \(nama) \(isi).", menit: menit)
        let p = try #require(try context.fetch(FetchDescriptor<PerluDicek>()).first { $0.namaTerbaca == nama })
        #expect(p.judul == "Bayar \(nama)")
        return p
    }

    private func isi(_ p: PerluDicek) -> [String?] { [p.judul, p.namaTerbaca, p.kategori?.nama] }

    @Test func bernamaCocokMembukaKartunyaTanpaDiubah() throws {
        let p = try bernama()
        p.kategori = try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Belanja", context)
        try context.save()
        let sebelum = isi(p)
        guard case .menunggu(let q) = try lengkapi(halaman) else { Issue.record("kartu kedua"); return }
        #expect(q === p && isi(p) == sebelum)
        #expect(try jumlah() == 1)
    }

    @Test func bernamaBerbedaTetapMirip() throws {
        let p = try bernama("Kedai Uji")
        let sebelum = isi(p)
        #expect(try lengkapi(halaman) == nil)
        #expect(isi(p) == sebelum)
    }

    @Test func duaCalonBernamaTidakDitebak() throws {
        let p = try bernama()
        _ = try catat("Pembayaran Rp45.000 ke Warung Contoh sukses.", menit: 1)
        #expect(try lengkapi(halaman) == nil)
        #expect(p.judul == "Bayar Warung Contoh")
    }

    @Test(arguments: [("Warung Contoh", true), ("Kopi Tim", false)])
    func namaDiketikDicocokkan(_ ketikan: String, _ kena: Bool) throws {
        try NamaDiketik.$suite.withValue(UUID().uuidString) {
            let p = try kartu()
            #expect(try Pencatat.ketikNama(ketikan, untuk: p, context))
            let sebelum = isi(p)
            switch try lengkapi(halaman) {
            case .menunggu(let q): #expect(kena && q === p)
            case nil: #expect(!kena)
            default: Issue.record("bukan kartu yang menunggu")
            }
            #expect(isi(p) == sebelum && p.namaTerbaca == nil)
        }
    }

    @Test func gambarBernamaDuaKaliTetapSatuKartu() throws {
        let p = try bernama()
        let hasil = try #require(Pembaca.baca(baris: halaman, diterima: .now))
        try NamaLayarTerpakai.$suite.withValue(UUID().uuidString) {
            for _ in 0..<2 {
                guard case .menunggu(let q) = try Pencatat.lengkapiDariGambar(hasil, baris: halaman, context) else {
                    Issue.record("kartu kedua")
                    return
                }
                #expect(q === p)
            }
        }
        #expect(try jumlah() == 1)
    }

    @Test func bernamaTercatatTetapSepertiSekarang() throws {
        let p = try bernama()
        p.kategori = try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context)
        let t = try Pencatat.konfirmasi(p, context)
        #expect(try lengkapi(halaman) == nil)
        #expect(t.judul == "Bayar Warung Contoh")
    }

    @Test func kabarPerluDicekSelesaiSesudahBackTap() throws {
        let p = try bernama()
        Kabar.perluDicek(p, context)
        guard case .menunggu(let q) = try lengkapi(halaman) else { Issue.record("kartu kedua"); return }
        q.kategori = try Pencatat.kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Makan di Luar", context)
        let id: UUID? = p.id
        let ditarik = Mutex<[String]>([])
        try Kabar.$tarik.withValue({ baru in ditarik.withLock { $0 += baru } }) {
            _ = try Pencatat.konfirmasi(q, context)
        }
        let kabar = try context.fetch(FetchDescriptor<Pemberitahuan>(predicate: #Predicate { $0.sasaran == id }))
            .filter { $0.jenis == .perluDicek }
        #expect(ditarik.withLock { $0 }.contains(id!.uuidString))
        #expect(!kabar.isEmpty && kabar.allSatisfy(\.dibaca))
        #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 0)
    }
}
