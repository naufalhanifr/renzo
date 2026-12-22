import Foundation
import RenzoCore
import SwiftData
import UserNotifications

/// Notifikasi lokal H-1. Dipanggil saat app dibuka dan setiap Bills berubah atau dibayar.
enum PengingatBills {
    /// Mengganti seluruh jadwal lama. Izin notifikasi diminta hanya bila ada yang perlu diingatkan.
    // shortcut: hanya jatuh tempo berikutnya per Bills; bulan sesudahnya terjadwal saat app dibuka lagi.
    @MainActor static func jadwalkan(_ context: ModelContext) async throws {
        let daftar = Kabar.pengingat(try context.fetch(FetchDescriptor<Bills>()))
        let pusat = UNUserNotificationCenter.current()
        // Renzo tidak punya notifikasi lokal lain.
        pusat.removeAllPendingNotificationRequests()
        guard !daftar.isEmpty, try await pusat.requestAuthorization(options: [.alert, .sound]) else { return }
        for pengingat in daftar.prefix(64) {
            let isi = UNMutableNotificationContent()
            isi.title = "Bills jatuh tempo besok"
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
