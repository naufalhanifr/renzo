import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Pengingat yang terkirim selagi Renzo tidak dibuka tetap punya baris di halaman Notifikasi.
@MainActor struct KabarJadwalTests {
    let suite = "uji-jadwal-\(UUID().uuidString)"
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank: Pocket
    let tempo = tgl(2026, 12, 20)

    init() throws {
        let context = wadah.mainContext
        try RenzoStore.isiAwal(context)
        bank = try KelolaPocket.buat(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000, context)
    }

    private func bills(_ nama: String = "Iuran Uji") throws -> Bills {
        try KelolaBills.simpan(
            IsianBills(
                jenis: .bills, nama: nama, nominal: 50_000, jatuhTempoPertama: tempo, pocket: bank,
                kategori: try KelolaKategori.penampung(.pengeluaran, context)), context)
    }

    private func jadwalkan(_ waktu: Date) throws {
        let semua = try context.fetch(FetchDescriptor<Bills>())
        Kabar.catatJadwal(Kabar.jadwal(semua, sekarang: waktu), semua, sekarang: waktu)
    }

    private func buka(_ waktu: Date) throws -> [Pemberitahuan] {
        try Kabar.perbarui(context, hariIni: waktu)
        return try context.fetch(FetchDescriptor<Pemberitahuan>(sortBy: [SortDescriptor(\.tanggal)]))
    }

    @Test func baruDibukaDiHariTempoDuaKali() throws {
        try Kabar.$suite.withValue(suite) {
            let a = try bills()
            let b = try bills("Sewa Uji")
            try jadwalkan(tgl(2026, 12, 18))
            _ = try buka(tgl(2026, 12, 20, 10, 0))
            // Jadwal ulang saat app dibuka tidak menghidupkan lagi yang sudah jadi baris.
            try jadwalkan(tgl(2026, 12, 20, 10, 0))
            let baris = try buka(tgl(2026, 12, 20, 11, 0))
            #expect(baris.map(\.jenis) == [.billsBesok, .billsBesok])
            #expect(Set(baris.compactMap(\.sasaran)) == [a.id, b.id] && baris.allSatisfy { !$0.dibaca })
            #expect(baris.allSatisfy { $0.tanggal == tgl(2026, 12, 19, 9, 0) })
        }
    }

    @Test func pertanyaanDanTerlewatSatuBaris() throws {
        try Kabar.$suite.withValue(suite) {
            _ = try bills()
            try jadwalkan(tgl(2026, 12, 18))
            let baris = try buka(tgl(2026, 12, 26))
            #expect(baris.map(\.jenis) == [.billsBesok, .billsTerlewat])
        }
    }

    @Test func dibayarSesudahDitanyaTetapAdaTetapiSudahDibaca() throws {
        try Kabar.$suite.withValue(suite) {
            let b = try bills()
            try jadwalkan(tgl(2026, 12, 18))
            _ = try KelolaBills.tandaiLunas(b, jatuhTempo: tempo, tanggal: tempo, context)
            // Jadwal ulang sesudah pertanyaan H+1 terkirim.
            try jadwalkan(tgl(2026, 12, 21, 12, 0))
            let baris = try buka(tgl(2026, 12, 22))
            #expect(baris.map(\.jenis) == [.billsBesok, .billsTerlewat] && baris.allSatisfy(\.dibaca))
        }
    }

    @Test(arguments: [true, false])
    func ditarikSebelumPengingat(dihapus: Bool) throws {
        try Kabar.$suite.withValue(suite) {
            let b = try bills()
            try jadwalkan(tgl(2026, 12, 18))
            if dihapus {
                try KelolaBills.hapus(b, context)
            } else {
                _ = try KelolaBills.tandaiLunas(b, jatuhTempo: tempo, tanggal: tgl(2026, 12, 18), context)
            }
            try jadwalkan(tgl(2026, 12, 18, 12, 0))
            #expect(try buka(tgl(2026, 12, 20, 10, 0)).isEmpty)
        }
    }

    @Test func billsBaruDiHariTempoTanpaBaris() throws {
        try Kabar.$suite.withValue(suite) {
            _ = try bills()
            try jadwalkan(tgl(2026, 12, 20, 10, 0))
            #expect(try buka(tgl(2026, 12, 20, 11, 0)).isEmpty)
        }
    }
}
