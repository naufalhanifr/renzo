import Foundation
import SwiftData

@testable import RenzoCore

/// Popup yang langsung dijawab "Konfirmasi", untuk yang dulu tercatat sendiri. Catatannya diberi jejak seperti
/// catatan otomatis versi 4b5be55, yang masih ada di HP pemilik, supaya aturan penggabungan untuk data itu tetap
/// teruji. Yang dulu lewat kartu atau Perlu dicek tidak disentuh.
@MainActor func catatLaluSetujui(
    _ hasil: HasilBaca, judul: String, isi: String, app: String, _ context: ModelContext
) throws -> [Pencatat.HasilCatat] {
    let chat = ["Gojek", "Shopee"].contains(app)
    func otomatis(_ t: Transaksi) { t.jejakOtomatis = t.jejakOtomatis.map { String($0.dropFirst("kartu\n".count)) } }
    return try Pencatat.catatOtomatis(hasil, judul: judul, isi: isi, app: app, context).flatMap {
        satu -> [Pencatat.HasilCatat] in
        guard case .butuhKartu(let p) = satu, p.jenis != .transfer else { return [satu] }
        let menggantikan = try Pencatat.akanDiganti(p, context) != nil
        guard
            Pencatat.bolehOtomatis(judul + "\n" + isi, app: app), p.pocket != nil,
            try Pencatat.mirip(p, context) == nil, try Pencatat.miripMenunggu(p, context) == nil,
            !(chat && menggantikan)
        else { return [satu] }
        if p.kategori?.bisaDipilih != true, p.jenis != .refund, p.jenis != .transfer {
            // Kategori tertebak tanpa sub: pemilik memilih sub pertamanya.
            p.kategori = try p.kategori?.subAktif.first
                ?? KelolaKategori.penampung(p.jenis == .pemasukan ? .pemasukan : .pengeluaran, context)
        }
        let t = try Pencatat.konfirmasi(p, context)
        otomatis(t)
        let biaya = try Pencatat.biayaTercatat(t, context)
        biaya.map(otomatis)
        try context.save()
        return [t, biaya].compactMap { $0 }.map { .tercatat($0, menggantikan: nil) }
    }
}

/// Pemilik memilih "Lainnya" di popup bila Kategorinya tidak tertebak, lalu Konfirmasi.
@discardableResult @MainActor func pilihLaluKonfirmasi(_ p: PerluDicek, _ context: ModelContext) throws -> Transaksi {
    try pilihLaluKonfirmasiGabung(p, context).transaksi
}

@discardableResult @MainActor func pilihLaluKonfirmasiGabung(_ p: PerluDicek, _ context: ModelContext) throws
    -> (transaksi: Transaksi, menggantikan: UUID?)
{
    if p.kategori?.bisaDipilih != true, p.jenis == .pengeluaran || p.jenis == .pemasukan {
        p.kategori = try KelolaKategori.penampung(p.jenis == .pemasukan ? .pemasukan : .pengeluaran, context)
    }
    return try Pencatat.konfirmasiGabung(p, context)
}

/// Transfer dari Gojek atau Shopee selalu lewat popup, walau kedua Pocket-nya jelas: dijawab "Konfirmasi".
@MainActor func setujuiTransfer(_ context: ModelContext) throws {
    for p in try context.fetch(FetchDescriptor<PerluDicek>()) where p.jenis == .transfer && p.pocket != nil && p.pocketTujuan != nil {
        try Pencatat.konfirmasi(p, context)
    }
}
