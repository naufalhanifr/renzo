import Foundation
import SwiftData
import UserNotifications

/// Baris halaman Notifikasi untuk notifikasi yang dikirim Renzo. Dibuat di tempat kejadian, juga bila izin notifikasi
/// mati, dan isinya selalu lengkap: halaman itu di balik kunci app. Dipanggil sesudah pencatatannya tersimpan; gagal
/// menulis baris diabaikan.
extension Kabar {
    @discardableResult
    public static func tercatat(_ t: Transaksi, _ context: ModelContext, sekarang: Date = .now)
        -> (judul: String, isi: String, lunas: Bool)
    {
        let lunas = Pencatat.lunasLewatKartu(t) && t.bills?.pemasukan == false ? t.bills?.nama : nil
        let judul = lunas.map { "\($0) Lunas" } ?? "Pencatatan \(t.judul) Berhasil"
        let isi = (try? Pencatat.ringkasanHasil(t, context)) ?? Pencatat.ringkasan(t)
        // Sudah dibaca: pemilik baru saja mengonfirmasinya.
        for lama in baris(t.id, context) where [.tercatat, .lunas].contains(lama.jenis) { context.delete(lama) }
        tulis(lunas == nil ? .tercatat : .lunas, judul, isi, sasaran: t.id, tanggal: sekarang, dibaca: true, context)
        return (judul, isi, lunas != nil)
    }

    /// Satu baris per hasil baca. Hasilnya isi notifikasinya, kosong bila belum ada yang terbaca.
    @discardableResult
    public static func perluDicek(_ p: PerluDicek, _ context: ModelContext, sekarang: Date = .now) -> String {
        let isi = isiPerluDicek(p)
        if let lama = baris(p.id, context).first(where: { $0.jenis == .perluDicek }) {
            // Nama dari layar datang sesudah kabar cadangannya ditulis.
            if lama.isi != isi {
                lama.isi = isi
                try? context.simpanAtauBatal()
            }
        } else {
            tulis(.perluDicek, "Transaksi Perlu Dicek", isi, sasaran: p.id, tanggal: sekarang, dibaca: false, context)
        }
        return isi
    }

    public static func dilewati(_ context: ModelContext, sekarang: Date = .now) {
        tulis(
            .dilewati, "Tidak Dicatat Lagi", PengenalPocket.isiKabarDilewati, sasaran: nil, tanggal: sekarang,
            dibaca: true, context)
    }

    /// Lanjutan "Sudah" yang tidak mencatat: mengisi baris Bills Terlewat tempo itu, bukan menambah baris kedua.
    public static func susulan(
        _ judul: String, _ isi: String, bills: UUID, tempo: Date, _ context: ModelContext, kalender: Calendar = .renzo
    ) {
        // Jam 09.00 sehari sesudah tempo: sama dengan `perbarui`, dan `jatuhTempo(_:)` menghitung balik darinya.
        let besoknya = kalender.date(byAdding: .day, value: 1, to: tempo)!
        let tanggal = kalender.date(bySettingHour: 9, minute: 0, second: 0, of: besoknya)!
        if let lama = baris(bills, context).first(where: {
            $0.jenis == .billsTerlewat && kalender.isDate($0.tanggal, inSameDayAs: tanggal)
        }) {
            (lama.judul, lama.isi, lama.dibaca) = (judul, isi, false)
            try? context.simpanAtauBatal()
        } else {
            tulis(.billsTerlewat, judul, isi, sasaran: bills, tanggal: tanggal, dibaca: false, context)
        }
    }

    /// Catatan `lama` dilebur ke `t`: barisnya ikut pindah, juga bila penggabungan itu tidak mengirim notifikasi.
    static func gantiBaris(_ lama: UUID, ke t: Transaksi, _ context: ModelContext) {
        for k in baris(lama, context) where [.tercatat, .lunas].contains(k.jenis) {
            (k.sasaran, k.judul, k.isi) = (t.id, "Pencatatan \(t.judul) Berhasil", Pencatat.ringkasan(t))
        }
    }

    /// Kabar "Perlu Dicek" yang dijadwalkan atau masih tampil untuk hasil baca itu. Diganti hanya oleh tes, yang tidak
    /// punya pusat notifikasi.
    @TaskLocal static var tarik: @Sendable ([String]) -> Void = { id in
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        let pusat = UNUserNotificationCenter.current()
        pusat.removePendingNotificationRequests(withIdentifiers: id)
        pusat.removeDeliveredNotifications(withIdentifiers: id)
    }

    /// Hasil baca yang dihapus, lewat jalur mana pun, sudah diurus. Belum menyimpan.
    static func tandaiSelesai(_ context: ModelContext) {
        let selesai = context.deletedModelsArray.compactMap { ($0 as? PerluDicek)?.id }
        if !selesai.isEmpty { tarik(selesai.map(\.uuidString)) }
        for id in selesai {
            for k in baris(id, context) where k.jenis == .perluDicek { k.dibaca = true }
        }
    }

    private static func baris(_ sasaran: UUID, _ context: ModelContext) -> [Pemberitahuan] {
        let cari: UUID? = sasaran
        return (try? context.fetch(FetchDescriptor<Pemberitahuan>(predicate: #Predicate { $0.sasaran == cari }))) ?? []
    }

    private static func tulis(
        _ jenis: JenisPemberitahuan, _ judul: String, _ isi: String, sasaran: UUID?, tanggal: Date, dibaca: Bool,
        _ context: ModelContext
    ) {
        let kabar = Pemberitahuan(jenis: jenis, judul: judul, isi: isi, tanggal: tanggal)
        (kabar.sasaran, kabar.dibaca) = (sasaran, dibaca)
        context.insert(kabar)
        try? context.simpanAtauBatal()
    }
}
