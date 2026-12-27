import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Data karangan.
@MainActor
struct SplitMasukTests {
    private static let app = "Livin' by Mandiri"

    struct Isi {
        let context: ModelContext
        let bank: Pocket
        let makan: Transaksi
        let ids: [UUID]
    }

    private func isi(_ teman: [(String, Int)] = [("Budi", 25_000), ("Citra", 25_000)]) throws -> Isi {
        let context = try wadahUji().mainContext
        try RenzoStore.isiAwal(context)
        let bank = Pocket(nama: "Mandiri", jenis: .bank, saldoAwal: 500_000)
        context.insert(bank)
        var terpakai: Set<String> = []
        context.insert(AplikasiNotifikasi.baris(Self.app, bank, terpakai: &terpakai))
        let makan = Transaksi(
            jenis: .pengeluaran, nominal: 100_000, judul: "Makan Malam", tanggal: .now - 86_400, pocket: bank,
            sumber: .manual)
        context.insert(makan)
        let ids = teman.map { _ in UUID() }
        let sisa = 100_000 - teman.reduce(0) { $0 + $1.1 }
        try SplitBill.simpan(
            [.init(nama: "Saya", nominal: sisa, saya: true)]
                + zip(ids, teman).map { .init(id: $0, nama: $1.0, nominal: $1.1) }, untuk: makan, context)
        return Isi(context: context, bank: bank, makan: makan, ids: ids)
    }

    private func masuk(_ d: Isi, _ nama: String, _ nominal: String, detik: Double = 0) throws -> PerluDicek {
        let isi = "Kamu menerima transfer Rp\(nominal) dari \(nama)"
        let hasil = try #require(
            Pembaca.baca(judul: "Transfer Masuk", isi: isi, app: Self.app, diterima: .now + detik))
        let dicatat = try Pencatat.catatOtomatis(hasil, judul: "Transfer Masuk", isi: isi, app: Self.app, d.context)
        switch try #require(dicatat.first) {
        case .butuhKartu(let p), .perluDicek(let p): return p
        }
    }

    private func status(_ d: Isi) throws -> [StatusBagian?] {
        try #require(SplitBill.ringkasan(d.makan, SplitBill.bagian(d.makan))).orang.dropFirst().map(\.status)
    }

    @Test func namaDanNominalCocokSatuOrangDisiapkanTetapiBelumDihitung() throws {
        let d = try isi()
        let p = try masuk(d, "BUDI SANTOSO", "25.000")
        #expect(p.jenis == .refund && p.refundDari === d.makan && p.judul == "Budi bayar Split Bill")
        #expect(try SplitBill.barisOrang(p, d.context) == .terpilih("Budi"))
        #expect(try status(d) == [.belumBayar, .belumBayar])
        try Pencatat.konfirmasi(p, d.context)
        #expect(try status(d) == [.lunas, .belumBayar])
        #expect(Hitung.saldo(d.bank) == 425_000)
    }

    @Test func nominalSajaAtauNamaSajaMenungguDipilih() throws {
        let d = try isi()
        let asing = try masuk(d, "DODI UJI", "25.000")
        #expect(asing.jenis == .pemasukan)
        #expect(try SplitBill.barisOrang(asing, d.context) == .kosong)

        let beda = try masuk(d, "CITRA LESTARI", "10.000", detik: 600)
        #expect(beda.jenis == .pemasukan)
        #expect(try SplitBill.barisOrang(beda, d.context) == .kosong)
        #expect(try SplitBill.calonOrang(beda, d.context).first?.nama == "Citra")

        let lain = try masuk(d, "EKA UJI", "7.000", detik: 1_200)
        #expect(try SplitBill.barisOrang(lain, d.context) == nil)

        let semula = asing.kategori?.id
        try SplitBill.pilihOrang(d.ids[1], untuk: asing, d.context)
        #expect(asing.jenis == .refund && asing.judul == "Citra bayar Split Bill")
        try SplitBill.pilihOrang(nil, untuk: asing, d.context)
        #expect(asing.jenis == .pemasukan && asing.refundDari == nil && asing.judul == "Transfer dari Dodi Uji")
        #expect(asing.kategori?.id == semula)
        #expect(d.ids.indices.allSatisfy { SplitBill.bagian(d.makan)[$0 + 1].pembayaran.isEmpty })
    }

    /// No 235: hapus Pengeluarannya selagi kartu pembayaran menunggu, lalu Undo.
    @Test func hapusPengeluaranMelepasKartuMenungguDanUndoMemulihkanSplit() throws {
        let d = try isi()
        let budi = try masuk(d, "BUDI SANTOSO", "25.000")
        let citra = try masuk(d, "CITRA LESTARI", "25.000", detik: 600)
        NamaDiketik.tandai(citra.id)
        citra.judul = "Ketikan Uji"
        _ = try Pencatat.hapusTransaksi(d.makan, d.context)
        for p in [budi, citra] { #expect(p.jenis == .pemasukan && p.refundDari == nil) }
        #expect(budi.judul == "Transfer dari Budi Santoso" && citra.judul == "Ketikan Uji")
        #expect(try SplitBill.barisOrang(budi, d.context) == nil)

        try Urungan.terakhir?.kembalikan(d.context)
        let makan = try #require(
            try d.context.fetch(FetchDescriptor<Transaksi>()).first { $0.judul == "Makan Malam" })
        #expect(SplitBill.bagian(makan).map(\.nama) == ["Saya", "Budi", "Citra"])
        #expect(SplitBill.bagian(makan).allSatisfy { $0.pembayaran.isEmpty })
        #expect(budi.jenis == .pemasukan && budi.refundDari == nil)
        #expect(try SplitBill.barisOrang(budi, d.context) == .kosong)
    }

    @Test func gantiJenisMelepasKlaimDanJudulnya() throws {
        let d = try isi()
        let p = try masuk(d, "BUDI SANTOSO", "25.000")
        try Pencatat.ubahJenis(p, menjadi: .pemasukan, d.context)
        #expect(p.judul == "Transfer dari Budi Santoso" && SplitBill.bagian(d.makan)[1].pembayaran.isEmpty)
    }

    @Test func duaOrangDikenaliBukanMiripYangSamaTetapMirip() throws {
        let d = try isi()
        let budi = try masuk(d, "BUDI SANTOSO", "25.000")
        let citra = try masuk(d, "CITRA LESTARI", "25.000", detik: 60)
        #expect(try Pencatat.miripMenunggu(citra, d.context) == nil)
        try Pencatat.konfirmasi(budi, d.context)
        #expect(try Pencatat.mirip(citra, d.context) == nil)
        // Kabar yang sama dari app lain: Budi sudah lunas, jadi datang sebagai Pemasukan dan ditanyakan.
        let lagi = try masuk(d, "BUDI SANTOSO", "25.000", detik: 90)
        #expect(lagi.jenis == .pemasukan)
        #expect(try Pencatat.mirip(lagi, d.context) != nil)
    }

    @Test func kabarKeduaSelagiKartuPertamaMenungguTetapMirip() throws {
        let d = try isi()
        _ = try masuk(d, "BUDI SANTOSO", "25.000")
        let asing = try masuk(d, "DODI UJI", "25.000", detik: 60)
        #expect(try Pencatat.miripMenunggu(asing, d.context) != nil)
    }

    @Test func uangYangDipecahDibandingkanUtuh() throws {
        let d = try isi([("Budi", 25_000), ("Citra", 30_000)])
        let utuh = Transaksi(
            jenis: .pemasukan, nominal: 55_000, judul: "Transfer Masuk", tanggal: .now, pocket: d.bank,
            sumber: .manual)
        d.context.insert(utuh)
        try d.context.save()
        try SplitBill.sambungkan(utuh, orang: d.ids, d.context)
        let susulan = try masuk(d, "BUDI SANTOSO", "55.000", detik: 30)
        #expect(try Pencatat.mirip(susulan, d.context) === utuh)
    }

    @Test func hapusSplitMengembalikanKartuYangMenunggu() throws {
        let d = try isi()
        let p = try masuk(d, "BUDI SANTOSO", "25.000")
        try SplitBill.hapus(d.makan, d.context)
        #expect(p.jenis == .pemasukan && p.refundDari == nil)
    }

    @Test func cocokJugaDenganJadwalPemasukanTidakDitebak() throws {
        let d = try isi()
        d.context.insert(
            Bills(
                jenis: .pemasukan, nama: "Budi Santoso", nominal: 25_000, jatuhTempoPertama: .now, pocket: d.bank,
                kategori: nil))
        try d.context.save()
        let p = try masuk(d, "BUDI SANTOSO", "25.000")
        #expect(p.jenis == .pemasukan)
        #expect(try SplitBill.barisOrang(p, d.context) == .kosong)
    }
}
