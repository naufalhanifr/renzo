import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Data karangan.
@MainActor
struct SplitCadanganTests {
    private func isian(_ context: ModelContext) throws -> (Transaksi, [BagianSplit]) {
        try RenzoStore.isiAwal(context)
        let pocket = Pocket(nama: "Tunai Uji", jenis: .tunai)
        context.insert(pocket)
        let makan = Transaksi(
            jenis: .pengeluaran, nominal: 100_000, judul: "Makan Malam", tanggal: .now, pocket: pocket, sumber: .manual)
        context.insert(makan)
        let bagian = [
            BagianSplit(transaksi: makan.id, nama: "Saya", nominal: 50_000, saya: true, urutan: 0),
            BagianSplit(transaksi: makan.id, nama: "Budi", nominal: 50_000, saya: false, urutan: 1),
        ]
        bagian.forEach(context.insert)
        bagian[1].pembayaran = [UUID()]
        bagian[1].diikhlaskan = true
        context.insert(StrukSplit(transaksi: makan.id, pesanan: Data(#"{"item":[]}"#.utf8)))
        try context.save()
        return (makan, bagian)
    }

    private func json(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func cadanganVersi6MemuatSplitDanBisaDipulihkan() throws {
        let asal = try wadahUji().mainContext
        let (_, bagian) = try isian(asal)
        let data = try Cadangan.ekspor(asal)
        #expect(try json(data)["versi"] as? Int == 6)

        let tujuan = try wadahUji().mainContext
        _ = try isian(tujuan)
        try Cadangan.impor(data, tujuan)
        let pulih = try tujuan.fetch(FetchDescriptor<BagianSplit>(sortBy: [SortDescriptor(\.urutan)]))
        #expect(pulih.map(\.id) == bagian.map(\.id))
        #expect(pulih[1].pembayaran == bagian[1].pembayaran)
        #expect(pulih[1].diikhlaskan)
        #expect(try tujuan.fetch(FetchDescriptor<StrukSplit>()).map(\.pesanan) == [Data(#"{"item":[]}"#.utf8)])
    }

    @Test func splitTanpaTransaksiTidakDiekspor_lalu_dibersihkanSaatDibukaLagi() throws {
        let context = try wadahUji().mainContext
        let (makan, _) = try isian(context)
        context.delete(makan)
        try context.save()

        let file = try json(Cadangan.ekspor(context))
        #expect(file["split"] == nil && file["struk"] == nil)
        #expect((file["versi"] as? Int ?? 0) < 6)
        // Masih ada di store selagi Undo bisa memakainya.
        #expect(try context.fetchCount(FetchDescriptor<BagianSplit>()) == 2)

        try RenzoStore.isiAwal(context)
        #expect(try context.fetchCount(FetchDescriptor<BagianSplit>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<StrukSplit>()) == 0)
    }

    @Test func fileSplitYangRusakDitolak() throws {
        let context = try wadahUji().mainContext
        _ = try isian(context)
        var file = try json(Cadangan.ekspor(context))
        var split = try #require(file["split"] as? [[String: Any]])
        split[0]["transaksi"] = UUID().uuidString
        file["split"] = split
        let data = try JSONSerialization.data(withJSONObject: file)
        #expect(throws: GalatCadangan.rusak) { try Cadangan.impor(data, context) }
        #expect(try context.fetchCount(FetchDescriptor<BagianSplit>()) == 2)
    }
}

/// Data karangan.
@MainActor
struct SplitCadanganWajarTests {
    /// No 79: satu aturan dilanggar per kasus, semuanya ditolak tanpa mengubah store.
    @Test func splitYangTidakMasukAkalDitolak() throws {
        let context = try wadahUji().mainContext
        try RenzoStore.isiAwal(context)
        let pocket = Pocket(nama: "Tunai Uji", jenis: .tunai)
        context.insert(pocket)
        let makan = Transaksi(
            jenis: .pengeluaran, nominal: 90_000, judul: "Makan", tanggal: .now, pocket: pocket, sumber: .manual)
        context.insert(makan)
        try SplitBill.simpan(
            [
                .init(nama: "Saya", nominal: 30_000, saya: true), .init(nama: "Ani", nominal: 30_000),
                .init(nama: "Budi", nominal: 30_000),
            ], untuk: makan, context)
        let asli = try Cadangan.ekspor(context)
        try Cadangan.impor(asli, context)

        let id = UUID().uuidString
        let kasus: [(String, (inout [[String: Any]]) -> Void)] = [
            ("pembayaran dua orang", { $0[1]["pembayaran"] = [id]; $0[2]["pembayaran"] = [id] }),
            ("pembayaran dua kali", { $0[1]["pembayaran"] = [id, id] }),
            ("tanpa Saya", { $0[0]["saya"] = false }),
            ("dua Saya", { $0[1]["saya"] = true }),
            ("satu orang", { $0 = [$0[0]]; $0[0]["nominal"] = 90_000 }),
            ("nama kosong", { $0[1]["nama"] = "  " }),
            ("nama kembar", { $0[2]["nama"] = "ANI " }),
            ("bagian teman nol", { $0[1]["nominal"] = 0; $0[2]["nominal"] = 60_000 }),
            ("jumlah tidak sama", { $0[1]["nominal"] = 29_999 }),
        ]
        for (nama, rusak) in kasus {
            var file = try #require(try JSONSerialization.jsonObject(with: asli) as? [String: Any])
            var split = try #require(file["split"] as? [[String: Any]])
            split.sort { ($0["urutan"] as? Int ?? 0) < ($1["urutan"] as? Int ?? 0) }
            rusak(&split)
            file["split"] = split
            let data = try JSONSerialization.data(withJSONObject: file)
            #expect(throws: GalatCadangan.rusak, "\(nama)") { try Cadangan.impor(data, context) }
        }
        #expect(try context.fetchCount(FetchDescriptor<BagianSplit>()) == 3)
    }

    /// Syarat utama No 79: apa pun urutan tindakan di app, cadangannya sendiri selalu diterima.
    @Test func cadanganBuatanAppSelaluDiterima() throws {
        var benih: UInt64 = 79
        func acak(_ n: Int) -> Int {
            benih = benih &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((benih >> 33) % UInt64(max(n, 1)))
        }
        // Simpan, bayar, dan sambungkan diberi bobot lebih.
        let tindakan = [0, 0, 1, 1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 5, 5, 6, 7, 8, 9, 10, 11, 11, 11]
        var menunggu = 0
        var dibayar = 0
        for putaran in 0..<24 {
            let context = try wadahUji().mainContext
            try RenzoStore.isiAwal(context)
            context.insert(Pocket(nama: "Tunai Uji", jenis: .tunai))
            try context.save()
            for langkah in 0..<60 {
                // Memulihkan cadangan mengganti semua objek, jadi Pocket dibaca lagi.
                let pocket = try #require(try context.fetch(FetchDescriptor<Pocket>()).first { $0.nama == "Tunai Uji" })
                let trx = try context.fetch(FetchDescriptor<Transaksi>(sortBy: [SortDescriptor(\.dibuat)]))
                let keluar = trx.filter { $0.jenis == .pengeluaran }
                let masuk = trx.filter { $0.jenis == .pemasukan }
                let bayaran = trx.filter { $0.jenis == .refund }
                let teman = try context.fetch(FetchDescriptor<BagianSplit>(sortBy: [SortDescriptor(\.dibuat)]))
                    .filter { !$0.saya }
                // Tindakan yang ditolak app (GalatSplit, GalatCatat) memang bagian ujinya.
                switch tindakan[acak(tindakan.count)] {
                case 0:
                    let t = Transaksi(
                        jenis: acak(2) == 0 ? .pengeluaran : .pemasukan, nominal: 1_000 * (1 + acak(90)),
                        judul: "Uji", tanggal: .now, pocket: pocket, sumber: .manual)
                    context.insert(t)
                    try context.save()
                case 1 where !keluar.isEmpty:
                    let t = keluar[acak(keluar.count)]
                    let lama = SplitBill.bagian(t)
                    let total = acak(3) == 0 ? t.nominal + 1_000 : t.nominal
                    let banyak = 2 + acak(3)
                    let isi = SplitBill.bagiRata(total: total, orang: banyak).enumerated().map { i, n in
                        IsiBagian(
                            id: i < lama.count && acak(12) > 0 ? lama[i].id : UUID(),
                            nama: ["Saya", "Ani", "Budi", "Citra", "Dodi"][i], nominal: n, saya: i == 0)
                    }
                    try? SplitBill.simpan(isi, nominal: total, untuk: t, context)
                case 2 where !teman.isEmpty:
                    _ = try? SplitBill.tandaiSudahBayar(teman[acak(teman.count)].id, ke: pocket, context)
                case 3 where !teman.isEmpty && !masuk.isEmpty:
                    _ = try? SplitBill.sambungkan(
                        masuk[acak(masuk.count)], orang: [teman[acak(teman.count)].id, teman[acak(teman.count)].id],
                        context)
                case 4 where !keluar.isEmpty: try? SplitBill.hapus(keluar[acak(keluar.count)], context)
                case 5 where !trx.isEmpty: _ = try? Pencatat.hapusTransaksi(trx[acak(trx.count)], context)
                case 6:
                    try? Urungan.terakhir?.kembalikan(context)
                    Urungan.terakhir = nil
                case 7 where !teman.isEmpty: try? SplitBill.ikhlaskan(teman[acak(teman.count)].id, context)
                case 8 where !bayaran.isEmpty:
                    // Ubah pembayaran jadi Pemasukan seperti layar ubah: id-nya tertinggal di barisnya.
                    let t = bayaran[acak(bayaran.count)]
                    if (try? Pencatat.periksaUbah(t, jenis: .pemasukan, nominal: t.nominal)) != nil {
                        (t.jenis, t.refundDari) = (.pemasukan, nil)
                        try context.save()
                    }
                case 9 where !bayaran.isEmpty && !keluar.isEmpty:
                    // Ganti Pengeluaran asal pembayaran.
                    bayaran[acak(bayaran.count)].refundDari = keluar[acak(keluar.count)]
                    try context.save()
                case 10 where !keluar.isEmpty:
                    let t = keluar[acak(keluar.count)]
                    let baru = t.nominal + 500
                    if (try? Pencatat.periksaUbah(t, jenis: .pengeluaran, nominal: baru)) != nil {
                        t.nominal = baru
                        try context.save()
                    }
                case 11 where !teman.isEmpty:
                    // Kartu uang masuk yang masih menunggu, sebagai pembayaran seorang teman.
                    let kartu = PerluDicek(
                        sumber: .notifikasi, nominal: 1_000, jenis: .pemasukan, judul: "Uang Uji", tanggal: .now,
                        pocket: pocket)
                    context.insert(kartu)
                    try? SplitBill.pilihOrang(teman[acak(teman.count)].id, untuk: kartu, context)
                default: break
                }
                // No 235: kartu yang menunggu tidak pernah menunjuk split yang Pengeluarannya sudah hilang.
                let ada = Set(try context.fetch(FetchDescriptor<Transaksi>()).map(\.id))
                let orang = try context.fetch(FetchDescriptor<BagianSplit>())
                for p in try context.fetch(FetchDescriptor<PerluDicek>()) {
                    let milik = orang.filter { $0.pembayaran.contains(p.id) }
                    #expect(milik.allSatisfy { ada.contains($0.transaksi) }, "putaran \(putaran) langkah \(langkah)")
                    menunggu += milik.count
                }
                if langkah % 6 == 5 {
                    let data = try Cadangan.ekspor(context)
                    dibayar += try context.fetch(FetchDescriptor<BagianSplit>()).filter { !$0.pembayaran.isEmpty }.count
                    #expect(throws: Never.self, "putaran \(putaran) langkah \(langkah)") {
                        try Cadangan.impor(data, context)
                    }
                    Urungan.terakhir = nil
                }
            }
        }
        // Tanpa ini tesnya bisa lulus tanpa pernah punya pembayaran.
        #expect(dibayar > 100)
        #expect(menunggu > 100)
    }
}
