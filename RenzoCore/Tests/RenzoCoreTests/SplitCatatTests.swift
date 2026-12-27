import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Data karangan.
@MainActor
struct SplitCatatTests {
    struct Isi {
        let context: ModelContext
        let tunai: Pocket
        let bank: Pocket
        let makan: Transaksi
        let ids: [UUID]
    }

    /// Saya 25.000, Budi 25.000, Ani 50.000.
    private func isi(hari: Double = -1) throws -> Isi {
        let context = try wadahUji().mainContext
        try RenzoStore.isiAwal(context)
        let tunai = Pocket(nama: "Tunai Uji", jenis: .tunai, urutan: 1)
        let bank = Pocket(nama: "Bank Uji", jenis: .bank, saldoAwal: 500_000)
        [tunai, bank].forEach(context.insert)
        let makan = pengeluaran(context, bank, 100_000, hari: hari)
        let ids = [UUID(), UUID(), UUID()]
        try SplitBill.simpan(
            [
                .init(id: ids[0], nama: "Saya", nominal: 25_000, saya: true),
                .init(id: ids[1], nama: "Budi", nominal: 25_000),
                .init(id: ids[2], nama: "Ani", nominal: 50_000),
            ], untuk: makan, context)
        return Isi(context: context, tunai: tunai, bank: bank, makan: makan, ids: ids)
    }

    private func pengeluaran(_ context: ModelContext, _ pocket: Pocket, _ nominal: Int, hari: Double) -> Transaksi {
        let kategori = try! context.fetch(FetchDescriptor<Kategori>()).first { $0.nama == "Makan" }
        let t = Transaksi(
            jenis: .pengeluaran, nominal: nominal, judul: "Makan Malam", tanggal: .now + hari * 86_400, pocket: pocket,
            kategori: kategori, sumber: .manual)
        context.insert(t)
        try! context.save()
        return t
    }

    private func ringkas(_ t: Transaksi) throws -> RingkasanSplit {
        try #require(SplitBill.ringkasan(t, SplitBill.bagian(t)))
    }

    /// Pengeluaran semua bulan yang tersentuh data uji.
    private func dipakai(_ context: ModelContext) throws -> Int {
        let semua = try context.fetch(FetchDescriptor<Transaksi>())
        let bulan = Set([0.0, -1, -5].map { Periode(tanggalMulai: 1, memuat: .now + $0 * 86_400).mulai })
        return bulan.reduce(0) { $0 + Hitung.total(semua, di: Periode(tanggalMulai: 1, memuat: $1)).pengeluaran }
    }

    @Test func simpanMenolakIsianYangSalahTanpaMengubahApaPun() throws {
        let d = try isi()
        func coba(_ isian: [IsiBagian], _ galat: GalatSplit) {
            #expect(throws: galat) { try SplitBill.simpan(isian, untuk: d.makan, d.context) }
        }
        let saya = IsiBagian(id: d.ids[0], nama: "Saya", nominal: 50_000, saya: true)
        coba([saya, .init(nama: " ", nominal: 50_000)], .namaKosong)
        coba([saya, .init(nama: "Citra", nominal: 25_000), .init(nama: " citra ", nominal: 25_000)], .namaKembar)
        coba([.init(nama: "Budi", nominal: 100_000)], .sayaHarusSatu)
        coba([.init(nama: "Saya", nominal: 100_000, saya: true)], .tanpaOrangLain)
        coba([saya, .init(nama: "Citra", nominal: 0), .init(nama: "Dodi", nominal: 50_000)], .bagianKosong)
        coba([saya, .init(nama: "Citra", nominal: 45_000)], .jumlahTidakSama(selisih: 5_000))
        #expect(SplitBill.bagian(d.makan).map(\.nama) == ["Saya", "Budi", "Ani"])

        try SplitBill.tandaiSudahBayar(d.ids[1], ke: d.tunai, d.context)
        coba([saya, .init(id: d.ids[2], nama: "Ani", nominal: 50_000)], .orangSudahBayar(nama: "Budi"))
    }

    @Test func tandaiSudahBayarMengurangiPengeluaranDanBisaDiUndo() throws {
        let d = try isi()
        let sebelum = try dipakai(d.context)
        let bayar = try SplitBill.tandaiSudahBayar(d.ids[1], ke: d.tunai, d.context)
        #expect(bayar.jenis == .refund && bayar.nominal == 25_000 && bayar.judul == "Budi bayar Split Bill")
        #expect(bayar.kategori === d.makan.kategori && Hitung.saldo(d.tunai) == 25_000)
        #expect(try dipakai(d.context) == sebelum - 25_000)
        #expect(try ringkas(d.makan).orang[1].status == .lunas)
        #expect(throws: GalatSplit.sudahLunas) { try SplitBill.tandaiSudahBayar(d.ids[1], ke: d.tunai, d.context) }
        #expect(throws: GalatSplit.sudahAdaPembayaran) { try SplitBill.hapus(d.makan, d.context) }

        try #require(Urungan.terakhir).kembalikan(d.context)
        #expect(try ringkas(d.makan).orang[1].status == .belumBayar)
        #expect(Hitung.saldo(d.tunai) == 0)
    }

    @Test func pengurangannyaTidakMelebihiNominalBersamaRefundToko() throws {
        let d = try isi()
        let toko = Transaksi(
            jenis: .refund, nominal: 60_000, judul: "Refund Toko", tanggal: .now - 3_600, pocket: d.bank, sumber: .manual)
        d.context.insert(toko)
        toko.refundDari = d.makan
        try d.context.save()
        try SplitBill.tandaiSudahBayar(d.ids[1], ke: d.tunai, d.context)
        try SplitBill.tandaiSudahBayar(d.ids[2], ke: d.tunai, d.context)
        #expect(try dipakai(d.context) == 0)
        #expect(Pencatat.totalRefund(d.makan) == 100_000)
        // Saldo tetap bertambah penuh, dan status mengikuti bagiannya sendiri.
        #expect(Hitung.saldo(d.tunai) == 75_000)
        #expect(try ringkas(d.makan).orang.map(\.status) == [nil, .lunas, .lunas])
        // Judul bisa diubah walau uang kembali sudah melewati nominal.
        try Pencatat.periksaUbah(d.makan, jenis: .pengeluaran, nominal: 100_000)

        // Hapus satu pembayaran lalu Undo tidak ditolak oleh jumlahnya.
        let terakhir = try #require(d.makan.refund.first { $0.judul == "Ani bayar Split Bill" })
        _ = try Pencatat.hapusTransaksi(terakhir, d.context)
        #expect(try ringkas(d.makan).orang[2].status == .belumBayar)
        try #require(Urungan.terakhir).kembalikan(d.context)
        #expect(try ringkas(d.makan).orang[2].status == .lunas)
    }

    @Test func undoRefundTokoMengembalikanKeadaanYangMelewatiNominal() throws {
        let d = try isi()
        let toko = Transaksi(
            jenis: .refund, nominal: 30_000, judul: "Refund Toko", tanggal: .now - 3_600, pocket: d.bank, sumber: .manual)
        d.context.insert(toko)
        toko.refundDari = d.makan
        try d.context.save()
        try SplitBill.tandaiSudahBayar(d.ids[1], ke: d.tunai, d.context)
        try SplitBill.tandaiSudahBayar(d.ids[2], ke: d.tunai, d.context)

        _ = try Pencatat.hapusTransaksi(toko, d.context)
        try #require(Urungan.terakhir).kembalikan(d.context)
        #expect(d.makan.refund.count == 3 && Hitung.saldo(d.bank) == 430_000)
    }

    @Test func konfirmasiPembayaranSplitBolehMelewatiSisaTetapiRefundBiasaTidak() throws {
        let d = try isi()
        try SplitBill.tandaiSudahBayar(d.ids[2], ke: d.tunai, d.context)
        func kartu() -> PerluDicek {
            let p = PerluDicek(
                sumber: .notifikasi, nominal: 60_000, jenis: .refund, judul: "Budi bayar Split Bill", tanggal: .now,
                pocket: d.bank, refundDari: d.makan)
            d.context.insert(p)
            return p
        }
        let biasa = kartu()
        #expect(throws: GalatCatat.refundMelebihi(sisa: 50_000)) { try Pencatat.konfirmasi(biasa, d.context) }
        let split = kartu()
        SplitBill.bagian(d.makan)[1].pembayaran.append(split.id)
        try Pencatat.konfirmasi(split, d.context)
        let r = try ringkas(d.makan)
        #expect(r.orang[1].status == .lebih && r.lebih == 35_000 && r.pengeluaran == 0)
    }

    @Test func ikhlasinBisaDibatalkan() throws {
        let d = try isi()
        try SplitBill.ikhlaskan(d.ids[1], d.context)
        var r = try ringkas(d.makan)
        #expect(r.orang[1].status == .diikhlaskan && r.belumKembali == 50_000 && r.perluBayar == 1)
        #expect(throws: GalatSplit.sudahLunas) { try SplitBill.tandaiSudahBayar(d.ids[1], ke: d.tunai, d.context) }
        try SplitBill.batalIkhlas(d.ids[1], d.context)
        r = try ringkas(d.makan)
        #expect(r.orang[1].status == .belumBayar && r.belumKembali == 75_000)
    }

    @Test func ubahJenisDitolakDanNominalHarusDicocokkan() throws {
        let d = try isi()
        #expect(throws: GalatCatat.adaSplit) { try Pencatat.periksaUbah(d.makan, jenis: .transfer, nominal: 100_000) }
        #expect(throws: GalatCatat.splitBelumCocok) {
            try Pencatat.periksaUbah(d.makan, jenis: .pengeluaran, nominal: 90_000)
        }
        try SplitBill.tandaiSudahBayar(d.ids[2], ke: d.tunai, d.context)
        let isian = [
            IsiBagian(id: d.ids[0], nama: "Saya", nominal: 10_000, saya: true),
            IsiBagian(id: d.ids[2], nama: "Ani", nominal: 30_000),
        ]
        #expect(throws: GalatCatat.dibawahRefund(minimal: 50_000)) {
            try SplitBill.simpan(isian, nominal: 40_000, untuk: d.makan, d.context)
        }
        try SplitBill.simpan(
            [.init(id: d.ids[0], nama: "Saya", nominal: 30_000, saya: true), isian[1]], nominal: 60_000,
            untuk: d.makan, d.context)
        #expect(d.makan.nominal == 60_000)
        #expect(try ringkas(d.makan).orang.map(\.status) == [nil, .lebih])
    }

    @Test func hapusSplitDanHapusTransaksiBisaDiUndo() throws {
        let d = try isi()
        try SplitBill.hapus(d.makan, d.context)
        #expect(!SplitBill.punyaSplit(d.makan))
        try #require(Urungan.terakhir).kembalikan(d.context)
        #expect(SplitBill.bagian(d.makan).map(\.id) == d.ids)

        try SplitBill.tandaiSudahBayar(d.ids[1], ke: d.tunai, d.context)
        let id = d.makan.id
        _ = try Pencatat.hapusTransaksi(d.makan, d.context)
        #expect(try d.context.fetch(FetchDescriptor<Transaksi>()).isEmpty)
        #expect(SplitBill.daftar([], try d.context.fetch(FetchDescriptor<BagianSplit>())).isEmpty)
        try #require(Urungan.terakhir).kembalikan(d.context)
        let pulih = try #require(try d.context.fetch(FetchDescriptor<Transaksi>()).first { $0.id == id })
        #expect(try ringkas(pulih).orang.map(\.status) == [nil, .lunas, .belumBayar])
    }

    @Test func sambungkanMengisiSplitTerlamaDanSaldoTetap() throws {
        let d = try isi()
        let lama = pengeluaran(d.context, d.bank, 40_000, hari: -5)
        let dodi = UUID()
        try SplitBill.simpan(
            [.init(nama: "Saya", nominal: 20_000, saya: true), .init(id: dodi, nama: "Dodi", nominal: 20_000)],
            untuk: lama, d.context)
        let gaji = try d.context.fetch(FetchDescriptor<Kategori>()).first { $0.jenis == .pemasukan }
        let masuk = Transaksi(
            jenis: .pemasukan, nominal: 50_000, judul: "Transfer Masuk", tanggal: .now, pocket: d.bank,
            kategori: gaji, sumber: .notifikasi)
        masuk.sidikGambar = "uji-masuk"
        d.context.insert(masuk)
        try d.context.save()
        let saldo = Hitung.saldo(d.bank)
        let id = masuk.id

        let rencana = try SplitBill.rencanaSambungan(50_000, orang: [d.ids[1], dodi], d.context)
        #expect(rencana.map(\.bagian) == [dodi, d.ids[1]] && rencana.map(\.nominal) == [20_000, 30_000])
        let hasil = try SplitBill.sambungkan(masuk, orang: [d.ids[1], dodi], d.context)
        #expect(hasil.first?.id == id && hasil.map(\.jenis) == [.refund, .refund])
        #expect(Hitung.saldo(d.bank) == saldo)
        #expect(try ringkas(lama).orang[1].status == .lunas)
        #expect(try ringkas(d.makan).orang[1].status == .lebih)

        try #require(Urungan.terakhir).kembalikan(d.context)
        #expect(masuk.jenis == .pemasukan && masuk.nominal == 50_000 && masuk.judul == "Transfer Masuk")
        #expect(masuk.kategori === gaji && masuk.refundDari == nil && masuk.sidikGambar == "uji-masuk")
        #expect(try d.context.fetchCount(FetchDescriptor<Transaksi>()) == 3)
        #expect(Hitung.saldo(d.bank) == saldo)
        #expect(try ringkas(d.makan).orang[1].status == .belumBayar)
    }

    @Test func pengeluaranBerSplitTidakDilebur() throws {
        let d = try isi()
        let catatan = pengeluaran(d.context, d.bank, 70_000, hari: 0)
        catatan.sumber = .notifikasi
        catatan.jejakOtomatis = Pencatat.jejak(catatan)
        let kartu = PerluDicek(
            sumber: .notifikasi, nominal: 70_000, jenis: .transfer, judul: "Transfer", tanggal: catatan.tanggal,
            pocket: d.bank)
        d.context.insert(kartu)
        kartu.pocketTujuan = d.tunai
        kartu.pengirim = d.tunai.id
        try d.context.save()
        // Tanpa split, catatan ini yang digantikan.
        #expect(try Pencatat.akanDiganti(kartu, d.context) === catatan)

        try SplitBill.simpan(
            [.init(nama: "Saya", nominal: 35_000, saya: true), .init(nama: "Dodi", nominal: 35_000)], untuk: catatan,
            d.context)
        #expect(Pencatat.terikat(catatan))
        #expect(try Pencatat.akanDiganti(kartu, d.context) == nil)
        kartu.gantikan = catatan.id
        #expect(throws: GalatCatat.pasanganTerikat) { try Pencatat.konfirmasi(kartu, d.context) }
    }

    @Test func pocketBawaanTunaiLaluTerakhir() throws {
        let d = try isi()
        #expect(SplitBill.pocketBawaan([d.bank, d.tunai], terakhir: d.bank.id) === d.tunai)
        d.tunai.disembunyikan = true
        #expect(SplitBill.pocketBawaan([d.bank, d.tunai], terakhir: d.bank.id) === d.bank)
    }
}
