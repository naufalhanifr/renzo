import Foundation
import RenzoCore
import SwiftData
import UserNotifications

/// Notifikasi lokal H-1. Dipanggil saat app dibuka dan setiap Bills berubah atau dibayar.
enum PengingatBills {
    /// Mengganti seluruh jadwal lama. Izin notifikasi diminta hanya bila ada yang perlu diingatkan, dan tidak
    /// pernah dari intent latar belakang (`mintaIzin: false`).
    // shortcut: hanya tiga jatuh tempo per Bills; selebihnya terjadwal saat app dibuka lagi.
    @MainActor static func jadwalkan(_ context: ModelContext, mintaIzin: Bool = true) async throws {
        let daftar = Kabar.pengingat(try context.fetch(FetchDescriptor<Bills>()))
        let pusat = UNUserNotificationCenter.current()
        if !mintaIzin, await pusat.notificationSettings().authorizationStatus != .authorized { return }
        // Hanya milik Pengingat: notifikasi catat otomatis punya id sendiri.
        let lama = await pusat.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("bills-") }
        pusat.removePendingNotificationRequests(withIdentifiers: lama)
        guard !daftar.isEmpty, try await pusat.requestAuthorization(options: [.alert, .sound]) else { return }
        for pengingat in daftar {
            let isi = UNMutableNotificationContent()
            isi.title = "Bills Jatuh Tempo Besok"
            isi.body = pengingat.isi
            isi.sound = .default
            let kapan = Calendar.renzo.dateComponents([.year, .month, .day, .hour, .minute], from: pengingat.waktu)
            try await pusat.add(
                UNNotificationRequest(
                    identifier: pengingat.id, content: isi,
                    trigger: UNCalendarNotificationTrigger(dateMatching: kapan, repeats: false)))
        }
    }
}
