import Foundation
import RenzoCore
import SwiftData
import UserNotifications

/// Pengingat H-1 dan pertanyaan "udah kepotong/dibayar?". Dipanggil saat app dibuka dan setiap Bills berubah atau
/// dibayar.
enum PengingatBills {
    static let kategoriTanya = "bills-tanya"
    static let kategoriIngat = "bills-ingat"
    static let aksiSudah = "sudah"
    static let aksiBelum = "belum"

    /// Mengganti seluruh jadwal lama dan menarik pertanyaan yang sudah terjawab. Izin notifikasi diminta hanya bila ada
    /// yang perlu dijadwalkan, dan tidak pernah dari latar belakang (`mintaIzin: false`).
    @MainActor static func jadwalkan(_ context: ModelContext, mintaIzin: Bool = true) async throws {
        let bills = try context.fetch(FetchDescriptor<Bills>())
        let daftar = Kabar.jadwal(bills)
        Kabar.catatJadwal(daftar, bills)
        let pusat = UNUserNotificationCenter.current()
        let basi = await pusat.deliveredNotifications().filter { n in
            guard let (id, tempo) = sasaran(n.request.content.userInfo) else { return false }
            return (try? Kabar.masihDitanya(id, tempo: tempo, context)) == nil
        }.map(\.request.identifier)
        pusat.removeDeliveredNotifications(withIdentifiers: basi)
        if !mintaIzin, await pusat.notificationSettings().authorizationStatus != .authorized { return }
        // Hanya milik jadwal Bills: notifikasi catat otomatis punya id sendiri.
        let lama = await pusat.pendingNotificationRequests().map(\.identifier)
            .filter { $0.hasPrefix("bills-") || $0.hasPrefix("tanya-") }
        pusat.removePendingNotificationRequests(withIdentifiers: lama)
        guard !daftar.isEmpty, try await pusat.requestAuthorization(options: [.alert, .sound]) else { return }
        KabarCatat.daftarkanKategori()
        for pengingat in daftar {
            let isi = UNMutableNotificationContent()
            isi.title = pengingat.judul
            isi.body = pengingat.isi
            isi.sound = .default
            isi.categoryIdentifier = pengingat.bills == nil ? kategoriIngat : kategoriTanya
            if let id = pengingat.bills, let tempo = pengingat.tempo {
                isi.userInfo = info(id, tempo)
            }
            let kapan = Calendar.renzo.dateComponents([.year, .month, .day, .hour, .minute], from: pengingat.waktu)
            try await pusat.add(
                UNNotificationRequest(
                    identifier: pengingat.id, content: isi,
                    trigger: UNCalendarNotificationTrigger(dateMatching: kapan, repeats: false)))
        }
    }

    static func info(_ id: UUID, _ tempo: Date) -> [String: Any] {
        ["bills": id.uuidString, "tempo": tempo.timeIntervalSince1970]
    }

    /// Bills dan jatuh tempo yang dibawa notifikasi pertanyaan atau susulannya.
    static func sasaran(_ info: [AnyHashable: Any]) -> (id: UUID, tempo: Date)? {
        guard let id = (info["bills"] as? String).flatMap(UUID.init), let detik = info["tempo"] as? Double
        else { return nil }
        return (id, Date(timeIntervalSince1970: detik))
    }

    /// Tombol "Sudah"/"Belum". `false` bila bukan salah satunya (ketukan biasa: app yang membuka layarnya).
    @MainActor static func tanggapi(aksi: String, info: [AnyHashable: Any], _ context: ModelContext) async -> Bool {
        guard aksi == aksiSudah || aksi == aksiBelum, let (id, tempo) = sasaran(info) else { return false }
        if aksi == aksiBelum {
            Kabar.jawabBelum(id, tempo: tempo)
        } else {
            do {
                switch try Kabar.jawabSudah(id, tempo: tempo, context) {
                case .tercatat(let t): await KabarCatat.tercatat(t, menggantikan: nil, context)
                case .adaMirip(let bills):
                    await KabarCatat.susulan(bills.nama, "Udah ada catatan yang mirip. Ketuk buat pilih.", "mirip", id, tempo, context)
                case .tanyaSaldo(let bills):
                    await KabarCatat.susulan(bills.nama, "\(bills.nama) belum dicatat. Ketuk buat lanjut.", "saldo", id, tempo, context)
                case .basi: break
                }
            } catch {
                // Pocket atau Kategori Bills kosong, atau gagal menyimpan: tidak diam.
                if let bills = try? Kabar.masihDitanya(id, tempo: tempo, context) {
                    await KabarCatat.susulan(bills.nama, "\(bills.nama) belum dicatat. Ketuk buat lanjut.", "lanjut", id, tempo, context)
                }
            }
        }
        try? await jadwalkan(context, mintaIzin: false)
        return true
    }
}
