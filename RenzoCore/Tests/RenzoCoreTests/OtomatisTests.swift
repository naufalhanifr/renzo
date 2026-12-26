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
        -> [HasilUji]
    {
        let hasil = try #require(Pembaca.baca(judul: "Info", isi: isi, app: app, diterima: jam + menit * 60))
        return try catatLaluSetujui(hasil, judul: "Info", isi: isi, app: app, context)
    }
    private func nama(_ hasil: [HasilUji]) -> [String] {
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

    @Test func namaLebihPanjangDariDaftarBukanAppItu() throws {
        #expect(nama(try kirim("Pembayaran Rp45.000 ke Toko Uji berhasil.", app: "Jago Masak")) == ["kartu"])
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
        let h = try Pencatat.catatOtomatis(hasil, judul: "Info", isi: belanja, app: "GoPay", context)
        guard case .perluDicek = h.first else { return #expect(Bool(false)) }
        #expect(try transaksi().isEmpty)
    }

    private func dompet(_ menit: Double) throws -> [HasilUji] {
        try kirim("Top up Rp20.000 dari Mandiri berhasil.", app: "Gojek", menit: menit)
    }
    private func keluar(_ menit: Double) throws -> [HasilUji] {
        try kirim("Pembayaran Rp20.000 berhasil.", menit: menit)
    }

    @Test func catatanBankDigantiSatuTransfer() throws {
        _ = try keluar(0)
        let lama = try #require(try transaksi().first?.id)
        let hasil = try kirim("Top up Rp20.000 dari Mandiri berhasil.", app: "GoPay", menit: 1)
        guard case .butuhKartu(let p) = hasil.first else { return #expect(Bool(false), "\(nama(hasil))") }
        #expect(try transaksi().map(\.id) == [lama])
        let (t, diganti) = try pilihLaluKonfirmasiGabung(p, context)
        #expect(diganti == lama && t.jenis == .transfer)
        #expect(Pencatat.ringkasan(t) == "Rp 20.000 · Mandiri ke GoPay")
        #expect(try transaksi().map(\.jenis) == [.transfer] && menunggu() == 0)
    }

    @Test func kabarBankSesudahTransferJadiKartu() throws {
        _ = try dompet(0)
        try setujuiTransfer(context)
        // Pembayaran polos tidak menyebut pindahan: tampil sebagai kartu Mirip, bukan dibuang (SE No 77).
        let hasil = try keluar(1)
        guard case .butuhKartu(let p) = hasil.first else { return #expect(Bool(false), "\(nama(hasil))") }
        #expect(try Pencatat.mirip(p, context) != nil)
        #expect(try transaksi().map(\.jenis) == [.transfer] && menunggu() == 1)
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
}
