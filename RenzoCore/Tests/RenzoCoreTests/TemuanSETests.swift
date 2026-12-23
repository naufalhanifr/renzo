import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct TemuanSETests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let panjang = String(repeating: "a", count: 1_500)

    init() throws { try RenzoStore.isiAwal(context) }

    @Test(arguments: [
        "Bayar Rp44.000 ke Kedai Karangan berhasil. Bila dibatalkan, uang akan dikembalikan.",
        "Bayar Rp44.000 ke Kedai Karangan berhasil. Dalam hal pesanan batal, dana dikembalikan.",
        "Bayar Rp44.000 ke Kedai Karangan berhasil, uang bisa dikembalikan dalam 7 hari.",
        "Bayar Rp44.000 ke Kedai Karangan berhasil. Rp44.000 akan dikembalikan bila stok habis.",
    ])
    func syaratBukanRefund(isi: String) throws {
        let hasil = try #require(Pembaca.baca(judul: "Pembayaran berhasil", isi: isi, app: "SeaBank", diterima: .now))
        #expect(hasil.jenis == .pengeluaran)
        #expect(hasil.nominal == 44_000)
        #expect(hasil.namaTerbaca == "Kedai Karangan")
    }

    @Test func refundYangSudahTerjadiTetapRefund() throws {
        let hasil = try #require(
            Pembaca.baca(judul: "Refund", isi: "Dana Rp44.000 sudah dikembalikan ke saldo kamu.", app: "SeaBank", diterima: .now))
        #expect(hasil.jenis == .refund)
    }

    @Test(arguments: [
        ("Kamu membayar Rp27.000 ke Laundry Karangan. Pengembalian dana maksimal 7 hari.", JenisTransaksi.pengeluaran, "Laundry Karangan"),
        ("Kamu membayar Rp27.000 ke Laundry Karangan. Refund diproses bila ada kendala.", .pengeluaran, "Laundry Karangan"),
        ("Kamu membayar Rp27.000 ke Laundry Karangan. Barang yang dibeli tidak dapat dikembalikan.", .pengeluaran, "Laundry Karangan"),
        ("Pesanan dibatalkan. Rp31.000 sudah dikembalikan ke saldo kamu.", .refund, nil),
        ("Dana Rp66.000 telah dikembalikan karena transaksi dibatalkan.", .refund, nil),
    ] as [(String, JenisTransaksi, String?)])
    func kalimatBernominalYangMenentukan(isi: String, jenis: JenisTransaksi, nama: String?) throws {
        let hasil = try #require(Pembaca.baca(judul: "Transaksi berhasil", isi: isi, app: "OVO", diterima: .now))
        #expect(hasil.jenis == jenis)
        if let nama { #expect(hasil.namaTerbaca == nama) }
    }

    @Test func nilaiBatasBisaDipulihkan() throws {
        let p = try KelolaPocket.buat(nama: panjang, jenis: .bank, saldoAwal: Rupiah.maksimum, context)
        #expect(p.nama.count == 100)
        _ = try KelolaPocket.sesuaikanSaldo(p, menjadi: -Rupiah.maksimum, context)
        try Cadangan.impor(try Cadangan.ekspor(context), context)
        let pulih = try #require(try context.fetch(FetchDescriptor<Pocket>()).first)
        #expect(Hitung.saldo(pulih) == -Rupiah.maksimum)
        #expect(pulih.transaksi.count == 1)
    }

    @Test func dataLamaYangTerlanjurPanjangBisaDipulihkan() throws {
        context.insert(Pocket(nama: panjang, jenis: .bank, saldoAwal: 1_000_000_000_000))
        try context.save()
        try Cadangan.impor(try Cadangan.ekspor(context, otomatis: false), context)
        #expect(try context.fetch(FetchDescriptor<Pocket>()).first?.nama == panjang)
    }

    @Test(arguments: [-1e18, 1e18])
    func tanggalYangDiubahDitolak(detik: Double) throws {
        context.insert(Pocket(nama: "Uji", jenis: .bank))
        try context.save()
        let p = try #require(try context.fetch(FetchDescriptor<Pocket>()).first)
        p.dibuat = Date(timeIntervalSinceReferenceDate: detik)
        let file = try Cadangan.ekspor(context, otomatis: false)
        #expect(throws: GalatCadangan.rusak) { try Cadangan.impor(file, context) }
    }

    private func ditolak() throws {
        try context.save()
        let file = try Cadangan.ekspor(context, otomatis: false)
        #expect(throws: GalatCadangan.rusak) { try Cadangan.impor(file, context) }
    }

    @Test func transaksiSebelum2000Ditolak() throws {
        #expect(Pencatat.tanggalSah(.distantPast) == Pencatat.tanggalAwal)
        let p = Pocket(nama: "Uji", jenis: .bank)
        context.insert(p)
        context.insert(
            Transaksi(jenis: .pengeluaran, nominal: 1, judul: "Uji", tanggal: Pencatat.tanggalAwal - 1, pocket: p))
        try ditolak()
    }

    @Test func terlaluBanyakPocketDitolak() throws {
        for i in 0..<1_000 {
            context.insert(Pocket(nama: "P\(i)", jenis: .bank, saldoAwal: Rupiah.maksimum * 100))
        }
        try context.save()
        try Cadangan.impor(try Cadangan.ekspor(context, otomatis: false), context)
        let semua = try context.fetch(FetchDescriptor<Pocket>())
        #expect(Hitung.saldoTotal(semua) == Rupiah.maksimum * 100 * 1_000)
        context.insert(Pocket(nama: "Lebih", jenis: .bank))
        try ditolak()
    }

    @Test func jumlahYangBisaMeluapDitolak() throws {
        let p = Pocket(nama: "Uji", jenis: .bank)
        context.insert(p)
        let banyak = (0..<40_001).map { _ in
            Transaksi(jenis: .penyesuaian, nominal: Rupiah.maksimum * 100, judul: "Uji", tanggal: .now, pocket: nil)
        }
        banyak.forEach(context.insert)
        p.transaksi = banyak
        try ditolak()
    }

    @Test func urutanYangDiubahDitolak() throws {
        context.insert(Pocket(nama: "Uji", jenis: .bank, urutan: Int.max))
        try context.save()
        let file = try Cadangan.ekspor(context, otomatis: false)
        #expect(throws: GalatCadangan.rusak) { try Cadangan.impor(file, context) }
    }
}

@MainActor struct TemuanFETests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let struk = ["Toko Sumber Rejeki", "Total Bayar", "Rp 47.500", "19 Des 2026 10:15", "GoPay"]

    init() throws { try RenzoStore.isiAwal(context) }

    private func masuk(_ baris: [String]) throws -> PerluDicek? {
        let hasil = try #require(Pembaca.baca(baris: baris, diterima: .now))
        return try Pencatat.simpanDariGambar(hasil, baris: baris, sumber: .screenshot, context)
    }

    @Test func namaTokoDiBarisAtas() throws {
        #expect(try masuk(struk)?.judul == "Bayar Toko Sumber Rejeki")
    }

    @Test func gambarSamaTidakDobel() throws {
        _ = try KelolaPocket.buat(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, context)
        let pertama = try #require(try masuk(["10.15"] + struk))
        #expect(try masuk(["10.17"] + struk) === pertama)
        let lain = try masuk(struk.map { $0.replacingOccurrences(of: "10:15", with: "10:40") })
        #expect(lain != nil && lain !== pertama)
        try pilihLaluKonfirmasi(pertama, context)
        #expect(try masuk(struk) == nil)
    }

    @Test func namaEmojiDiterimaKosongDitolak() throws {
        _ = try KelolaPocket.buat(nama: "🐷", jenis: .bank, saldoAwal: 0, context)
        _ = try KelolaPocket.buat(nama: "🐟", jenis: .bank, saldoAwal: 0, context)
        #expect(throws: (any Error).self) { try KelolaPocket.buat(nama: "  ", jenis: .bank, saldoAwal: 0, context) }
        #expect(throws: (any Error).self) { try KelolaPocket.buat(nama: "🐷", jenis: .bank, saldoAwal: 0, context) }
    }

    @Test func tanggalMasaDepanTidakDipakai() throws {
        let p = try KelolaPocket.buat(nama: "Uji", jenis: .bank, saldoAwal: 0, context)
        let t = try #require(
            try KelolaPocket.sesuaikanSaldo(p, menjadi: 5_000, tanggal: .now + 86_400, context))
        #expect(t.tanggal <= .now)
        let besok = try #require(try masuk(["Toko Uji", "Total", "Rp 5.000", "1 Jan 2030 10:00"]))
        #expect(besok.tanggal <= .now)
    }
}

@Test(arguments: [
    "Pembayaran Rp25.000 di Toko Karangan dapat diskon.",
    "Transaksi QRIS Rp18.000 sedang diproses di Warung Karangan, cek promo lainnya.",
    "Beli pulsa Rp20.000 pakai voucher. Nikmati terus layanan kami.",
])
func yangBerkejadianTidakDibuang(isi: String) {
    #expect(Pembaca.baca(judul: "Info", isi: isi, app: "GoPay", diterima: .now) != nil)
}

@Test func namaSesudahTujuan() {
    let hasil = Pembaca.baca(
        judul: "Pembayaran berhasil", isi: "Pembayaran berhasil. Nominal Rp65.000. Tujuan: KLINIK KARANGAN.",
        app: "GoPay", diterima: .now)
    #expect(hasil?.namaTerbaca == "Klinik Karangan")
}

@Test func gambarTanpaNominalTetapTerisi() {
    let hasil = Pembaca.baca(baris: ["Merchant: Toko Karangan", "19 Des 2026 10:15", "GoPay"], diterima: .now)
    #expect(hasil != nil && hasil?.nominal == nil && hasil?.namaTerbaca == "Toko Karangan")
    #expect(Pembaca.baca(baris: ["Halo", "Selamat pagi"], diterima: .now) == nil)
}

@Test(arguments: [
    (["Transfer Berhasil", "Nama Penerima Budi Contoh", "Nominal Rp 50.000"], "Transfer ke Budi Contoh"),
    (["m-Transfer BERHASIL", "Ke 0000000000", "Penerima Budi Contoh", "Jumlah Rp 50.000", "Biaya transfer Rp 2.500"], "Transfer ke Budi Contoh"),
    (["Pembayaran QRIS Berhasil", "Merchant Karangan Jaya", "Total Rp 50.000"], "Bayar Karangan Jaya"),
    (["Transfer Berhasil", "Penerima Toko Karangan", "Nominal Rp 50.000"], "Bayar Toko Karangan"),
    (["Berhasil", "Penerima Budi Contoh", "Nominal Rp 50.000"], "Bayar Budi Contoh"),
])
func judulBuktiTransfer(baris: [String], judul: String) {
    let hasil = Pembaca.baca(baris: baris, diterima: .now)
    #expect(hasil?.judul == judul && hasil?.jenis == .pengeluaran)
}
