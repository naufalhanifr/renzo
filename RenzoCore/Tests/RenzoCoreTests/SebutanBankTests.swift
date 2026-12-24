import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Lanjutan No 45: nama app yang beda dari nama banknya.
@MainActor struct SebutanBankTests {
    /// Cara teks notifikasi menyebut tiap app.
    nonisolated static let sebutan: [String: [String]] = [
        "myBCA": ["BCA"], "BCA mobile": ["BCA"], "Livin' by Mandiri": ["Mandiri"], "BRImo": ["BRI"],
        "wondr by BNI": ["BNI"], "BYOND by BSI": ["BSI"], "OCTO": ["CIMB", "CIMB Niaga"], "Permata ME": ["Permata"],
        "D-Bank PRO": ["Danamon"], "Jago": ["Jago"], "SeaBank": ["SeaBank"], "blu": ["blu", "BCA Digital"],
        "Jenius": ["Jenius"], "neobank": ["neobank"], "Allo Bank": ["Allo Bank"], "Superbank": ["Superbank"],
        "Krom": ["Krom"], "GoPay": ["GoPay"], "Gojek": ["GoPay"], "OVO": ["OVO"], "DANA": ["DANA"],
        "ShopeePay": ["ShopeePay"], "Shopee": ["ShopeePay"], "LinkAja": ["LinkAja"], "AstraPay": ["AstraPay"],
    ]

    nonisolated static let ewallet = AplikasiDidukung.daftar(.ewallet)

    /// Popup Transfer dari Pocket app asal ke Pocket app tujuan.
    private func popupTransfer(
        _ teks: String, asal: String, tujuan: String, d: String, k: String, namaBebas: Bool, _ context: ModelContext
    ) throws -> Bool {
        func buat(_ nama: String, _ app: String, _ saldo: Int) throws -> Pocket {
            try KelolaPocket.buat(
                nama: nama, jenis: Self.ewallet.contains(app) ? .ewallet : .bank, saldoAwal: saldo, aplikasi: [app],
                context)
        }
        let a = try buat(namaBebas ? "Gaji" : d, asal, 1_000_000)
        let b = try buat(namaBebas ? "Harian" : k == d ? tujuan : k, tujuan, 0)
        // Satu wadah per kasus: ribuan wadah membuat proses tes mati.
        defer {
            for p in (try? context.fetch(FetchDescriptor<PerluDicek>())) ?? [] { context.delete(p) }
            try? context.save()
            _ = try? KelolaPocket.hapus(a, context)
            _ = try? KelolaPocket.hapus(b, context)
        }
        let h = try #require(
            Pembaca.baca(
                judul: "", isi: teks, app: asal, sendiri: Pencatat.namaPocket(app: asal, context), diterima: .now))
        guard case .butuhKartu(let p) = try Pencatat.catatOtomatis(h, judul: "", isi: teks, app: asal, context).first
        else { return false }
        return p.jenis == .transfer && p.pocket === a && p.pocketTujuan === b
    }

    @Test(arguments: AplikasiDidukung.semua, [false, true])
    func pindahAntarSemuaApp(asal: String, namaBebas: Bool) throws {
        let wadah = try wadahUji()
        try RenzoStore.isiAwal(wadah.mainContext)
        var gagal: [String] = []
        for tujuan in AplikasiDidukung.semua {
            let (dari, ke) = (try #require(Self.sebutan[asal]), try #require(Self.sebutan[tujuan]))
            // Dua app untuk rekening yang sama bukan pindahan.
            guard !dari.contains(where: ke.contains) else { continue }
            // Dengan dan tanpa "Bank", di pengirim dan tujuan.
            for (d, k) in dari.flatMap({ d in ke.map { (d, $0) } }) {
                for (awalD, awalK) in [("", ""), ("Bank ", "Bank ")] {
                    let isi = "Transfer Rp110.000 dari \(awalD)\(d) ke rekening Anda di \(awalK)\(k) berhasil"
                    if try !popupTransfer(
                        isi, asal: asal, tujuan: tujuan, d: d, k: k, namaBebas: namaBebas, wadah.mainContext) {
                        gagal.append("\(tujuan): \(isi)")
                    }
                }
            }
        }
        #expect(gagal.isEmpty, "\(gagal.count): \(gagal.prefix(4))")
    }

    @Test(arguments: [
        "Kamu mengirim Rp110.000 dari Jago ke rekening Anda di Mandiri",
        "Kirim Rp110.000 dari Jago ke rekening kamu di Mandiri berhasil",
        "Jago mengirim Rp110.000 ke rekeningmu di Mandiri",
        "Bank Jago mentransfer Rp110.000 ke rekeningmu di Bank Mandiri",
    ])
    func no46Pindah(isi: String) throws {
        let wadah = try wadahUji()
        try RenzoStore.isiAwal(wadah.mainContext)
        #expect(
            try popupTransfer(
                isi, asal: "Jago", tujuan: "Livin' by Mandiri", d: "Jago", k: "Mandiri", namaBebas: true,
                wadah.mainContext))
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(!h.pasti && !h.masuk)
    }

    @Test func no46SebutanBankBaru() throws {
        let wadah = try wadahUji()
        try RenzoStore.isiAwal(wadah.mainContext)
        #expect(
            try popupTransfer(
                "Kamu mengirim Rp110.000 dari BRI ke rekening Anda di Mandiri", asal: "BRImo",
                tujuan: "Livin' by Mandiri", d: "BRI", k: "Mandiri", namaBebas: true, wadah.mainContext))
    }

    @Test func no46KamuMengirimKeOrang() throws {
        let isi = "Kamu mengirim Rp110.000 ke BUDI UJI untuk bayar kos Anda"
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(!(h.pasti && h.masuk))
    }

    @Test(arguments: [
        "Berhasil kirim Rp110.000 ke rekening kamu di Mandiri", "Kirim Rp110.000 ke rekening kamu di Mandiri berhasil",
        "Berhasil mengirim Rp110.000 ke rekening Mandiri kamu", "Mentransfer Rp110.000 ke rekeningmu di Mandiri",
        "Kirim Rp110.000 ke rekening Bank Mandiri Anda",
    ])
    func kirimTanpaPengirimDitanya(isi: String) throws {
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(!h.pasti && !h.masuk)
    }

    @Test(arguments: [
        "ANI CONTOH mengirim Rp110.000 ke rekening kamu di Jago", "ANI CONTOH kirim Rp110.000 ke rekening Jago kamu",
        "ANI mengirim Rp110.000 ke rekening kamu", "ANI kirim Rp110.000 ke rekening Jago kamu",
        "Ani Contoh berhasil mengirim Rp110.000 ke rekening Anda",
    ])
    func kirimDariOrangTetapMasuk(isi: String) throws {
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(h.pasti && h.jenis == .pemasukan)
    }

    /// Orang lain dan bank lain tetap mengirim uang masuk, di semua app.
    @Test(arguments: AplikasiDidukung.semua)
    func dariOrangLainTetapMasuk(app: String) throws {
        var kalimat = [
            "Transfer Rp110.000 dari ANI CONTOH ke rekening Anda.", "Transfer dari ANI CONTOH ke rekeningmu Rp110.000.",
            "ANI CONTOH mengirim Rp110.000 ke rekeningmu",
        ]
        if app != "BCA mobile", app != "myBCA" {
            kalimat += ["BCA", "Bank BCA", "Bank Central Asia"].map { "Transfer Rp110.000 dari \($0) ke rekening Anda berhasil" }
        }
        for isi in kalimat {
            let h = try #require(Pembaca.baca(judul: "", isi: isi, app: app, diterima: .now))
            #expect(h.pasti && h.jenis == .pemasukan, "\(isi)")
        }
    }

    @Test(arguments: [("blu", "BCA"), ("BRImo", "BCA"), ("Jago", "BCA Digital")])
    func bukanSebutanSendiri(app: String, pengirim: String) throws {
        let isi = "Transfer Rp110.000 dari \(pengirim) ke rekening Anda berhasil"
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: app, diterima: .now))
        #expect(h.pasti && h.jenis == .pemasukan)
    }

    @Test func tanpaRekeningAndaTetap() throws {
        let wadah = try wadahUji()
        let context = wadah.mainContext
        try RenzoStore.isiAwal(context)
        _ = try KelolaPocket.buat(nama: "Gaji", jenis: .bank, saldoAwal: 0, aplikasi: ["Jago"], context)
        _ = try KelolaPocket.buat(nama: "Harian", jenis: .bank, saldoAwal: 0, aplikasi: ["BRImo"], context)
        let isi = "Transfer Rp110.000 ke BRI berhasil"
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        guard case .butuhKartu(let p) = try Pencatat.catatOtomatis(h, judul: "", isi: isi, app: "Jago", context).first
        else {
            Issue.record("bukan popup")
            return
        }
        #expect(p.jenis == .pengeluaran && p.pocketTujuan == nil)
    }
}
