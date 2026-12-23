import Foundation
import RenzoCore
import UserNotifications

/// Notifikasi lokal hasil catat otomatis. Izinnya diminta di dalam app; di sini hanya diperiksa.
/// Isinya hanya hasil baca, tidak pernah teks notifikasi aslinya.
@MainActor enum KabarCatat {
    static func tercatat(_ t: Transaksi, menggantikan lama: UUID?) async {
        if let lama {
            let pusat = UNUserNotificationCenter.current()
            pusat.removePendingNotificationRequests(withIdentifiers: [lama.uuidString])
            pusat.removeDeliveredNotifications(withIdentifiers: [lama.uuidString])
        }
        await kirim(
            id: t.id, kunci: "transaksi", judul: "Pencatatan \(t.judul) Berhasil", isi: Pencatat.ringkasan(t),
            tersembunyi: "Transaksi tercatat")
    }

    static func perluDicek(_ p: PerluDicek) async {
        let isi = [p.judul, p.nominal.map(Rupiah.teks) ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        await kirim(
            id: p.id, kunci: "perluDicek", judul: "Transaksi Perlu Dicek",
            isi: isi.isEmpty ? "Buka Renzo untuk melengkapinya." : isi, tersembunyi: "Transaksi perlu dicek")
    }

    /// `userInfo` hanya id, supaya FE bisa membuka layarnya.
    private static func kirim(id: UUID, kunci: String, judul: String, isi: String, tersembunyi: String) async {
        let pusat = UNUserNotificationCenter.current()
        let izin = await pusat.notificationSettings().authorizationStatus
        guard izin == .authorized || izin == .provisional else { return }
        // Saat Show Previews mati, judul dan isi diganti teks umum ini.
        pusat.setNotificationCategories(
            Set(
                ["Transaksi tercatat", "Transaksi perlu dicek"].map {
                    UNNotificationCategory(
                        identifier: $0, actions: [], intentIdentifiers: [], hiddenPreviewsBodyPlaceholder: $0,
                        options: [])
                }))
        let konten = UNMutableNotificationContent()
        konten.title = judul
        konten.body = isi
        konten.sound = .default
        konten.categoryIdentifier = tersembunyi
        konten.userInfo = [kunci: id.uuidString]
        // Gagal mengirim notifikasi tidak membatalkan pencatatan.
        try? await pusat.add(UNNotificationRequest(identifier: id.uuidString, content: konten, trigger: nil))
    }
}
