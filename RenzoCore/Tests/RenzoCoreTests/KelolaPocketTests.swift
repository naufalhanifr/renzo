import Foundation
import RenzoCore
import SwiftData
import Testing

@MainActor struct KelolaPocketTests {
    let context: ModelContext

    init() throws {
        context = ModelContext(try RenzoStore.container(inMemory: true))
        try RenzoStore.isiAwal(context)
    }

    @Test func appBaruTanpaPocket() throws {
        #expect(try context.fetchCount(FetchDescriptor<Pocket>()) == 0)
        let pengaturan = try RenzoStore.pengaturan(context)
        #expect(pengaturan.tanggalMulaiPeriode == 1 && !pengaturan.faceID && !pengaturan.pembukaanSelesai)
    }

    @Test func buatDanSambungkan() throws {
        let gopay = try KelolaPocket.buat(
            nama: " GoPay ", jenis: .ewallet, saldoAwal: 50_000, aplikasi: ["GoPay", "Gojek"], context)
        #expect(gopay.nama == "GoPay")
        #expect(Hitung.saldo(gopay) == 50_000)
        #expect(Set(gopay.aplikasi.map(\.namaApp)) == ["GoPay", "Gojek"])
        #expect(try KelolaPocket.buat(nama: "Tunai", jenis: .tunai, saldoAwal: 0, context).urutan == 1)
    }

    @Test func isianSalahDitolakTanpaMenyimpan() throws {
        try KelolaPocket.buat(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, aplikasi: ["GoPay"], context)
        #expect(throws: GalatPocket.namaKosong) {
            try KelolaPocket.buat(nama: "  ", jenis: .bank, saldoAwal: 0, context)
        }
        #expect(throws: GalatPocket.namaSudahDipakai) {
            try KelolaPocket.buat(nama: "gopay", jenis: .bank, saldoAwal: 0, context)
        }
        #expect(throws: GalatPocket.saldoAwalNegatif) {
            try KelolaPocket.buat(nama: "Jago", jenis: .bank, saldoAwal: -1, context)
        }
        #expect(throws: GalatPocket.tunaiTanpaAplikasi) {
            try KelolaPocket.buat(nama: "Tunai", jenis: .tunai, saldoAwal: 0, aplikasi: ["Jago"], context)
        }
        #expect(throws: GalatPocket.aplikasiDipakai(namaApp: "GoPay", pocket: "GoPay")) {
            try KelolaPocket.buat(nama: "Jago", jenis: .bank, saldoAwal: 0, aplikasi: ["Jago", "GoPay"], context)
        }
        #expect(try context.fetchCount(FetchDescriptor<Pocket>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<AplikasiNotifikasi>()) == 1)
    }

    @Test func gantiAplikasi() throws {
        let gopay = try KelolaPocket.buat(
            nama: "GoPay", jenis: .ewallet, saldoAwal: 0, aplikasi: ["GoPay", "Gojek"], context)
        let ovo = try KelolaPocket.buat(nama: "OVO", jenis: .ewallet, saldoAwal: 0, aplikasi: ["OVO"], context)
        #expect(throws: GalatPocket.aplikasiDipakai(namaApp: "Gojek", pocket: "GoPay")) {
            try KelolaPocket.aturAplikasi(["OVO", "Gojek"], untuk: ovo, context)
        }
        try KelolaPocket.aturAplikasi(["GoPay"], untuk: gopay, context)
        try KelolaPocket.aturAplikasi(["OVO", "Gojek"], untuk: ovo, context)
        #expect(Set(ovo.aplikasi.map(\.namaApp)) == ["OVO", "Gojek"])
        #expect(gopay.aplikasi.map(\.namaApp) == ["GoPay"])
    }

    @Test(arguments: [
        ("GoPay", "GoPay"), ("gopay", "GoPay"), ("Livin'", "Livin' by Mandiri"), ("Livin\u{2019}", "Livin' by Mandiri"),
        ("wondr", "wondr by BNI"), ("BCA", "BCA mobile"), ("Shopee", "Shopee"), ("ShopeePay", "ShopeePay"),
        ("Pesan", nil), ("", nil), ("Bank Karangan", "Bank Karangan"),
    ])
    func namaApp(dari: String, baku: String?) {
        #expect(AplikasiDidukung.cocokkan(dari, tambahan: ["Bank Karangan"]) == baku)
    }

    @Test func idAppDikenal() {
        #expect(AplikasiDidukung.nama(idApp: "com.go-jek.gopay") == "GoPay")
        #expect(AplikasiDidukung.nama(idApp: "com.contoh.lain") == nil)
        #expect(AplikasiDidukung.nama(idApp: nil) == nil)
        #expect(AplikasiDidukung.cocokkan("PermataMobile X") == "Permata ME")
    }

    @Test func daftarSesuaiPRD() {
        #expect(AplikasiDidukung.semua.count == 25)
        #expect(Set(AplikasiDidukung.semua).count == 25)
    }
}
