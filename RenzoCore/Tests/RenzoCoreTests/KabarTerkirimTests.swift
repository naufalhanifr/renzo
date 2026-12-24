import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct KabarTerkirimTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank: Pocket
    let hariIni = tgl(2026, 12, 19)

    init() throws {
        let context = wadah.mainContext
        try RenzoStore.isiAwal(context)
        bank = try KelolaPocket.buat(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000, context)
    }

    private func kabar() throws -> [Pemberitahuan] { try context.fetch(FetchDescriptor<Pemberitahuan>()) }

    private func kartu(_ nominal: Int = 25_000) throws -> PerluDicek {
        let p = PerluDicek(
            sumber: .notifikasi, nominal: nominal, jenis: .pengeluaran, judul: "Bayar Uji", tanggal: hariIni,
            pocket: bank, kategori: try KelolaKategori.penampung(.pengeluaran, context))
        context.insert(p)
        try context.save()
        return p
    }

    @Test func perluDicekSatuBarisLaluDibacaSaatDikonfirmasi() throws {
        let p = try kartu()
        #expect(Kabar.perluDicek(p, context, sekarang: hariIni) == "Bayar Uji · \(Rupiah.teks(25_000))")
        Kabar.perluDicek(p, context, sekarang: hariIni)
        // `perbarui` pada hari lain tidak menambah baris kedua.
        try Kabar.perbarui(context, hariIni: hariIni + 3 * 86_400)
        #expect(try kabar().map(\.sasaran) == [p.id])
        #expect(try kabar()[0].dibaca == false)
        let t = try Pencatat.konfirmasi(p, context)
        #expect(try kabar().allSatisfy(\.dibaca))
        Kabar.tercatat(t, context, sekarang: hariIni)
        let baris = Kabar.tercatat(t, context, sekarang: hariIni)
        let tercatat = try kabar().filter { $0.jenis == .tercatat }
        #expect(tercatat.count == 1 && tercatat[0].dibaca && tercatat[0].sasaran == t.id)
        #expect(tercatat[0].judul == baris.judul && tercatat[0].isi.contains("Bank Uji"))
    }

    @Test func dilewatiDanDihapusDitandaiDibaca() throws {
        let p = try kartu()
        Kabar.perluDicek(p, context)
        try Pencatat.lewati(p, context)
        #expect(try kabar().map(\.dibaca) == [true])
        Kabar.dilewati(context)
        let baru = try #require(try kabar().first { $0.jenis == .dilewati })
        #expect(baru.dibaca && baru.sasaran == nil && baru.isi == PengenalPocket.isiKabarDilewati)
    }

    @Test func catatanYangDigantiMemindahkanBarisnya() throws {
        let lama = try Pencatat.konfirmasi(try kartu(), context)
        Kabar.tercatat(lama, context)
        let baru = try Pencatat.konfirmasi(try kartu(40_000), context)
        Kabar.gantiBaris(lama.id, ke: baru, context)
        try context.save()
        #expect(try kabar().map(\.sasaran) == [baru.id])
        Kabar.tercatat(baru, context)
        #expect(try kabar().map(\.sasaran) == [baru.id])
    }

    @Test func susulanMengisiBarisBillsTempoItu() throws {
        let tempo = tgl(2026, 12, 10)
        let bills = try KelolaBills.simpan(
            IsianBills(
                jenis: .bills, nama: "Iuran Uji", nominal: 50_000, jatuhTempoPertama: tempo, pocket: bank,
                kategori: try KelolaKategori.penampung(.pengeluaran, context)), context)
        try Kabar.perbarui(context, hariIni: hariIni)
        let sebelum = try kabar().count
        Kabar.susulan("Iuran Uji", "Iuran Uji belum dicatat.", bills: bills.id, tempo: tempo, context)
        Kabar.susulan("Iuran Uji", "Iuran Uji belum dicatat.", bills: bills.id, tempo: tempo, context)
        try Kabar.perbarui(context, hariIni: hariIni)
        let baris = try #require(try kabar().first { $0.isi == "Iuran Uji belum dicatat." })
        #expect(try kabar().count == sebelum && baris.jenis == .billsTerlewat && !baris.dibaca)
        #expect(Kabar.jatuhTempo(baris) == Calendar.renzo.startOfDay(for: tempo))
    }

    @Test func barisTercatatDibersihkanSesudah30Hari() throws {
        let t = try Pencatat.konfirmasi(try kartu(), context)
        Kabar.tercatat(t, context, sekarang: hariIni - 31 * 86_400)
        let u = try Pencatat.konfirmasi(try kartu(30_000), context)
        Kabar.tercatat(u, context, sekarang: hariIni - 29 * 86_400)
        Kabar.dilewati(context, sekarang: hariIni - 40 * 86_400)
        try Kabar.perbarui(context, hariIni: hariIni)
        #expect(try kabar().compactMap(\.sasaran) == [u.id])
        #expect(try kabar().count == 2 && context.fetchCount(FetchDescriptor<Transaksi>()) == 2)
    }

    @Test func jenisBaruIkutCadangan() throws {
        let t = try Pencatat.konfirmasi(try kartu(), context)
        Kabar.tercatat(t, context)
        Kabar.dilewati(context)
        let tujuan = ModelContext(try wadahUji())
        try Cadangan.impor(Cadangan.ekspor(context), tujuan)
        let jenis = try tujuan.fetch(FetchDescriptor<Pemberitahuan>()).map(\.jenis.rawValue).sorted()
        #expect(jenis == ["dilewati", "tercatat"])
    }
}
