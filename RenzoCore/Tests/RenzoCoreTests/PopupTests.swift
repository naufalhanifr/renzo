import Foundation
import RenzoCore
import SwiftData
import Testing

@MainActor struct PopupTests {
    let context: ModelContext

    init() throws {
        context = ModelContext(try wadahUji())
        try RenzoStore.isiAwal(context)
    }

    @Test func remHanyaUntukAppChatLimaBelasMenit() {
        RemPopup.$suite.withValue("uji-rem-\(UUID().uuidString)") {
            let jam = tgl(2026, 12, 19)
            #expect(RemPopup.tahan(app: "Gojek", sekarang: jam) == nil)
            for app in ["Gojek", "Shopee", "GoPay", "BCA mobile"] { RemPopup.tutup(app: app, sekarang: jam) }
            #expect(RemPopup.tahan(app: "Gojek", sekarang: jam + 60) == 1)
            #expect(RemPopup.tahan(app: "Gojek", sekarang: jam + 120) == 2)
            #expect(RemPopup.tahan(app: "Shopee", sekarang: jam + 899) == 1)
            #expect(RemPopup.tahan(app: "Gojek", sekarang: jam + 900) == nil)
            #expect(RemPopup.tahan(app: "GoPay", sekarang: jam + 60) == nil)
            #expect(RemPopup.tahan(app: "BCA mobile", sekarang: jam + 60) == nil)
        }
    }

    @Test(arguments: [(6, 0, 6, false), (7, 0, 5, true), (7, 1, 2, true), (7, 2, 5, true), (12, 2, 2, true)])
    func halamanPilihan(jumlah: Int, ke: Int, tampil: Int, lain: Bool) {
        let h = DaftarPilihan.halaman(Array(1...jumlah), ke: ke)
        #expect(h.isi.count == tampil && h.adaLain == lain)
    }

    @Test func kategoriDiurutkanMenurutPemakaianDanPilihanMengubahJudul() throws {
        let semua = try context.fetch(FetchDescriptor<Kategori>()).filter { $0.jenis == .pengeluaran }
        let transport = try #require(semua.first { $0.nama == "Transport" })
        let pocket = try KelolaPocket.buat(nama: "Tunai", jenis: .tunai, saldoAwal: 0, context)
        context.insert(
            Transaksi(
                jenis: .pengeluaran, nominal: 1_000, judul: "Bayar", tanggal: tgl(2026, 12, 18), pocket: pocket,
                kategori: transport))
        try context.save()
        #expect(DaftarPilihan.urutPemakaian(semua, sekarang: tgl(2026, 12, 19)).first === transport)
        #expect(DaftarPilihan.urutPemakaian(semua, sekarang: tgl(2027, 6, 19)).first !== transport)

        let p = PerluDicek(
            sumber: .notifikasi, nominal: 1_000, jenis: .pengeluaran, judul: "Bayar Lainnya",
            tanggal: tgl(2026, 12, 19), pocket: pocket, kategori: nil)
        context.insert(p)
        let hobi = try KelolaKategori.buat(
            nama: "Hobi", jenis: .pengeluaran, ikon: "katLainnya", subPertama: "Buku", context)
        try Pencatat.pilihKategori(hobi, untuk: p, context)
        #expect(p.kategori?.nama == "Buku" && p.judul == "Bayar Buku")
    }
}
