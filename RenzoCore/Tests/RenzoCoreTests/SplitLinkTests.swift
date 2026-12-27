import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// Data karangan.
@MainActor
struct SplitLinkTests {
    @Test func linkMemuatBagianDanStatusDenganPembayarDiDepan() throws {
        let context = try wadahUji().mainContext
        let tunai = Pocket(nama: "Tunai Uji", jenis: .tunai)
        context.insert(tunai)
        let makan = Transaksi(
            jenis: .pengeluaran, nominal: 75_000, judul: "Makan Malam", tanggal: .now, pocket: tunai, sumber: .manual)
        context.insert(makan)
        let ani = UUID()
        try SplitBill.simpan(
            [
                .init(nama: "Saya", nominal: 25_000, saya: true), .init(id: ani, nama: "Ani", nominal: 25_000),
                .init(nama: "Citra", nominal: 25_000),
            ], untuk: makan, context)
        let uang = Transaksi(
            jenis: .refund, nominal: 20_000, judul: "Bayar", tanggal: .now, pocket: tunai, sumber: .manual)
        context.insert(uang)
        uang.refundDari = makan
        SplitBill.bagian(makan)[1].pembayaran = [uang.id]
        let r = try #require(SplitBill.ringkasan(makan, SplitBill.bagian(makan)))

        let url = try #require(
            SplitBill.tautan(r, tujuan: .init(bank: "Jago", nomor: "1000 0000 0001", atasNama: "Rama Contoh")))
        #expect(url.absoluteString.hasPrefix("https://renzo.evora-studio.com/s#1."))
        var base = String(try #require(url.fragment).dropFirst(2))
            .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base.count % 4 != 0 { base += "=" }
        let data = try #require(Data(base64Encoded: base))
        let json = try JSONSerialization.jsonObject(with: data)
        let isi = try #require(json as? [Any])
        #expect(isi.count == 6 && isi[0] as? String == "Makan Malam" && isi[2] as? Int == 75_000)
        let orang = try #require(isi[4] as? [[Any]])
        #expect(orang.map { $0[0] as? String } == ["Rama", "Ani", "Citra"])
        #expect(orang[1][2] as? Int == 20_000)
        #expect(
            SplitBill.teksBagikan(r)
                == "Split Bill Makan Malam, Rp 75.000\nAni: kurang Rp 5.000\nCitra: Rp 25.000")
        print("TAUTAN", url.absoluteString)
    }

    @Test func tujuanTransferHanyaDiUserDefaults() {
        let simpanan = UserDefaults(suiteName: "uji-tujuan")!
        TujuanTransfer.simpan(.init(bank: "Jago", nomor: "1", atasNama: "Rama"), simpanan)
        #expect(TujuanTransfer.tersimpan(simpanan)?.bank == "Jago")
        TujuanTransfer.simpan(nil, simpanan)
        #expect(TujuanTransfer.tersimpan(simpanan) == nil)
    }
}
