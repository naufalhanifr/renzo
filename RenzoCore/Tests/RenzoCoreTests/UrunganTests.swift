import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@Suite(.serialized) @MainActor struct UrunganTests {
    let context: ModelContext
    let bank: Pocket
    let kategori: Kategori
    let jam = Date.now - 3 * 86_400

    init() throws {
        context = try wadahUji().mainContext
        try RenzoStore.isiAwal(context, penanda: UserDefaults(suiteName: "uji-urungan-\(UUID().uuidString)")!)
        bank = try KelolaPocket.buat(nama: "Bank Uji", jenis: .bank, saldoAwal: 1_000_000, context)
        kategori = try KelolaKategori.buat(nama: "Uji Urungan", jenis: .pengeluaran, ikon: "katLainnya", context)
    }

    private var sub: Kategori { kategori.subAktif[0] }

    /// Seluruh isi store baris per baris, tanpa urutan ambil, ditambah jejak yang tidak ikut cadangan.
    private func potret() throws -> [String] {
        let data = try Cadangan.ekspor(context)
        let isi = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var baris: [String] = []
        for (kunci, nilai) in isi {
            guard let daftar = nilai as? [[String: Any]] else { continue }
            for satu in daftar {
                let teks = try JSONSerialization.data(withJSONObject: satu, options: .sortedKeys)
                baris.append(kunci + String(decoding: teks, as: UTF8.self))
            }
        }
        baris += try context.fetch(FetchDescriptor<Transaksi>()).map { "jejak \($0.id) \($0.jejakOtomatis ?? "-")" }
        return baris.sorted()
    }

    private func bulatBalik(_ hapus: () throws -> Void) throws {
        let sebelum = try potret()
        Urungan.terakhir = nil
        try hapus()
        let urungan = try #require(Urungan.terakhir)
        #expect(try potret() != sebelum)
        try urungan.kembalikan(context)
        #expect(try potret() == sebelum)
        // Kedua kali: sudah ada.
        #expect(throws: GalatUrungan.berubah) { try urungan.kembalikan(context) }
        #expect(try potret() == sebelum)
    }

    private func bayar(_ nominal: Int = 100_000) throws -> Transaksi {
        let t = Transaksi(
            jenis: .pengeluaran, nominal: nominal, judul: "Belanja Uji", tanggal: jam, pocket: bank, kategori: sub)
        context.insert(t)
        try context.save()
        return t
    }

    private func bills() throws -> Bills {
        try KelolaBills.simpan(
            IsianBills(jenis: .bills, nama: "Iuran Uji", nominal: 50_000, jatuhTempoPertama: jam, pocket: bank, kategori: sub),
            context)
    }

    @Test func transaksiDenganRefundDanPenyeimbang() throws {
        let t = try bayar()
        context.insert(
            Transaksi(
                jenis: .refund, nominal: 10_000, judul: "Refund Uji", tanggal: jam, pocket: bank, kategori: sub,
                refundDari: t))
        try context.save()
        try bulatBalik { _ = try Pencatat.hapusTransaksi(t, context) }
        let b = try bills()
        try KelolaPocket.sesuaikanSaldo(bank, menjadi: 900_000, tanggal: jam, context)
        let lunas = try #require(
            try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, termasukDiSaldo: true, context))
        try bulatBalik { _ = try Pencatat.hapusTransaksi(lunas, context) }
        #expect(Hitung.jumlahDibayar(b) == 1)
    }

    @Test(arguments: ["sesuaikan", "serupa", "saldoAwal", "dibayarLagi", "pulih"])
    func transaksiDitolak(kasus: String) throws {
        let b = try bills()
        let t = try #require(try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, context))
        _ = try Pencatat.hapusTransaksi(t, context)
        let urungan = try #require(Urungan.terakhir)
        switch kasus {
        case "sesuaikan": try KelolaPocket.sesuaikanSaldo(bank, menjadi: 1, context)
        case "serupa":
            context.insert(Transaksi(jenis: .pengeluaran, nominal: 50_000, judul: "Lain", tanggal: jam, pocket: bank))
        case "saldoAwal": bank.saldoAwal = 5
        case "dibayarLagi": try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam - 3_600, context)
        default: try Cadangan.impor(try Cadangan.ekspor(context), context)
        }
        try context.save()
        let sebelum = try potret()
        #expect(throws: GalatUrungan.berubah) { try urungan.kembalikan(context) }
        #expect(try potret() == sebelum)
    }

    @Test func hasilBacaDanBiaya() throws {
        let p = PerluDicek(
            sumber: .notifikasi, nominal: 75_000, jenis: .pengeluaran, judul: "Bayar Uji", tanggal: jam, pocket: bank,
            kategori: sub, namaTerbaca: "Uji")
        context.insert(p)
        let biaya = PerluDicek(
            sumber: .notifikasi, nominal: 2_500, jenis: .pengeluaran, judul: "Bayar Admin", tanggal: jam, pocket: bank)
        context.insert(biaya)
        biaya.indukBiaya = p.id
        try context.save()
        try bulatBalik { try Pencatat.lewati(p, context) }
    }

    @Test func billsDanBudget() throws {
        let b = try bills()
        try KelolaBills.tandaiLunas(b, jatuhTempo: jam, tanggal: jam, context)
        try bulatBalik { try KelolaBills.hapus(b, context) }
        try KelolaBudget.atur(sub, nominal: 200_000, context)
        try bulatBalik { try KelolaBudget.atur(sub, nominal: 0, context) }
    }

    @Test func kategoriDanSubnya() throws {
        _ = try bills()
        try KelolaBudget.atur(sub, nominal: 200_000, context)
        context.insert(
            PerluDicek(
                sumber: .notifikasi, nominal: 1_000, jenis: .pengeluaran, judul: "Uji", tanggal: jam, pocket: bank,
                kategori: sub))
        try context.save()
        try bulatBalik { try KelolaKategori.hapus(kategori, context) }
        try KelolaKategori.hapus(kategori, context)
        let urungan = try #require(Urungan.terakhir)
        _ = try KelolaKategori.buat(nama: "Uji Urungan", jenis: .pengeluaran, ikon: "katLainnya", context)
        let sebelum = try potret()
        #expect(throws: GalatUrungan.berubah) { try urungan.kembalikan(context) }
        #expect(try potret() == sebelum)
    }

    @Test func undoHapusSubSesudahNamanyaDipakaiLagi() throws {
        let buku = try KelolaKategori.buatSub(nama: "Uji Buku", di: kategori, ikon: "katLainnya", context)
        try KelolaKategori.hapus(buku, context)
        let urungan = try #require(Urungan.terakhir)
        try KelolaKategori.ubah(sub, nama: "uji buku", ikon: "katLainnya", context)
        #expect(throws: GalatUrungan.berubah) { try urungan.kembalikan(context) }
        #expect(buku.dihapus)
    }

    /// SE No 50.
    @Test func undoBillsSesudahKategorinyaDihapus() throws {
        let b = try bills()
        let id = b.id
        try KelolaBills.hapus(b, context)
        let urungan = try #require(Urungan.terakhir)
        try KelolaKategori.hapus(kategori, context)
        try urungan.kembalikan(context)
        let kembali = try #require(try context.fetch(FetchDescriptor<Bills>()).first { $0.id == id })
        #expect(kembali.kategori === (try KelolaKategori.penampung(.pengeluaran, context)))
    }

    /// SE No 50.
    @Test func undoHapusSubPenampungYangPunyaBills() throws {
        let penampung = try #require(try KelolaKategori.penampung(.pengeluaran, context))
        let b = try bills()
        b.kategori = penampung
        try context.save()
        try bulatBalik {
            try KelolaKategori.hapus(penampung, context)
            #expect(b.kategori !== penampung && b.kategori?.dihapus == false)
        }
    }

    @Test func undoTransaksiSesudahKategorinyaDihapus() throws {
        let t = try bayar()
        let id = t.id
        _ = try Pencatat.hapusTransaksi(t, context)
        let urungan = try #require(Urungan.terakhir)
        let lama = sub
        try KelolaKategori.hapus(kategori, context)
        try urungan.kembalikan(context)
        let kembali = try #require(try context.fetch(FetchDescriptor<Transaksi>()).first { $0.id == id })
        #expect(kembali.kategori === lama && lama.dihapus && kategori.dihapus)
    }

    @Test func pocketDihapusAtauDisembunyikan() throws {
        let lain = try KelolaPocket.buat(nama: "Dompet Uji", jenis: .ewallet, saldoAwal: 0, context)
        try KelolaPocket.aturAplikasi(["DANA"], untuk: lain, context)
        let b = try bills()
        b.pocket = lain
        context.insert(
            PerluDicek(sumber: .notifikasi, nominal: 1_000, jenis: .pengeluaran, judul: "Uji", tanggal: jam, pocket: lain))
        try context.save()
        try bulatBalik { try KelolaPocket.sembunyikan(lain, context) }
        try bulatBalik { _ = try KelolaPocket.hapus(lain, context) }
        let lagi = try #require(
            try context.fetch(FetchDescriptor<Pocket>()).first { $0.nama == "Dompet Uji" })
        _ = try KelolaPocket.hapus(lagi, context)
        let urungan = try #require(Urungan.terakhir)
        _ = try KelolaPocket.buat(nama: "dompet uji", jenis: .ewallet, saldoAwal: 0, context)
        #expect(throws: GalatUrungan.berubah) { try urungan.kembalikan(context) }
    }

    /// Keputusan pemilik 2026-12-31: Pocket ber-Transaksi ditandai Dihapus; Undo mengembalikan semuanya.
    @Test func pocketBerTransaksiDitandaiDihapus() throws {
        let lain = try KelolaPocket.buat(nama: "Dompet Uji", jenis: .ewallet, saldoAwal: 5_000, context)
        try KelolaPocket.aturAplikasi(["DANA"], untuk: lain, context)
        let b = try bills()
        b.pocket = lain
        context.insert(
            PerluDicek(sumber: .notifikasi, nominal: 1_000, jenis: .pengeluaran, judul: "Uji", tanggal: jam, pocket: lain))
        let t = Transaksi(jenis: .pengeluaran, nominal: 2_000, judul: "Belanja Uji", tanggal: jam, pocket: lain, kategori: sub)
        context.insert(t)
        try context.save()
        // Total Saldo tidak berubah karena hapus atau Undo-nya: yang tampil tetap dihitung.
        let total = Hitung.saldoTotal([bank, lain])
        #expect(total == Hitung.saldo(bank) + 3_000)
        try bulatBalik {
            let terhapus = try KelolaPocket.hapus(lain, context)
            #expect(terhapus)
            #expect(lain.dihapus && !lain.disembunyikan && !lain.bisaDipilih && lain.aplikasi.isEmpty && b.pocket == nil)
            #expect(t.pocket === lain && Hitung.saldoTotal([bank, lain]) == total)
        }
        #expect(lain.bisaDipilih && Hitung.saldoTotal([bank, lain]) == total)
        // Yang disembunyikan tetap tidak dihitung, dan Undo mengembalikannya ke Pocket Disembunyikan.
        try KelolaPocket.sembunyikan(lain, context)
        let tersembunyi = Hitung.saldoTotal([bank, lain])
        #expect(tersembunyi == Hitung.saldo(bank))
        try bulatBalik {
            _ = try KelolaPocket.hapus(lain, context)
            #expect(lain.dihapus && lain.disembunyikan && Hitung.saldoTotal([bank, lain]) == tersembunyi)
        }
        #expect(lain.disembunyikan && !lain.dihapus && Hitung.saldoTotal([bank, lain]) == tersembunyi)
        // Nama boleh dipakai lagi; Undo ditolak selama namanya dipakai Pocket lain.
        try KelolaPocket.hapus(lain, context)
        let urungan = try #require(Urungan.terakhir)
        _ = try KelolaPocket.buat(nama: "dompet uji", jenis: .ewallet, saldoAwal: 0, context)
        #expect(throws: GalatUrungan.berubah) { try urungan.kembalikan(context) }
    }

    /// Satu app untuk dua Pocket (Mandiri dan Jago).
    @Test(arguments: [(0, false), (1, false), (0, true), (1, true)])
    func appYangJugaDipakaiPocketLain(ke: Int, sembunyikan: Bool) throws {
        let dua = try ["Uji Satu", "Uji Dua"].map {
            try KelolaPocket.buat(nama: $0, jenis: .ewallet, saldoAwal: 0, context)
        }
        for p in dua { try KelolaPocket.aturAplikasi(["DANA"], untuk: p, context) }
        try bulatBalik {
            if sembunyikan {
                try KelolaPocket.sembunyikan(dua[ke], context)
            } else {
                _ = try KelolaPocket.hapus(dua[ke], context)
            }
        }
    }

    @Test func appDisambungkanKePocketLainSesudahDihapus() throws {
        let lama = try KelolaPocket.buat(nama: "Uji Lama", jenis: .ewallet, saldoAwal: 0, context)
        try KelolaPocket.aturAplikasi(["DANA"], untuk: lama, context)
        _ = try KelolaPocket.hapus(lama, context)
        let urungan = try #require(Urungan.terakhir)
        let baru = try KelolaPocket.buat(nama: "Uji Baru", jenis: .ewallet, saldoAwal: 0, context)
        try KelolaPocket.aturAplikasi(["DANA"], untuk: baru, context)
        try urungan.kembalikan(context)
        let apps = try context.fetch(FetchDescriptor<AplikasiNotifikasi>())
        #expect(apps.map(\.app) == ["DANA", "DANA"])
        #expect(Set(apps.compactMap { $0.pocket?.nama }) == ["Uji Lama", "Uji Baru"])
    }

    @Test func pengenalPocket() throws {
        try PengenalPocket.$suite.withValue("uji-urungan-pengenal-\(UUID().uuidString)") {
            PengenalPocket.ingat("Kantong Uji", app: "Jago", bank)
            PengenalPocket.hapus("Kantong Uji", app: "Jago", bank)
            #expect(PengenalPocket.daftar(bank).isEmpty)
            try #require(Urungan.terakhir).kembalikan(context)
            #expect(PengenalPocket.daftar(bank).map(\.pengenal) == ["Kantong Uji"])
        }
    }
}
