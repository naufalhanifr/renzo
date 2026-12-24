import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// No 155: pindah uang antar Pocket sendiri lewat dua app tampil dan tercatat sekali, juga saat Pocket belum diketahui.
@MainActor struct PindahDuaAppTests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let jago = Pocket(nama: "Jago Utama", jenis: .bank, saldoAwal: 100_000)
    let jago2 = Pocket(nama: "Jago Jajan", jenis: .bank, saldoAwal: 0)
    let mandiri = Pocket(nama: "Mandiri Gaji", jenis: .bank, saldoAwal: 0)
    let mandiri2 = Pocket(nama: "Mandiri Dana", jenis: .bank, saldoAwal: 0)
    let jam = Calendar.renzo.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!
    let livin = "Livin' by Mandiri"

    init() throws {
        try RenzoStore.isiAwal(context)
        for p in [jago, jago2, mandiri, mandiri2] { context.insert(p) }
    }

    private func sambung(_ tiapApp: Int) throws {
        context.insert(AplikasiNotifikasi(namaApp: "Jago", pocket: jago))
        context.insert(AplikasiNotifikasi(namaApp: livin, pocket: mandiri))
        if tiapApp == 2 {
            sambungLagi("Jago", jago2)
            sambungLagi(livin, mandiri2)
        }
        try context.save()
    }

    private func sambungLagi(_ app: String, _ pocket: Pocket) {
        var terpakai: Set<String> = [app]
        context.insert(AplikasiNotifikasi.baris(app, pocket, terpakai: &terpakai))
    }

    @discardableResult private func kirim(_ keluar: Bool, _ selang: TimeInterval) throws -> PerluDicek? {
        let (app, judul, isi) =
            keluar
            ? ("Jago", "Jago", "You've transferred Rp10.000 to ADI CONTOH PALSU. Need help? Contact Tanya Jago at 1500 746.")
            : (
                livin, "Ini Dia Transaksi Terbaru Anda",
                "Dana Rp 10.000,00 masuk ke rek. ****1234. Login ke Livin' by Mandiri untuk cek Mutasi Transaksi.")
        let hasil = try #require(Pembaca.baca(judul: judul, isi: isi, app: app, diterima: jam + selang))
        if case .butuhKartu(let p) = try Pencatat.catatOtomatis(hasil, judul: judul, isi: isi, app: app, context).first {
            return p
        }
        return nil
    }

    private func jumlahSambungan() throws -> Int { try context.fetchCount(FetchDescriptor<AplikasiNotifikasi>()) }
    private func menunggu() throws -> [PerluDicek] { try context.fetch(FetchDescriptor<PerluDicek>()) }
    private func transaksi() throws -> [Transaksi] { try context.fetch(FetchDescriptor<Transaksi>()) }
    private func saldoBenar() -> Bool {
        Hitung.saldo(jago) + Hitung.saldo(jago2) == 90_000 && Hitung.saldo(mandiri) + Hitung.saldo(mandiri2) == 10_000
    }
    private func isiSisi(_ p: PerluDicek) throws {
        for (tujuan, biasa) in [(false, jago), (true, mandiri)] {
            let boleh = try Pencatat.pocketBoleh(untuk: p, tujuan: tujuan, context)
            if (tujuan ? p.pocketTujuan : p.pocket) == nil {
                // Satu Pocket saja: 4 angka yang belum dikenal boleh dipilih ke Pocket mana pun.
                let satuPerApp = try jumlahSambungan() == 2
                #expect(boleh.map { $0.count == 2 && $0.map(\.id).contains(biasa.id) } ?? satuPerApp)
                if tujuan { p.pocketTujuan = biasa } else { p.pocket = biasa }
            }
        }
    }

    @Test(arguments: [(1, true), (1, false), (2, true), (2, false)])
    func satuPopupTransfer(tiapApp: Int, keluarDulu: Bool) throws {
        try sambung(tiapApp)
        try kirim(keluarDulu, 0)
        let p = try #require(try kirim(!keluarDulu, 10))
        let baris = Pencatat.tampil(try menunggu()).map(\.id)
        #expect(p.jenis == .transfer && baris == [p.id])
        #expect(try transaksi().isEmpty)
        if tiapApp == 2 { #expect(p.pocket == nil && p.pocketTujuan == nil) }
        // "Nanti", lalu dikonfirmasi dari Perlu Dicek.
        try isiSisi(p)
        try Pencatat.konfirmasi(p, context)
        #expect(try menunggu().isEmpty)
        #expect(try transaksi().map(\.jenis) == [.transfer] && saldoBenar())
    }

    /// Kartu dari versi terpasang: belum berpasangan, keduanya diubah pemilik jadi Transfer.
    @Test(arguments: [(true, true), (true, false), (false, true), (false, false)])
    func duaKartuDiubahJadiTransfer(diingat: Bool, keluarDulu: Bool) throws {
        try PengenalPocket.$suite.withValue("uji-kembar-\(UUID().uuidString)") {
            try sambung(2)
            if diingat { PengenalPocket.ingat("•••• 1234", app: livin, mandiri) }
            try kirim(keluarDulu, 0)
            try kirim(!keluarDulu, 10)
            let kartu = try menunggu()
            for p in kartu {
                p.gantikan = nil
                try Pencatat.ubahJenis(p, menjadi: p.namaApp == "Jago" ? .pengeluaran : .pemasukan, context)
            }
            #expect(Pencatat.tampil(try menunggu()).count == 2)
            for p in kartu {
                try Pencatat.ubahJenis(p, menjadi: .transfer, context)
                (p.pocket, p.pocketTujuan) = (jago, mandiri)
            }
            let tampil = Pencatat.tampil(try menunggu())
            #expect(tampil.count == 1)
            try Pencatat.konfirmasi(try #require(tampil.first), context)
            #expect(try menunggu().isEmpty)
            #expect(try transaksi().count == 1 && saldoBenar())
        }
    }

    /// Dua pindahan sungguhan dari app yang sama tidak ikut hilang.
    @Test func duaKartuAppSamaTetapAda() throws {
        try sambung(2)
        try kirim(true, 0)
        try kirim(true, 20)
        let kartu = try menunggu()
        for p in kartu {
            try Pencatat.ubahJenis(p, menjadi: .transfer, context)
            (p.pocket, p.pocketTujuan) = (jago, mandiri)
        }
        #expect(Pencatat.tampil(try menunggu()).count == 2)
        try Pencatat.konfirmasi(kartu[0], context)
        #expect(try menunggu().count == 1)
    }

    /// Seperti di HP pemilik: Jenis Mandiri sudah diingat, Jago satu Pocket. Satu baris sejak notifikasi kedua.
    @Test(arguments: [(1, true), (1, false), (2, true), (2, false)])
    func satuBarisDenganJenisTeringat(pocketMandiri: Int, keluarDulu: Bool) throws {
        try PengenalPocket.$suite.withValue("uji-ingat-\(UUID().uuidString)") {
            context.insert(AplikasiNotifikasi(namaApp: "Jago", pocket: jago))
            context.insert(AplikasiNotifikasi(namaApp: livin, pocket: mandiri))
            if pocketMandiri == 2 { sambungLagi(livin, mandiri2) }
            PengenalPocket.ingat("•••• 1234", app: livin, mandiri)
            let awal = try #require(try kirim(false, -7_200))
            try Pencatat.ubahJenis(awal, menjadi: .pengeluaran, context)
            try Pencatat.ubahJenis(awal, menjadi: .pemasukan, context)
            try pilihLaluKonfirmasi(awal, context)
            try kirim(keluarDulu, 0)
            try kirim(!keluarDulu, 10)
            #expect(try context.fetchCount(FetchDescriptor<IngatanJenis>()) == 1)
            #expect(Pencatat.tampil(try menunggu()).map(\.jenis) == [.transfer])
        }
    }

    /// Sisi yang sudah diingat terisi, sisi lain tetap kosong.
    @Test func sisiTeringatTerisi() throws {
        try PengenalPocket.$suite.withValue("uji-pindah-\(UUID().uuidString)") {
            try sambung(2)
            PengenalPocket.ingat("•••• 1234", app: livin, mandiri)
            try kirim(true, 0)
            let p = try #require(try kirim(false, 10))
            #expect(p.jenis == .transfer && p.pocket == nil && p.pocketTujuan === mandiri)
            #expect(Pencatat.tampil(try menunggu()).count == 1)
        }
    }

    @Test func transferDihapusAtauDigantiJenisnya() throws {
        try sambung(2)
        try kirim(true, 0)
        let p = try #require(try kirim(false, 10))
        try Pencatat.ubahJenis(p, menjadi: .pemasukan, context)
        #expect(Pencatat.tampil(try menunggu()).count == 2)
        try Pencatat.ubahJenis(p, menjadi: .transfer, context)
        #expect(Pencatat.tampil(try menunggu()).count == 1)
        try Pencatat.lewati(p, context)
        #expect(Pencatat.tampil(try menunggu()).map(\.jenis) == [.pengeluaran])
    }

    @Test(arguments: [true, false])
    func kartuPertamaDikonfirmasiDulu(sebagaiTransfer: Bool) throws {
        try sambung(2)
        let pertama = try #require(try kirim(true, 0))
        if sebagaiTransfer {
            try Pencatat.ubahJenis(pertama, menjadi: .transfer, context)
            (pertama.pocket, pertama.pocketTujuan) = (jago, mandiri)
            try Pencatat.konfirmasi(pertama, context)
            // Yang menyusul tidak dibuang diam-diam: tampil, dan "Mirip" begitu Pocket-nya dipilih.
            let kedua = try #require(try kirim(false, 10))
            kedua.pocket = mandiri
            #expect(try Pencatat.mirip(kedua, context) != nil)
            try Pencatat.lewati(kedua, context)
        } else {
            pertama.pocket = jago
            try pilihLaluKonfirmasi(pertama, context)
            let kedua = try #require(try kirim(false, 10))
            #expect(kedua.jenis == .transfer && kedua.pocket === jago)
            kedua.pocketTujuan = mandiri
            try Pencatat.konfirmasi(kedua, context)
        }
        #expect(try menunggu().isEmpty)
        #expect(try transaksi().map(\.jenis) == [.transfer] && saldoBenar())
    }

    /// Yang tidak terpasangkan lalu diubah pemilik jadi Transfer: kartu sisi lain ikut bersih bila cuma satu.
    @Test(arguments: [1, 2])
    func ubahJadiTransferMembersihkanPasangan(calon: Int) throws {
        try sambung(2)
        let keluar = try #require(try kirim(true, 0))
        for i in 0..<calon {
            let p = PerluDicek(
                sumber: .notifikasi, nominal: 10_000, jenis: .pemasukan, judul: "Masuk \(i)", tanggal: jam + 10, pocket: nil)
            p.namaApp = livin
            context.insert(p)
        }
        try Pencatat.ubahJenis(keluar, menjadi: .transfer, context)
        (keluar.pocket, keluar.pocketTujuan) = (jago, mandiri)
        try Pencatat.konfirmasi(keluar, context)
        let sisa = try menunggu().count
        #expect(sisa == (calon == 1 ? 0 : 2) && saldoBenar())
    }

    @Test func duaPindahanBerdekatan() throws {
        try sambung(2)
        try kirim(true, 0)
        try kirim(false, 10)
        try kirim(true, 60)
        try kirim(false, 70)
        let tampil = Pencatat.tampil(try menunggu())
        #expect(tampil.map(\.jenis) == [.transfer, .transfer])
        for p in tampil {
            try isiSisi(p)
            try Pencatat.konfirmasi(p, context)
        }
        #expect(try menunggu().isEmpty)
        #expect(try transaksi().count == 2)
        #expect(Hitung.saldo(jago) == 80_000 && Hitung.saldo(mandiri) == 20_000)
    }

    /// "•••• 1234" hanya ada di notifikasi Mandiri: diingat di urutan mana pun, hanya untuk Pocket app itu.
    @Test(arguments: [(true, true), (false, true), (true, false), (false, false)])
    func pengenalSisiLawanDiingat(keluarDulu: Bool, tersambung: Bool) throws {
        try PengenalPocket.$suite.withValue("uji-lawan-\(UUID().uuidString)") {
            try sambung(1)
            let ke = tersambung ? mandiri : mandiri2
            try kirim(keluarDulu, 0)
            try kirim(!keluarDulu, 10)
            let p = try #require(Pencatat.tampil(try menunggu()).first)
            (p.pocket, p.pocketTujuan) = (jago, ke)
            try Pencatat.konfirmasi(p, context)
            // Ke Pocket di luar app Mandiri: kartunya bisa tetap menunggu.
            if tersambung { #expect(try menunggu().isEmpty) }
            // Kartu Mandiri yang dikonfirmasi sendiri mengingat pilihan pemilik seperti biasa.
            let diingat = tersambung || keluarDulu
            #expect(PengenalPocket.daftar(ke).map(\.pengenal) == (diingat ? ["•••• 1234"] : []))
        }
    }

    /// Dua calon: tidak ditebak.
    @Test func duaKeluarSatuMasukTidakDipasangkan() throws {
        try sambung(2)
        try kirim(true, 0)
        try kirim(true, 20)
        let p = try #require(try kirim(false, 30))
        let baris = Pencatat.tampil(try menunggu()).count
        #expect(p.jenis == .pemasukan && baris == 3)
    }
}
