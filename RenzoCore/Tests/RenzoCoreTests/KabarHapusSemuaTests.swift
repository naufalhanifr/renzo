import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// No 261, PRD §4.7 "Hapus semua": hanya baris halaman Notifikasi. Yang dihapus tidak dibuat ulang, termasuk pengingat
/// dan pertanyaan Bills; kabar sesudahnya tetap masuk.
@MainActor struct KabarHapusSemuaTests {
    let suite = "uji-hapus-\(UUID().uuidString)"
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank: Pocket

    init() throws {
        let context = wadah.mainContext
        try RenzoStore.isiAwal(context)
        bank = try KelolaPocket.buat(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000, context)
    }

    private func buka(_ waktu: Date) throws -> [Pemberitahuan] {
        try Kabar.perbarui(context, hariIni: waktu)
        return try context.fetch(FetchDescriptor<Pemberitahuan>(sortBy: [SortDescriptor(\.tanggal)]))
    }

    @Test func pengingatBillsTidakDibuatUlang() throws {
        try Kabar.$suite.withValue(suite) {
            let b = try KelolaBills.simpan(
                IsianBills(
                    jenis: .bills, nama: "Iuran Uji", nominal: 50_000, jatuhTempoPertama: tgl(2026, 12, 20),
                    pocket: bank, kategori: try KelolaKategori.penampung(.pengeluaran, context)), context)
            let semua = [b]
            Kabar.catatJadwal(Kabar.jadwal(semua, sekarang: tgl(2026, 12, 18)), semua, sekarang: tgl(2026, 12, 18))
            #expect(try buka(tgl(2026, 12, 26)).map(\.jenis) == [.billsBesok, .billsTerlewat])

            try Kabar.hapusSemua(context, sekarang: tgl(2026, 12, 26, 8, 0))
            #expect(try buka(tgl(2026, 12, 26, 12, 0)).isEmpty)
            #expect(try buka(tgl(2026, 12, 30)).isEmpty)
            #expect(try context.fetchCount(FetchDescriptor<Bills>()) == 1)

            // Jatuh tempo berikutnya: pengingat H-1 yang baru tetap masuk; Terlewat 20 Des tidak kembali.
            let baru = try buka(tgl(2027, 1, 19, 10, 0))
            #expect(baru.map(\.jenis) == [.billsBesok])
            #expect(baru.map(\.tanggal) == [tgl(2027, 1, 19, 9, 0)])
        }
    }

    private func kartu(_ dibuat: Date) -> PerluDicek {
        let p = PerluDicek(
            sumber: .notifikasi, nominal: 25_000, jenis: .pengeluaran, judul: "Uji", tanggal: dibuat, pocket: bank,
            kategori: nil, namaTerbaca: nil)
        p.dibuat = dibuat
        context.insert(p)
        return p
    }

    @Test func perluDicekTetapAdaBarisnyaTidakKembali() throws {
        try Kabar.$suite.withValue(suite) {
            let awal = tgl(2026, 12, 26, 10, 0)
            _ = kartu(awal)
            try context.save()
            let nanti = awal + Pencatat.selangMirip + 60
            #expect(try buka(nanti).map(\.jenis) == [.perluDicek])

            try Kabar.hapusSemua(context, sekarang: nanti)
            #expect(try buka(nanti + 3600).isEmpty)
            #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 1)

            let lain = kartu(nanti + 7200)
            try context.save()
            let baris = try buka(nanti + 7200 + Pencatat.selangMirip + 60)
            #expect(baris.map(\.jenis) == [.perluDicek] && baris.map(\.sasaran) == [lain.id])
        }
    }

    @Test func tercatatSesudahHapusTetapMasuk() throws {
        try Kabar.$suite.withValue(suite) {
            Kabar.dilewati(context, sekarang: tgl(2026, 12, 26, 9, 0))
            try Kabar.hapusSemua(context, sekarang: tgl(2026, 12, 26, 10, 0))
            #expect(try context.fetchCount(FetchDescriptor<Pemberitahuan>()) == 0)
            Kabar.dilewati(context, sekarang: tgl(2026, 12, 26, 11, 0))
            #expect(try context.fetchCount(FetchDescriptor<Pemberitahuan>()) == 1)
        }
    }

    /// SE No 88: jam yang sempat dimajukan tidak menahan kabar lebih dari sampai besok, dan batasnya hilang saat
    /// cadangan dipulihkan.
    @Test func batasPalingJauhAwalBesok() throws {
        try Kabar.$suite.withValue(suite) {
            let jauh = Pemberitahuan(jenis: .dilewati, judul: "Uji", isi: "Uji", tanggal: tgl(2100, 1, 1))
            context.insert(jauh)
            try context.save()
            try Kabar.hapusSemua(context, sekarang: tgl(2026, 12, 26, 10, 0))
            #expect(Kabar.dihapusSampai == tgl(2026, 12, 26, 10, 0))
            try Kabar.hapusSemua(context, sekarang: tgl(2100, 1, 1))
            try Kabar.hapusSemua(context, sekarang: tgl(2026, 12, 26, 11, 0))
            #expect(Kabar.dihapusSampai == tgl(2026, 12, 27))
            Kabar.lupakanBelum()
            #expect(Kabar.dihapusSampai == .distantPast)
        }
    }

    /// Ditekan sebelum 09.00: pengingat bertanggal 09.00 yang sudah ada tidak kembali, tetapi Perlu Dicek dan pengingat
    /// Bills lain yang datang sesudahnya tetap masuk (PRD §4.7).
    @Test func kabarSesudahHapusSebelumJamSembilanTetapMasuk() throws {
        try Kabar.$suite.withValue(suite) {
            let kategori = try KelolaKategori.penampung(.pengeluaran, context)
            let lama = try KelolaBills.simpan(
                IsianBills(
                    jenis: .bills, nama: "Iuran Lama", nominal: 50_000, jatuhTempoPertama: tgl(2026, 12, 27),
                    pocket: bank, kategori: kategori), context)
            let awal = try buka(tgl(2026, 12, 26, 7, 0))
            #expect(awal.map(\.jenis) == [.billsBesok] && awal.map(\.sasaran) == [lama.id])
            #expect(awal.map(\.tanggal) == [tgl(2026, 12, 26, 9, 0)])

            try Kabar.hapusSemua(context, sekarang: tgl(2026, 12, 26, 7, 30))
            let baru = try KelolaBills.simpan(
                IsianBills(
                    jenis: .bills, nama: "Iuran Baru", nominal: 60_000, jatuhTempoPertama: tgl(2026, 12, 27),
                    pocket: bank, kategori: kategori), context)
            let p = kartu(tgl(2026, 12, 26, 7, 35))
            try context.save()
            let baris = try buka(tgl(2026, 12, 26, 7, 45))
            #expect(Set(baris.compactMap(\.sasaran)) == [baru.id, p.id])
            #expect(try buka(tgl(2026, 12, 26, 10, 0)).count == 2)
        }
    }
}
