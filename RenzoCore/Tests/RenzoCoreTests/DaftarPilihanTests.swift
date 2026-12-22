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
}
