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

    private func terima(_ id: String?, _ nama: String?) -> String? {
        StatusSambungan.terima(idApp: id, namaApp: nama, waktu: jam, idSendiri: "id.karangan.renzo", simpan)
    }

    /// `nil` membuat intent berhenti sebelum membaca: tanpa hasil baca, kartu, atau notifikasi baru.
    @Test(arguments: [("id.karangan.renzo", "Renzo"), ("id.karangan.renzo", ""), ("", "Renzo")] as [(String, String)])
    func notifikasiRenzoSendiriTidakDibaca(id: String, nama: String) {
        #expect(terima(id, nama) == nil)
        #expect(isi() == ["Renzo": jam])
    }

    @Test func notifikasiRenzoTanpaIdDikenaliDariNama() {
        #expect(terima(nil, "Renzo") == nil)
        #expect(isi() == ["Renzo": jam])
    }

    @Test func appLainTetapDibaca() {
        #expect(terima("id.karangan.lain", "Renzo") == "Renzo")
        #expect(terima(nil, "Renzo Bank") == "Renzo Bank")
        let app = terima(nil, "GoPay")
        #expect(app == "GoPay")
        #expect(
            Pembaca.baca(
                judul: "Pembayaran berhasil", isi: "Kamu bayar Rp45.000 ke Toko Renzo.", app: "GoPay", diterima: jam)
                != nil)
        _ = isi()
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
