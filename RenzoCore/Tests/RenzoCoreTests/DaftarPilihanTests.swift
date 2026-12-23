import Foundation
import Testing

@testable import RenzoCore

@MainActor struct DaftarPilihanTests {
    @Test func dibatasiDuaBelasDanYangTerpilihIkut() throws {
        let wadah = try RenzoStore.container(inMemory: true)
        let pocket = (1...15).map { Pocket(nama: "Kantong \($0)", jenis: .bank, urutan: $0) }
        pocket.forEach(wadah.mainContext.insert)
        wadah.mainContext.insert(
            Transaksi(jenis: .pengeluaran, nominal: 1_000, judul: "Uji", tanggal: .now, pocket: pocket[13]))
        try wadah.mainContext.save()

        let hasil = DaftarPilihan.pocket(pocket, terpilih: pocket[14].id)
        #expect(hasil.adaLain)
        #expect(hasil.isi.count == 12)
        #expect(hasil.isi.first === pocket[13])
        #expect(hasil.isi.last === pocket[14])
        #expect(!DaftarPilihan.pocket(Array(pocket.prefix(12)), terpilih: nil).adaLain)
    }

    @Test func lainnyaSelaluPalingBawah() throws {
        let wadah = try RenzoStore.container(inMemory: true)
        let lainnya = Kategori(nama: "Lainnya", jenis: .pengeluaran, ikon: "tag", bawaan: true, urutan: 0)
        let makan = Kategori(nama: "Makan", jenis: .pengeluaran, ikon: "tag", bawaan: false, urutan: 1)
        let ongkos = Kategori(nama: "Ongkos", jenis: .pengeluaran, ikon: "tag", bawaan: false, urutan: 2)
        let semua = [lainnya, makan, ongkos]
        semua.forEach(wadah.mainContext.insert)
        let nama = { (id: UUID?) in DaftarPilihan.kategori(semua, terpilih: id).isi.map(\.nama) }

        #expect(nama(lainnya.id) == ["Makan", "Ongkos", "Lainnya"])
        #expect(nama(ongkos.id) == ["Ongkos", "Makan", "Lainnya"])
    }
}
