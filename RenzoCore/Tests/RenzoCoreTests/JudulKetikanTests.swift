import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct JudulKetikanTests {
    @Test(arguments: [
        ("beli kopi", "Beli Kopi"), ("BELI KOPI", "Beli Kopi"), ("isi saldo gopay", "Isi Saldo GoPay"),
        ("servis iPhone", "Servis iPhone"), ("kado untuk ibu", "Kado untuk Ibu"), ("", ""),
    ])
    func ketikanDirapikan(ketik: String, jadi: String) {
        #expect(JudulOtomatis.ketikan(ketik) == jadi)
    }

    @Test func judulLamaTanpaDiubahTetap() {
        #expect(JudulOtomatis.ketikan("beli kopi", lama: "beli kopi") == "beli kopi")
        #expect(JudulOtomatis.ketikan("beli teh", lama: "beli kopi") == "Beli Teh")
    }

    @Test func billsBaruDanDisimpanUlang() throws {
        let context = try wadahUji().mainContext
        try RenzoStore.isiAwal(context, penanda: UserDefaults(suiteName: "uji-judul-\(UUID().uuidString)")!)
        let pocket = try KelolaPocket.buat(nama: "tunai", jenis: .tunai, saldoAwal: 0, context)
        let kategori = try #require(try context.fetch(FetchDescriptor<Kategori>()).first)
        func isian(_ nama: String) -> IsianBills {
            IsianBills(
                jenis: .bills, nama: nama, nominal: 50_000, jatuhTempoPertama: .now, pocket: pocket,
                kategori: kategori)
        }
        let bills = try KelolaBills.simpan(isian("  WIFI  RUMAH "), context)
        #expect(bills.nama == "Wifi Rumah")
        bills.nama = "wifi rumah"
        try KelolaBills.simpan(isian("wifi rumah"), ke: bills, context)
        #expect(bills.nama == "wifi rumah")
        try KelolaBills.simpan(isian("wifi kantor"), ke: bills, context)
        #expect(bills.nama == "Wifi Kantor")
        // Nama Pocket bukan Judul.
        #expect(pocket.nama == "tunai")
    }
}
