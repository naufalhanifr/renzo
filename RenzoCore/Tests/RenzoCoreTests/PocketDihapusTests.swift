import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// SE No 89: catatan baru tidak masuk ke Pocket yang dihapus lewat jalur apa pun. Pocket dihapus diperlakukan
/// seperti Pocket kosong. Data karangan.
@MainActor struct PocketDihapusTests {
    let context: ModelContext
    let dihapus: Pocket
    let bank: Pocket
    let tunai: Pocket
    let makan: Kategori

    init() throws {
        context = ModelContext(try wadahUji())
        try RenzoStore.isiAwal(context)
        dihapus = try KelolaPocket.buat(nama: "Dompet Uji", jenis: .ewallet, saldoAwal: 0, aplikasi: ["GoPay"], context)
        bank = try KelolaPocket.buat(nama: "Bank Uji", jenis: .bank, saldoAwal: 500_000, context)
        tunai = try KelolaPocket.buat(nama: "Tunai Uji", jenis: .tunai, saldoAwal: 0, context)
        makan = try #require(
            try context.fetch(FetchDescriptor<Kategori>()).first {
                $0.nama == "Makan di Luar" && $0.jenis == .pengeluaran && $0.bisaDipilih
            })
        context.insert(
            Transaksi(
                jenis: .pengeluaran, nominal: 10_000, judul: "Bayar", tanggal: tgl(2026, 12, 19), pocket: dihapus,
                kategori: makan))
        try context.save()
        try KelolaPocket.hapus(dihapus, context)
        #expect(dihapus.dihapus)
    }

    func kartu(_ jenis: JenisTransaksi, _ pocket: Pocket?, ke tujuan: Pocket? = nil) throws -> PerluDicek {
        let p = PerluDicek(
            sumber: .notifikasi, nominal: 20_000, jenis: jenis, judul: "Uji", tanggal: tgl(2026, 12, 20, 9, 0),
            pocket: pocket, pocketTujuan: tujuan, kategori: jenis == .transfer ? nil : makan)
        context.insert(p)
        try context.save()
        return p
    }

    func jumlahTransaksi() throws -> Int { try context.fetchCount(FetchDescriptor<Transaksi>()) }

    @Test func imporMelepasKaitanKePocketDihapusTanpaMenolakFile() throws {
        // Kaitan basi, seperti dari file cadangan yang dibuat di luar `hapus`.
        context.insert(AplikasiNotifikasi(namaApp: "GoPay", pocket: dihapus))
        context.insert(
            Bills(
                jenis: .bills, nama: "Listrik Uji", nominal: 50_000, jatuhTempoPertama: tgl(2026, 12, 25),
                pocket: dihapus, kategori: makan))
        _ = try kartu(.transfer, dihapus, ke: bank)
        _ = try kartu(.transfer, bank, ke: dihapus)
        // Sambungan app ke Pocket dihapus tidak dipakai mengisi kartu.
        #expect(try Pencatat.namaPocket(app: "GoPay", context).isEmpty)

        try Cadangan.impor(try Cadangan.ekspor(context), context)

        let semua = try context.fetch(FetchDescriptor<Pocket>())
        let pocket = try #require(semua.first { $0.id == dihapus.id })
        let bankBaru = try #require(semua.first { $0.id == bank.id })
        #expect(pocket.dihapus && pocket.transaksi.count == 1)
        #expect(try context.fetchCount(FetchDescriptor<AplikasiNotifikasi>()) == 0)
        #expect(try context.fetch(FetchDescriptor<Bills>()).map { $0.pocket == nil } == [true])
        let kartuBaru = try context.fetch(FetchDescriptor<PerluDicek>())
        #expect(kartuBaru.count == 2)
        #expect(kartuBaru.allSatisfy { $0.pocket?.dihapus != true && $0.pocketTujuan?.dihapus != true })
        #expect(kartuBaru.allSatisfy { $0.pocket === bankBaru || $0.pocketTujuan === bankBaru })
    }

    @Test func konfirmasiMenolakPocketDihapusDanKartunyaTetap() throws {
        let keluar = try kartu(.pengeluaran, dihapus)
        #expect(throws: GalatCatat.pocketKosong) { _ = try Pencatat.konfirmasiGabung(keluar, context) }
        let pindah = try kartu(.transfer, bank, ke: dihapus)
        #expect(throws: GalatCatat.pocketTujuanKosong) { try Pencatat.konfirmasi(pindah, context) }
        let dari = try kartu(.transfer, dihapus, ke: bank)
        #expect(throws: GalatCatat.pocketKosong) { try Pencatat.konfirmasi(dari, context) }
        #expect(try jumlahTransaksi() == 1)
        #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 3)

        // Pemilik memilih lagi; hasil bacanya tidak hilang.
        keluar.pocket = bank
        #expect(try Pencatat.konfirmasi(keluar, context).pocket === bank)
    }

    @Test func kembaliKeTransferTidakMemulihkanPocketDihapus() throws {
        let p = try kartu(.transfer, bank, ke: tunai)
        try Pencatat.ubahJenis(p, menjadi: .pengeluaran, context)
        #expect(p.pocket === bank && p.pocketTujuan == nil)
        // Pembanding: Pocket yang masih ada dipulihkan.
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        #expect(p.pocket === bank && p.pocketTujuan === tunai)

        try Pencatat.ubahJenis(p, menjadi: .pengeluaran, context)
        context.insert(
            Transaksi(
                jenis: .pengeluaran, nominal: 5_000, judul: "Bayar", tanggal: tgl(2026, 12, 19), pocket: tunai,
                kategori: makan))
        try context.save()
        try KelolaPocket.hapus(tunai, context)
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        #expect(p.pocket === bank && p.pocketTujuan == nil)
        #expect(throws: GalatCatat.pocketTujuanKosong) { try Pencatat.konfirmasi(p, context) }
    }

    @Test func tandaiLunasMenolakPocketDihapus() throws {
        let bills = Bills(
            jenis: .bills, nama: "Listrik Uji", nominal: 50_000, jatuhTempoPertama: tgl(2026, 12, 25), pocket: bank,
            kategori: makan)
        context.insert(bills)
        try context.save()
        bills.pocket = dihapus
        #expect(throws: GalatBills.pocketKosong) {
            _ = try KelolaBills.tandaiLunas(bills, jatuhTempo: tgl(2026, 12, 25), tanggal: tgl(2026, 12, 25), context)
        }
        #expect(try jumlahTransaksi() == 1)
    }

    @Test func sesuaikanSaldoDanSplitMenolakPocketDihapus() throws {
        #expect(throws: GalatCatat.pocketKosong) { _ = try KelolaPocket.sesuaikanSaldo(dihapus, menjadi: 1_000, context) }

        let makanMalam = Transaksi(
            jenis: .pengeluaran, nominal: 100_000, judul: "Makan Malam", tanggal: .now - 86_400, pocket: bank,
            kategori: makan)
        context.insert(makanMalam)
        try context.save()
        let ids = [UUID(), UUID()]
        try SplitBill.simpan(
            [
                .init(id: ids[0], nama: "Saya", nominal: 50_000, saya: true),
                .init(id: ids[1], nama: "Budi", nominal: 50_000),
            ], untuk: makanMalam, context)
        #expect(throws: GalatCatat.pocketKosong) { _ = try SplitBill.tandaiSudahBayar(ids[1], ke: dihapus, context) }
        #expect(try jumlahTransaksi() == 2)
        #expect(try SplitBill.tandaiSudahBayar(ids[1], ke: tunai, context).pocket === tunai)
    }
}
