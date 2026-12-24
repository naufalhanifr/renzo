import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Tidak ada notifikasi yang mencatat sendiri: Bills yang cocok pun menunggu Konfirmasi di popup yang sudah terisi.
@MainActor struct BillsPopupTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank = Pocket(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000)
    let jam = Calendar.renzo.date(from: DateComponents(year: 2026, month: 10, day: 10, hour: 12))!
    let hari: TimeInterval = 86_400
    let app = "Livin' by Mandiri"
    let teks = "Pembayaran ke Listrik Uji Rp150.000 berhasil."

    init() throws {
        try RenzoStore.isiAwal(context)
        context.insert(bank)
        context.insert(AplikasiNotifikasi(namaApp: app, pocket: bank))
        try context.save()
    }

    @discardableResult private func bills(
        _ nama: String = "Listrik Uji", nominal: Int = 150_000, ulang: Ulang = .bulanan, kali: Int? = nil
    ) throws -> Bills {
        let kategori = try context.fetch(FetchDescriptor<Kategori>()).first { $0.jenis == .pengeluaran && $0.bisaDipilih }
        var isian = IsianBills(
            jenis: .bills, nama: nama, nominal: nominal, jatuhTempoPertama: jam, pocket: bank, kategori: kategori)
        isian.ulang = ulang
        isian.berakhirSetelah = kali
        return try KelolaBills.simpan(isian, context)
    }

    private func kirim(
        _ isi: String? = nil, app: String? = nil, judul: String = "Info", selang: TimeInterval = 0
    ) throws -> [Pencatat.HasilCatat] {
        let (isi, app) = (isi ?? teks, app ?? self.app)
        let hasil = try #require(Pembaca.baca(judul: judul, isi: isi, app: app, diterima: jam + selang))
        return try Pencatat.catatOtomatis(hasil, judul: judul, isi: isi, app: app, context)
    }

    private func transaksi() throws -> [Transaksi] {
        try context.fetch(FetchDescriptor<Transaksi>(sortBy: [SortDescriptor(\.tanggal)]))
    }

    private func popup(_ hasil: [Pencatat.HasilCatat]) -> PerluDicek? {
        if case .butuhKartu(let p) = hasil.first { p } else { nil }
    }

    @Test(arguments: [
        "Pembayaran ke Listrik Uji Rp150.000 berhasil.", "Dana Rp 150.000,00 didebit dari rek. ****1234.",
        "You've transferred Rp150.000 to Listrik Uji.",
    ])
    func popupTerisiLaluLunasSesudahKonfirmasi(isi: String) throws {
        let b = try bills()
        let p = try #require(popup(try kirim(isi)))
        // 4 angka yang belum diingat tidak ditebak: pemilik memilih Pocket, lalu Bills-nya terisi.
        if isi.contains("****") {
            #expect(p.pocket == nil)
            p.pocket = bank
            try Pencatat.isiDariBills(p, context)
        }
        #expect(p.kategori === b.kategori && p.pocket === bank && p.judul == "Bayar Listrik Uji")
        #expect(try transaksi().isEmpty && Hitung.saldo(bank) == 1_000_000)
        #expect(Hitung.statusBills(b, jatuhTempo: jam, hariIni: jam) != .lunas)

        let t = try Pencatat.konfirmasi(p, context)
        #expect(t.bills === b && Pencatat.lunasLewatKartu(t))
        #expect(Hitung.statusBills(b, jatuhTempo: jam, hariIni: jam) == .lunas && Hitung.saldo(bank) == 850_000)
        #expect(try Pencatat.ringkasanHasil(t, context) == "Rp 150.000 · Bank Uji")
    }

    @Test func pengeluaranBiasaBukanKabarLunas() throws {
        let p = try #require(popup(try kirim()))
        p.kategori = try KelolaKategori.penampung(.pengeluaran, context)
        #expect(try !Pencatat.lunasLewatKartu(Pencatat.konfirmasi(p, context)))
    }

    /// Termasuk yang dulu langsung tercatat: Bills, dan Transfer yang kedua Pocket-nya jelas dari satu notifikasi.
    @Test(arguments: [
        "Pembayaran ke Listrik Uji Rp150.000 berhasil.", "Dana Rp 150.000,00 didebit dari rek. ****1234.",
        "Transfer Rp20.000 ke Bank Lain berhasil.", "Pembayaran Rp45.000 ke Toko Uji berhasil. Biaya admin Rp2.500.",
        "Autodebet Rp150.000 telah didebet.", "Dana Rp 70.000,00 masuk ke rek. ****1234.",
    ])
    func tidakAdaNotifikasiYangMengubahSaldo(isi: String) throws {
        try bills()
        let lain = Pocket(nama: "Bank Lain", jenis: .bank, saldoAwal: 0)
        context.insert(lain)
        try context.save()
        #expect(popup(try kirim(isi)) != nil)
        #expect(try transaksi().isEmpty && Hitung.saldo(bank) == 1_000_000 && Hitung.saldo(lain) == 0)
        // Notifikasi yang sama sekali lagi tidak membuat popup kedua.
        #expect(try kirim(isi).isEmpty)
    }
}
