import Foundation
import SwiftData
import Testing

@testable import RenzoCore

@MainActor struct CadanganTests {
    let wadah = try! RenzoStore.container(inMemory: true)
    var context: ModelContext { wadah.mainContext }

    init() throws {
        try RenzoStore.isiAwal(context)
        try ContohData.isi(context)
    }

    private func jumlah() throws -> [Int] {
        try [
            context.fetchCount(FetchDescriptor<Pocket>()), context.fetchCount(FetchDescriptor<Kategori>()),
            context.fetchCount(FetchDescriptor<Transaksi>()), context.fetchCount(FetchDescriptor<Bills>()),
            context.fetchCount(FetchDescriptor<Budget>()), context.fetchCount(FetchDescriptor<PerluDicek>()),
            context.fetchCount(FetchDescriptor<AplikasiNotifikasi>()),
            context.fetchCount(FetchDescriptor<Pengaturan>()),
        ]
    }

    private func saldo() throws -> Int { Hitung.saldoTotal(try context.fetch(FetchDescriptor<Pocket>())) }

    @Test func eksporLaluImporMengembalikanData() throws {
        let file = try Cadangan.ekspor(context)
        let (sebelum, uang) = (try jumlah(), try saldo())
        context.insert(Pocket(nama: "Tambahan", jenis: .bank, saldoAwal: 5_000))
        try context.save()

        try Cadangan.impor(file, context)
        #expect(try jumlah() == sebelum)
        #expect(try saldo() == uang)
        // Sekali lagi di atas hasil impor: id yang sama tidak membuat data hilang.
        try Cadangan.impor(file, context)
        #expect(try jumlah() == sebelum)
        #expect(try saldo() == uang)
    }

    @Test(arguments: ["bukan json", #"{"versi":99}"#, #"{"versi":1}"#])
    func fileRusakTidakMengubahData(isi: String) throws {
        let sebelum = try jumlah()
        #expect(throws: GalatCadangan.self) { try Cadangan.impor(Data(isi.utf8), context) }
        #expect(try jumlah() == sebelum)
    }

    @Test func nominalDiLuarBatasDitolak() throws {
        let file = String(decoding: try Cadangan.ekspor(context), as: UTF8.self)
        let jahat = file.replacingOccurrences(of: #""nominal":"#, with: #""nominal":99999999999999"#)
        let sebelum = try jumlah()
        #expect(throws: GalatCadangan.rusak) { try Cadangan.impor(Data(jahat.utf8), context) }
        #expect(try jumlah() == sebelum)
    }

    @Test func csvMenetralkanRumus() throws {
        let pocket = try #require(try context.fetch(FetchDescriptor<Pocket>()).first)
        context.insert(
            Transaksi(jenis: .pengeluaran, nominal: 1_000, judul: "=HYPERLINK(\"x\")", tanggal: .now, pocket: pocket))
        let csv = String(decoding: try Cadangan.csv(context), as: UTF8.self)
        #expect(csv.contains(#""'=HYPERLINK(""x"")",1000,"#))
    }
}
