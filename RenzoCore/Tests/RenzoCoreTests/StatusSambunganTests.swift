import Foundation
import Testing

@testable import RenzoCore

@MainActor struct StatusSambunganTests {
    let nama = "uji-sambungan-\(UUID().uuidString)"
    var simpan: UserDefaults { UserDefaults(suiteName: nama)! }
    let jam = Date(timeIntervalSince1970: 1_797_000_000)

    private func isi() -> [String: Date] {
        defer { simpan.removePersistentDomain(forName: nama) }
        return simpan.persistentDomain(forName: nama)?["notifikasiTerakhir"] as? [String: Date] ?? [:]
    }
    private func catat(_ app: String, _ waktu: Date) { StatusSambungan.catat(app: app, waktu: waktu, simpan) }
    private func terakhir(_ app: String) -> Date? { StatusSambungan.terakhir(app: app, simpan) }

    @Test func namaBedaTulisanSatuApp() {
        catat("livin'", jam)
        catat("LIVIN' BY MANDIRI", jam + 1)
        #expect(terakhir("Livin' by Mandiri") == jam + 1)
        #expect(isi() == ["Livin' by Mandiri": jam + 1])
    }

    @Test func appDiLuarDaftarDenganNamanyaSendiri() {
        catat("Bank Karangan", jam)
        catat("bank  karangan", jam + 1)
        #expect(terakhir("BANK KARANGAN") == jam + 1)
        #expect(terakhir("Jago") == nil)
        #expect(isi() == ["Bank Karangan": jam + 1])
    }

    @Test func yangLamaTidakMenimpaYangBaru() {
        catat("Jago", jam)
        catat("Jago", jam - 60)
        #expect(terakhir("Jago") == jam)
        _ = isi()
    }

    @Test func namaKosongDiabaikan() {
        catat("", jam)
        catat("   ", jam)
        #expect(isi().isEmpty)
    }

    @Test func hanyaLimaPuluhAppTerbaru() {
        for i in 0...50 { catat("Bank Karangan \(i)", jam + Double(i)) }
        let tersimpan = isi()
        #expect(tersimpan.count == 50)
        #expect(tersimpan["Bank Karangan 0"] == nil)
        #expect(tersimpan["Bank Karangan 1"] != nil && tersimpan["Bank Karangan 50"] != nil)
    }

    /// Promo dibuang pembaca, tetapi sambungannya tetap terbukti: intent mencatat sebelum membaca.
    @Test func promoTetapTersambung() {
        let promo = "Yuk klaim voucher diskon hingga 50% hari ini!"
        catat("GoPay", jam)
        #expect(Pembaca.baca(judul: "Promo", isi: promo, app: "GoPay", diterima: jam) == nil)
        #expect(terakhir("GoPay") == jam)
        // Yang tersimpan hanya nama app dan waktunya.
        #expect(isi() == ["GoPay": jam])
    }
}
