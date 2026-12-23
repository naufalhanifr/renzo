import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct OtomatisTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank = Pocket(nama: "Mandiri", jenis: .bank, saldoAwal: 1_000_000)
    let ojek = Pocket(nama: "GoPay", jenis: .ewallet, saldoAwal: 100_000, urutan: 1)
    let jam = Calendar.renzo.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 12))!

    init() throws {
        try RenzoStore.isiAwal(context)
        for p in [bank, ojek] { context.insert(p) }
        for (app, p) in [("Livin' by Mandiri", bank), ("GoPay", ojek), ("Gojek", ojek)] {
            context.insert(AplikasiNotifikasi(namaApp: app, pocket: p))
        }
        try context.save()
    }

    private func kirim(_ isi: String, app: String = "Livin' by Mandiri", menit: Double = 0) throws
        -> [Pencatat.HasilCatat]
    {
        let hasil = try #require(Pembaca.baca(judul: "Info", isi: isi, app: app, diterima: jam + menit * 60))
        return try catatLaluSetujui(hasil, judul: "Info", isi: isi, app: app, context)
    }
    private func nama(_ hasil: [Pencatat.HasilCatat]) -> [String] {
        hasil.map {
            switch $0 {
            case .tercatat: "tercatat"
            case .butuhKartu: "kartu"
            case .perluDicek: "dicek"
            }
        }
    }
    private func transaksi() throws -> [Transaksi] {
        try context.fetch(FetchDescriptor<Transaksi>(sortBy: [SortDescriptor(\.tanggal)]))
    }
    private func menunggu() throws -> Int { try context.fetchCount(FetchDescriptor<PerluDicek>()) }

    private let belanja = "Pembayaran Rp45.000 ke WARUNG SEDERHANA berhasil."

    @Test func yangJelasLangsungTercatat() throws {
        #expect(nama(try kirim(belanja)) == ["tercatat"])
        let t = try #require(try transaksi().first)
        #expect(t.judul == "Bayar Warung Sederhana" && t.pocket === bank && t.sumber == .notifikasi)
        #expect(Pencatat.ringkasan(t) == "−Rp 45.000 · Mandiri · Makan di Luar")
        #expect(try menunggu() == 0)
    }

    @Test func notifikasiYangSamaTidakDobel() throws {
        _ = try kirim(belanja)
        #expect(try kirim(belanja).isEmpty)
        #expect(try transaksi().count == 1 && menunggu() == 0)
    }

    @Test(arguments: [(5.0, "kartu"), (5.1, "tercatat")])
    func miripBertanyaSampaiLimaMenit(menit: Double, harapan: String) throws {
        _ = try kirim(belanja)
        #expect(nama(try kirim(belanja, menit: menit)) == [harapan])
    }

    @Test func biayaAdminIkutTercatat() throws {
        #expect(
            nama(try kirim("Transfer Rp500.000 ke DODI KARANGAN berhasil. Biaya admin Rp6.500"))
                == ["tercatat", "tercatat"])
        #expect(try Set(transaksi().map(\.judul)) == ["Transfer ke Dodi Karangan", "Bayar Admin"])
        #expect(try transaksi().first { $0.judul == "Bayar Admin" }?.kategori?.nama == "Admin")
    }

    @Test func appBelumTersambungLewatKartu() throws {
        #expect(nama(try kirim(belanja, app: "OVO")) == ["kartu"])
        #expect(try transaksi().isEmpty)
    }

    @Test(arguments: [
        ("Shopee", "Halo kak, pembayaran Rp500.000 ke Toko Uji berhasil ya", true),
        ("Gojek", "tolong bayar Rp20.000 tunai ya", true),
        ("Gojek", "mas transfer Rp50.000 ke Budi Uji berhasil", true),
        ("Shopee", "om bayar Rp20.000 tunai aja", true),
        ("Gojek", "ongkirnya Rp20.000 dibayar tunai ya \u{1F64F}", true),
        ("Shopee", "sy sdh terima transfer Rp20.000 dari anda", true),
        ("Tokopedia", "Halo kak, pembayaran Rp900.000 ke Toko Uji berhasil ya?", true),
        ("Gojek", "Pembayaran Rp20.000 ke Toko Uji berhasil kak", true),
        ("Gojek", "Pembayaran Rp20.000 ke Toko Uji berhasil.", false),
        ("GoPay", "Rp20.000 udah dikirim ke BNI RATNA KARANGAN. Yuk cek riwayatmu ya", false),
    ])
    func kalimatSepertiChatLewatKartu(app: String, isi: String, chat: Bool) throws {
        for nama in ["Shopee", "Tokopedia"] { context.insert(AplikasiNotifikasi(namaApp: nama, pocket: ojek)) }
        #expect(nama(try kirim(isi, app: app)) == [chat ? "kartu" : "tercatat"])
    }

    @Test(arguments: [
        "Your code is 000000 for payment of Rp50.000 to Toko Uji",
        "000000 is your one-time password for payment of Rp50.000 to Toko Uji",
        "Passcode 000000 for payment of Rp50.000 to Toko Uji", "Approve payment of Rp50.000 to Toko Uji",
        "Konfirmasi pembayaran Rp50.000 ke Toko Uji di aplikasi",
        "Use code 000000 to complete your payment of Rp77.000 at Toko Uji",
        "Your PIN 000000 for payment of Rp77.000", "TAC 000000 untuk pembayaran Rp77.000",
        "Kode otorisasi 000000 pembayaran Rp77.000", "Kode transaksi 000000 untuk pembayaran Rp77.000",
        "Kode Anda 000000. Pembayaran Rp77.000 ke Toko Uji",
        "Your one time passcode: 000 000. Payment of Rp77.000", "Please approve payment of Rp77.000",
        "Tap to approve your payment of Rp77.000", "Verify your payment of Rp77.000",
        "Pembayaran Rp77.000 ke Toko Uji perlu dikonfirmasi",
        "Apakah Anda melakukan pembayaran Rp77.000 ke Toko Uji?",
    ])
    func kodeDanPermintaanPersetujuanDiabaikan(isi: String) {
        #expect(Pembaca.baca(judul: "Info", isi: isi, app: "Jenius", diterima: jam) == nil)
    }

    @Test(arguments: [
        "Pembayaran Rp50.000 ke Toko Uji berhasil. Kode referensi 000000.",
        "Konfirmasi pembayaran: Pembayaran Rp50.000 ke Toko Uji berhasil.",
        "Payment of Rp50.000 to Toko Uji successful. Never share your passcode with anyone, ref 000000.",
    ])
    func buktiYangMenyebutKodeTetapDibaca(isi: String) {
        #expect(Pembaca.baca(judul: "Info", isi: isi, app: "Jenius", diterima: jam) != nil)
    }

    @Test(arguments: [
        "nanti Rp30.000 dibayar pas sampai", "Silakan transfer Rp99.000 ke Budi Uji agar pesanan diterima",
    ])
    func janjiDanPermintaanDiGojekLewatKartu(isi: String) throws {
        #expect(!nama(try kirim(isi, app: "Gojek")).contains("tercatat"))
    }

    @Test func namaLebihPanjangDariDaftarBukanAppItu() throws {
        #expect(nama(try kirim("Pembayaran Rp45.000 ke Toko Uji berhasil.", app: "Jago Masak")) == ["kartu"])
    }

    @Test(arguments: [
        ("Dana masuk Rp45.000 dari Toko Uji.", true), ("Rp45.000 debited for Toko Uji.", true),
        ("Saldo kamu berkurang Rp45.000 di Toko Uji. Terima kasih", true), ("Rp45.000 di Toko Uji. Terima kasih", false),
        ("Pembayaran Rp45.000 ke Toko Uji.", false), ("Silakan bayar Rp45.000 agar pesanan diterima", false),
    ])
    func bankOtomatisHanyaBilaUangSudahBerpindah(isi: String, boleh: Bool) {
        #expect(Pencatat.bolehOtomatis(isi, app: "Jenius") == boleh)
    }

    @Test func appDiLuarDaftarTetapKartuSesudahDiingat() throws {
        let isi = "Pembayaran Rp45.000 ke Toko Uji berhasil."
        guard case .butuhKartu(let p) = try kirim(isi, app: "Dompet Karangan").first else {
            return #expect(Bool(false))
        }
        p.pocket = ojek
        try pilihLaluKonfirmasi(p, context)
        let lagi = try kirim(isi, app: "Dompet Karangan", menit: 60)
        #expect(nama(lagi) == ["kartu"])
        guard case .butuhKartu(let q) = lagi.first else { return }
        #expect(q.pocket === ojek)
    }

    @Test func arahBelumPastiMasukPerluDicek() throws {
        var hasil = try #require(Pembaca.baca(judul: "Info", isi: belanja, app: "GoPay", diterima: jam))
        hasil.pasti = false
        #expect(nama(try Pencatat.catatOtomatis(hasil, judul: "Info", isi: belanja, app: "GoPay", context)) == ["dicek"])
        #expect(try transaksi().isEmpty)
    }

    private func dompet(_ menit: Double) throws -> [Pencatat.HasilCatat] {
        try kirim("Top up Rp20.000 dari Mandiri berhasil.", app: "Gojek", menit: menit)
    }
    private func keluar(_ menit: Double) throws -> [Pencatat.HasilCatat] {
        try kirim("Pembayaran Rp20.000 berhasil.", menit: menit)
    }

    @Test func catatanBankDigantiSatuTransfer() throws {
        _ = try keluar(0)
        let lama = try #require(try transaksi().first?.id)
        // Lewat GoPay: dari Gojek, menghapus catatan yang sudah ada harus lewat kartu.
        let hasil = try kirim("Top up Rp20.000 dari Mandiri berhasil.", app: "GoPay", menit: 1)
        guard case .tercatat(let t, let diganti) = hasil.first else { return #expect(Bool(false), "\(nama(hasil))") }
        #expect(diganti == lama && t.jenis == .transfer)
        #expect(Pencatat.ringkasan(t) == "Rp 20.000 · Mandiri ke GoPay")
        #expect(try transaksi().map(\.jenis) == [.transfer] && menunggu() == 0)
    }

    @Test func kabarBankSesudahTransferDibuang() throws {
        _ = try dompet(0)
        try setujuiTransfer(context)
        #expect(try keluar(1).isEmpty)
        #expect(try transaksi().map(\.jenis) == [.transfer] && menunggu() == 0)
    }

    @Test(arguments: [(5.0, 1), (5.1, 2)])
    func pasanganDigabungSampaiLimaMenit(menit: Double, jumlah: Int) throws {
        _ = try keluar(0)
        _ = try dompet(menit)
        try setujuiTransfer(context)
        #expect(try transaksi().count == jumlah)
    }

    @Test func topUpKeduaYangSamaBertanya() throws {
        _ = try dompet(0)
        _ = try keluar(0.5)
        #expect(nama(try dompet(4)) == ["kartu"])
    }

    @Test func namaEwalletBukanAwalanNamaRekening() throws {
        context.insert(Pocket(nama: "Dana Darurat", jenis: .bank, urutan: 2))
        #expect(nama(try kirim("Top up DANA Rp90.000 berhasil.")) == ["kartu"])
    }

    @Test func judulDirapikan() {
        #expect(JudulOtomatis.rapikan("WARUNG SEDERHANA DI PLN") == "Warung Sederhana di PLN")
        #expect(JudulOtomatis.rapikan("PARKIR PER JAM") == "Parkir per Jam")
        #expect(JudulOtomatis.rapikan("GoPay iPhone (cabang)") == "GoPay iPhone (Cabang)")
        #expect(JudulOtomatis.rapikan("toko ovo BCA") == "Toko OVO BCA")
    }

    private func admin() throws -> Kategori {
        try #require(try context.fetch(FetchDescriptor<Kategori>()).first { $0.nama == "Admin" })
    }

    @Test(arguments: [("Biaya admin", "Admin"), ("Biaya Admin", "Admin"), ("Ongkos Bank", "Ongkos Bank")])
    func kategoriLamaJadiAdminSekali(lama: String, baru: String) throws {
        let penanda = try #require(UserDefaults(suiteName: UUID().uuidString))
        let kategori = try admin()
        kategori.nama = lama
        try RenzoStore.isiAwal(context, penanda: penanda)
        #expect(kategori.nama == baru)
        kategori.nama = "Biaya Admin"
        try RenzoStore.isiAwal(context, penanda: penanda)
        #expect(kategori.nama == "Biaya Admin")
    }

    @Test func adminYangSudahAdaTidakDigandakan() throws {
        let lama = try admin()
        lama.nama = "Biaya Admin"
        context.insert(Kategori(nama: "admin", jenis: .pengeluaran, ikon: "katMakan", urutan: 20))
        try RenzoStore.namaiAdmin(context)
        #expect(lama.nama == "Biaya Admin")
    }

    @Test func cadanganLamaJadiAdmin() throws {
        _ = try kirim("Biaya admin Rp1.000 telah didebet dari rekening Anda")
        try admin().nama = "Biaya Admin"
        try context.save()
        let berkas = try Cadangan.ekspor(context)
        try Cadangan.impor(berkas, context)
        #expect(try admin().transaksi.count == 1)
    }

    @Test(arguments: [
        ("Jenius", "Total pengeluaran bulan ini Rp2.000.000"), ("Jenius", "Total pemasukan minggu lalu Rp2.000.000"),
        ("Jago", "Ringkasan: Rp500.000 keluar, Rp900.000 masuk"), ("DANA", "Rekap transaksi kamu Rp750.000 sudah siap"),
        ("BCA mobile", "Pengajuan kredit Rp50.000.000 disetujui"), ("myBCA", "Kartu debit baru, gratis tarik Rp100.000"),
        ("DANA", "Pinjaman Rp5.000.000 sudah cair"), ("OVO", "Limit paylater kamu naik jadi Rp3.000.000"),
        ("GoPay", "Kamu bisa menerima hingga Rp1.000.000"), ("GoPay", "Kamu dapat voucher Rp50.000"),
        ("Jago", "Dipakai belanja, dapat cashback Rp20.000"), ("OVO", "Uang Rp25.000 bisa kembali ke kamu"),
        ("SeaBank", "Cair Rp2.000.000 dalam 5 menit"), ("DANA", "Hadiah Rp5.000.000 sudah terkirim, klik tautan ini"),
        ("Shopee", "Hadiah Rp5.000.000 berhasil dikirim, klik tautan ini"),
        ("Jenius", "Saldo Rp100.000 sudah masuk, cek di bit.ly/uji"),
        ("GoPay", "Flash sale! Diskon Rp30.000 buat kamu"),
        ("Gojek", "tinggal dibayar Rp25.000 di tempat"), ("Gojek", "Rp25.000 dibayar dulu baru diantar"),
        ("Gojek", "Rp25.000 diterima"), ("Shopee", "Rp25.000 terkirim"), ("Jenius", "Terima Rp10.000 tiap ajak teman"), ("Gojek", "harus dibayar Rp25.000 dulu"),
        ("Gojek", "biar dibayar Rp25.000 sama satpam"), ("Gojek", "lagi nunggu Rp25.000 terkirim"),
        ("Jenius", "Pembayaran Rp77.000 sudah siap, geser untuk membayar"),
        ("Jenius", "Percobaan pembayaran Rp77.000 sudah kami blokir"),
        ("Jenius", "A payment of Rp77.000 was sent for your approval"), ("BRImo", "Promo: terima Rp10.000 tiap ajak teman"),
    ])
    func ringkasanLimitPinjamanDanPromoTidakOtomatis(app: String, isi: String) {
        #expect(!Pencatat.bolehOtomatis(isi, app: app))
    }

    @Test(arguments: [
        "Pembayaran tagihan listrik bulan ini Rp77.000 berhasil", "Autodebet Rp77.000 bulan ini berhasil",
        "Rp77.000 sudah dipotong untuk langganan bulan ini", "Kamu berhasil bayar listrik bulan ini Rp77.000",
        "Pembayaran Rp77.000 berhasil. Poin akan kedaluwarsa bulan depan",
        "Pembayaran Rp77.000 berhasil. Pinjaman online kini tersedia", "Pembayaran pinjaman online Rp77.000 berhasil",
        "Pembayaran e-statement Rp77.000 berhasil", "Pembelian pulsa Rp77.000 berhasil. Siapkan dana untuk bulan depan",
        "Setoran Rp77.000 ke target tabungan berhasil, 50% dari target",
    ])
    func buktiBayarTidakHilang(isi: String) {
        #expect(Pembaca.baca(judul: "Info", isi: isi, app: "Jenius", diterima: jam)?.nominal == 77_000)
    }

    @Test(arguments: [
        "Kredit Rp5.000.000 siap cair untuk Anda", "Dana Rp5.000.000 bisa cair hari ini",
        "Saldo Rp50.000 segera masuk", "Kamu dapat terima Rp50.000", "Bunga cicilan Rp77.000 sudah termasuk",
        "Pengeluaran kamu Rp770.000 sudah dipakai sejak Senin", "Pembayaran Rp77.000 berhasil, cek karangan.shop/abc",
        "Total pengeluaran bulan ini Rp770.000",
    ])
    func tawaranDanRingkasanTidakOtomatis(isi: String) {
        #expect(!Pencatat.bolehOtomatis(isi, app: "myBCA"))
    }

    @Test(arguments: [
        "Transaksi debit Rp45.000 di Toko Uji", "Kredit Rp45.000 di rekening kamu", "Dana Rp45.000 kembali ke kamu",
        "Kamu baru aja transfer Rp45.000 ke Budi Uji", "Incoming transfer IDR 45,000 from Budi Uji",
        "Kamu terima Rp45.000 dari Budi Uji",
    ])
    func kalimatTransaksiOtomatis(isi: String) {
        #expect(Pencatat.bolehOtomatis(isi, app: "Jenius"))
    }
}
