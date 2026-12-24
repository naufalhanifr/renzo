import Foundation
import RenzoCore
import SwiftData
import Testing

@testable import Renzo

/// Di simulator uji izin notifikasi tidak pernah diberikan: barisnya tetap harus ada.
@MainActor @Test func barisNotifikasiDibuatWalauIzinMati() async throws {
    let wadah = try RenzoStore.container(inMemory: true)
    let context = wadah.mainContext
    try RenzoStore.isiAwal(context)
    #expect(await KabarCatat.diizinkan() == false)
    let p = PerluDicek(sumber: .notifikasi, nominal: 25_000, jenis: .pengeluaran, judul: "Bayar Uji", tanggal: .now, pocket: nil)
    context.insert(p)
    try context.save()
    await KabarCatat.perluDicek(p)
    await KabarCatat.direm(p, ke: 2)
    await KabarCatat.dilewati(context)
    await KabarCatat.susulan("Iuran Uji", "Iuran Uji belum dicatat.", "lanjut", UUID(), .now, context)
    let jenis = try context.fetch(FetchDescriptor<Pemberitahuan>()).map(\.jenis.rawValue).sorted()
    #expect(jenis == ["billsTerlewat", "dilewati", "perluDicek"])
}
