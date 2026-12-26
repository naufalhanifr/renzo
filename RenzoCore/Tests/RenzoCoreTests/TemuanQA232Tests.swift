import Foundation
import SwiftData
import Testing

@testable import RenzoCore

/// QA No 232: tautan kembali di bilah status ("◀ GoPay") bukan Pocket halaman itu.
@MainActor struct TemuanQA232Tests {
    let wadah = try! wadahUji()
    var context: ModelContext { wadah.mainContext }
    let bank = Pocket(nama: "Mandiri", jenis: .bank, saldoAwal: 0)
    let ojek = Pocket(nama: "GoPay", jenis: .ewallet, saldoAwal: 0, urutan: 1)

    init() throws {
        try RenzoStore.isiAwal(context)
        for p in [bank, ojek] { context.insert(p) }
        try context.save()
    }

    @Test(arguments: [["23.31 ◀ GoPay"], ["23.31", "4 GoPay"], ["23.31", "◀ GoPay"]])
    func tautanKembaliDibuang(atas: [String]) throws {
        #expect(try Pencatat.pocketDiTeks(atas + ["Transfer Berhasil", "Mandiri", "Rp 50.000"], context) === bank)
        #expect(try Pencatat.pocketDiTeks(atas + ["Transfer Berhasil", "Rp 50.000"], context) == nil)
    }

    @Test func tanpaBilahStatusBarisPertamaTetapDibaca() throws {
        #expect(try Pencatat.pocketDiTeks(["GoPay", "Pembayaran Berhasil", "Rp 50.000"], context) === ojek)
    }
}
