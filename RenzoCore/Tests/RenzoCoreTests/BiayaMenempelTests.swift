import Foundation
import RenzoCore
import SwiftData
import Testing

@MainActor struct BiayaMenempelTests {
    let context: ModelContext
    let pocket: Pocket

    init() throws {
        context = ModelContext(try wadahUji())
        try RenzoStore.isiAwal(context)
        pocket = try KelolaPocket.buat(nama: "Tunai", jenis: .tunai, saldoAwal: 1_000_000, context)
    }

    /// Hasil baca utama dengan biaya yang menempel, tanpa melewati Pembaca.
    func pasang() throws -> (utama: PerluDicek, biaya: PerluDicek) {
        let lainnya = try KelolaKategori.penampung(.pengeluaran, context)
        let utama = PerluDicek(
            sumber: .notifikasi, nominal: 50_000, jenis: .pengeluaran, judul: "Bayar Uji", tanggal: tgl(2026, 12, 19),
            pocket: nil, kategori: lainnya)
        let biaya = PerluDicek(
            sumber: .notifikasi, nominal: 2_500, jenis: .pengeluaran, judul: "Bayar Admin", tanggal: tgl(2026, 12, 19),
            pocket: nil, kategori: nil)
        context.insert(utama)
        context.insert(biaya)
        biaya.indukBiaya = utama.id
        try context.save()
        return (utama, biaya)
    }

    func semua<T: PersistentModel>(_: T.Type) throws -> [T] { try context.fetch(FetchDescriptor<T>()) }

    @Test func tidakTampilSendiriDanTercatatBersama() throws {
        let p = try pasang()
        #expect(Pencatat.tampil(try semua(PerluDicek.self)).map(\.id) == [p.utama.id])
        p.utama.pocket = pocket
        try Pencatat.konfirmasi(p.utama, context)
        #expect(try semua(Transaksi.self).map(\.nominal).sorted() == [2_500, 50_000])
        #expect(try semua(Transaksi.self).allSatisfy { $0.pocket === pocket && $0.kategori != nil })
        #expect(try semua(PerluDicek.self).isEmpty)
    }

    @Test func gagalKonfirmasiTidakMencatatBiaya() throws {
        let p = try pasang()
        #expect(throws: GalatCatat.pocketKosong) { try Pencatat.konfirmasi(p.utama, context) }
        #expect(try semua(Transaksi.self).isEmpty)
    }

    @Test func hapusUtamaMenghapusKeduanya() throws {
        let p = try pasang()
        try Pencatat.lewati(p.utama, context)
        #expect(try semua(PerluDicek.self).isEmpty)
    }

    /// QA No 145: biaya admin selalu senominal.
    @Test func duaTransferBerturutTurutMencatatDuaBiaya() throws {
        for menit in [0.0, 2] {
            let p = try pasang()
            p.utama.pocket = pocket
            p.utama.tanggal += menit * 60
            p.biaya.tanggal += menit * 60
            try Pencatat.konfirmasi(p.utama, context)
        }
        #expect(try semua(Transaksi.self).filter { $0.nominal == 2_500 }.count == 2)
        #expect(try semua(PerluDicek.self).isEmpty)
    }

    /// PO No 146: hanya catatan biaya yang menahan, dan yang ditahan disebut.
    @Test(arguments: [("Bayar Parkir", false), ("Bayar Admin", true)])
    func hanyaCatatanBiayaYangMenahan(judul: String, ditahan: Bool) throws {
        context.insert(
            Transaksi(jenis: .pengeluaran, nominal: 2_500, judul: judul, tanggal: tgl(2026, 12, 19), pocket: pocket))
        try context.save()
        let p = try pasang()
        p.utama.pocket = pocket
        let t = try Pencatat.konfirmasi(p.utama, context)
        #expect(try semua(Transaksi.self).count == (ditahan ? 2 : 3))
        let isi = try Pencatat.ringkasanHasil(t, context)
        #expect(isi.hasSuffix(ditahan ? "Biaya admin perlu dicek" : "Biaya admin Rp 2.500"))
    }

    @Test func subBertandaAdminMenahanWalauJudulnyaLain() throws {
        let admin = try KelolaKategori.buat(
            nama: "Potongan", jenis: .pengeluaran, ikon: "katLainnya", sub: ["Bank"], context)
        let sub = try #require(admin.subAktif.first)
        sub.tanda = "admin"
        context.insert(
            Transaksi(
                jenis: .pengeluaran, nominal: 2_500, judul: "Potongan Bulanan", tanggal: tgl(2026, 12, 19),
                pocket: pocket, kategori: sub))
        try context.save()
        let p = try pasang()
        p.utama.pocket = pocket
        try Pencatat.konfirmasi(p.utama, context)
        #expect(try semua(PerluDicek.self).map(\.id) == [p.biaya.id])
    }

    @Test func biayaYangMiripTetapMenunggu() throws {
        context.insert(
            Transaksi(jenis: .pengeluaran, nominal: 2_500, judul: "Bayar Admin", tanggal: tgl(2026, 12, 19), pocket: pocket))
        try context.save()
        let p = try pasang()
        p.utama.pocket = pocket
        try Pencatat.konfirmasi(p.utama, context)
        #expect(try semua(Transaksi.self).count == 2)
        #expect(Pencatat.tampil(try semua(PerluDicek.self)).map(\.id) == [p.biaya.id])
    }

    /// SE No 49: "Admin" yang dibuat lagi tidak bertanda, tetapi catatannya tetap menahan biaya.
    @Test func adminBuatanBaruMenahanBiaya() throws {
        let lama = try #require(try semua(Kategori.self).first { $0.tanda == "admin" })
        let induk = try #require(lama.induk)
        try KelolaKategori.hapus(lama, context)
        let baru = try KelolaKategori.buatSub(nama: "Admin", di: induk, ikon: "katLainnya", context)
        context.insert(
            Transaksi(
                jenis: .pengeluaran, nominal: 2_500, judul: "Biaya Transfer", tanggal: tgl(2026, 12, 19),
                pocket: pocket, kategori: baru))
        try context.save()
        let p = try pasang()
        p.utama.pocket = pocket
        try Pencatat.konfirmasi(p.utama, context)
        #expect(try semua(Transaksi.self).filter { $0.nominal == 2_500 }.count == 1)
    }

    /// "Lainnya" yang dibuat lagi di Kategori "Lainnya" tetap paling bawah.
    @Test func lainnyaBuatanBaruTetapPalingBawah() throws {
        let lama = try #require(try KelolaKategori.penampung(.pengeluaran, context))
        let induk = try #require(lama.induk)
        try KelolaKategori.hapus(lama, context)
        let baru = try KelolaKategori.buatSub(nama: "Lainnya", di: induk, ikon: "katLainnya", context)
        _ = try KelolaKategori.buatSub(nama: "Uji Bawah", di: induk, ikon: "katLainnya", context)
        context.insert(
            Transaksi(
                jenis: .pengeluaran, nominal: 1_000, judul: "Uji", tanggal: tgl(2026, 12, 19), pocket: pocket,
                kategori: baru))
        try context.save()
        #expect(DaftarPilihan.kategori(induk.subAktif, terpilih: nil).isi.last === baru)
    }
}
