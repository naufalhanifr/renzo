import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// SE No 45: pindah dari app sendiri ke rekening pemilik bukan uang masuk.
@MainActor struct TemuanSE45Tests {
    let suite = "uji-se45-\(UUID().uuidString)"
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }

    init() throws { try RenzoStore.isiAwal(context) }

    nonisolated static let pindah: [(String, String, String)] = [
        ("Jago", "Mandiri", "Transfer Rp110.000 dari Jago ke rekening Anda di Mandiri berhasil"),
        ("Jago", "Mandiri", "Kirim Rp110.000 dari Jago ke rekeningmu di Mandiri berhasil"),
        ("Jago", "Mandiri", "Transfer Rp110.000 from Jago to your Mandiri account."),
        ("Livin' by Mandiri", "BCA mobile", "Transfer Rp110.000 dari Mandiri ke rekening Anda di BCA berhasil"),
        ("GoPay", "BCA mobile", "Transfer Rp110.000 dari GoPay ke rekening Anda di BCA berhasil"),
    ]

    @Test(arguments: pindah)
    func pindahKeBankTerdaftar(asal: String, tujuan: String, isi: String) throws {
        try PengenalPocket.$suite.withValue(suite) {
            let a = try KelolaPocket.buat(nama: "Asal Uji", jenis: .bank, saldoAwal: 1_000_000, aplikasi: [asal], context)
            let b = try KelolaPocket.buat(
                nama: tujuan == "BCA mobile" ? "BCA" : tujuan, jenis: .bank, saldoAwal: 0, aplikasi: [tujuan], context)
            let h = try #require(Pembaca.baca(judul: "", isi: isi, app: asal, diterima: .now))
            #expect(!(h.pasti && h.masuk))
            let r = try Pencatat.catatOtomatis(h, judul: "", isi: isi, app: asal, context)
            guard case .butuhKartu(let p) = r.first else {
                Issue.record("bukan popup")
                return
            }
            #expect(p.jenis == .transfer && p.pocket === a && p.pocketTujuan === b)
        }
    }

    @Test(arguments: pindah)
    func pindahKeBankTidakTerdaftar(asal: String, tujuan: String, isi: String) throws {
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: asal, diterima: .now))
        #expect(!(h.pasti && h.masuk))
    }

    @Test func dariPocketYangTersambung() throws {
        _ = try KelolaPocket.buat(nama: "Tabungan Utama", jenis: .bank, saldoAwal: 0, aplikasi: ["Jago"], context)
        let nama = try Pencatat.namaPocket(app: "Jago", context)
        #expect(nama == ["Tabungan Utama"])
        let isi = "Transfer Rp110.000 dari Tabungan Utama ke rekening Anda berhasil"
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", sendiri: nama, diterima: .now))
        #expect(!h.pasti && !h.masuk)
    }

    @Test(arguments: [
        "Transfer Rp110.000 ke TOKO MASUK KE KANTONG berhasil.",
        "Transfer Rp110.000 ke DARI ANI UJI KE REKENING ANDA berhasil.",
    ])
    func adaPenerimaLain(isi: String) throws {
        let h = try #require(Pembaca.baca(judul: "", isi: isi, app: "Jago", diterima: .now))
        #expect(!(h.pasti && h.masuk))
    }

    /// SE No 48: koreksi untuk kiriman dari orang lain tidak membalik pindahan ke rekening sendiri.
    @Test(arguments: [(" di Mandiri", " di Seabank"), ("", "")])
    func ingatanTidakMembalikPindahan(bankMasuk: String, bankTujuan: String) throws {
        let context = context
        try PengenalPocket.$suite.withValue(suite) {
            let mandiri = try KelolaPocket.buat(
                nama: "Mandiri", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["Livin' by Mandiri"], context)
            let seabank = try KelolaPocket.buat(
                nama: "Seabank", jenis: .bank, saldoAwal: 1_000_000, aplikasi: ["SeaBank"], context)
            func popup(_ isi: String) throws -> (HasilBaca, PerluDicek) {
                let h = try #require(
                    Pembaca.baca(
                        judul: "", isi: isi, app: "Livin' by Mandiri", diterima: .now,
                        ingat: { Pencatat.ingatan($0, context) }))
                let r = try Pencatat.catatOtomatis(h, judul: "", isi: isi, app: "Livin' by Mandiri", context)
                switch try #require(r.first) {
                case .butuhKartu(let p), .perluDicek(let p): return (h, p)
                }
            }
            let (_, masuk) = try popup("Transfer Rp50.000 dari PT MANDIRI JAYA ke rekening Anda\(bankMasuk) berhasil")
            try Pencatat.ubahJenis(masuk, menjadi: .pemasukan, context)
            masuk.pocket = mandiri
            try pilihLaluKonfirmasi(masuk, context)

            let (h, p) = try popup("Transfer Rp110.000 dari Mandiri ke rekening Anda\(bankTujuan) berhasil")
            #expect(!h.pasti)
            if bankTujuan.isEmpty { return }
            #expect(p.jenis == .transfer && p.pocket === mandiri && p.pocketTujuan === seabank)
            try pilihLaluKonfirmasi(p, context)
            #expect(Hitung.saldo(mandiri) == 940_000 && Hitung.saldo(seabank) == 1_110_000)
        }
    }
}
