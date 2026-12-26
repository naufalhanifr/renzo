import Foundation
import RenzoCore
import SwiftData
import UserNotifications

/// Notifikasi lokal hasil pencatatan. Izinnya diminta di dalam app; di sini hanya diperiksa.
/// Isinya hanya hasil baca, tidak pernah teks notifikasi aslinya.
@MainActor enum KabarCatat {
    /// Satu pengingat sehari jam 20.00 selagi masih ada yang menunggu. Dipanggil setiap jumlahnya bisa berubah.
    static func ingatkanDicek(_ context: ModelContext) async {
        let pusat = UNUserNotificationCenter.current()
        let id = "perlu-dicek"
        guard let isi = try? Kabar.pengingatDicek(context) else {
            pusat.removePendingNotificationRequests(withIdentifiers: [id])
            pusat.removeDeliveredNotifications(withIdentifiers: [id])
            return
        }
        guard await pusat.notificationSettings().authorizationStatus == .authorized else { return }
        let kabar = UNMutableNotificationContent()
        kabar.title = "Perlu Dicek"
        kabar.body = isi
        kabar.sound = .default
        kabar.userInfo = ["perluDicek": id]
        // Id sama: jadwal lama diganti.
        try? await pusat.add(
            UNNotificationRequest(
                identifier: id, content: kabar,
                trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: 20, minute: 0), repeats: true)))
    }

    static func tercatat(_ t: Transaksi, menggantikan lama: UUID?, _ context: ModelContext) async {
        if let lama {
            let pusat = UNUserNotificationCenter.current()
            pusat.removePendingNotificationRequests(withIdentifiers: [lama.uuidString])
            pusat.removeDeliveredNotifications(withIdentifiers: [lama.uuidString])
        }
        let baris = Kabar.tercatat(t, context)
        // Dibaca sebelum menunggu pengiriman: selama itu Transaksinya bisa sudah di-Undo atau dihapus.
        let adaBills = t.bills != nil
        // Terkunci: tanpa nominal, Judul, dan Pocket.
        await kirim(
            id: t.id, kunci: "transaksi",
            judul: hpTerkunci ? (baris.lunas ? "Bills Lunas" : "Transaksi Tercatat") : baris.judul,
            isi: hpTerkunci ? "Buka Renzo untuk melihatnya." : baris.isi,
            tersembunyi: baris.lunas ? "Bills Lunas" : "Transaksi tercatat")
        // Lunas: pengingat dan pertanyaan tempo itu ditarik.
        if adaBills { try? await PengingatBills.jadwalkan(context, mintaIzin: false) }
    }

    /// Kategori notifikasi Renzo, didaftarkan di satu tempat: `setNotificationCategories` mengganti seluruh daftar.
    /// Dipanggil saat app diluncurkan, juga di latar belakang, supaya tombol "Sudah"/"Belum" ada.
    static func daftarkanKategori() {
        // "Sudah" mengubah uang dan "Belum" jadwalnya: keduanya minta kunci dibuka, tanpa membuka app.
        let tombol = [(PengingatBills.aksiSudah, "Sudah"), (PengingatBills.aksiBelum, "Belum")].map {
            UNNotificationAction(identifier: $0.0, title: $0.1, options: [.authenticationRequired])
        }
        // Saat Show Previews mati, judul dan isi diganti teks umum ini.
        let daftar = [
            ("Transaksi tercatat", "Transaksi tercatat", []), ("Transaksi perlu dicek", "Transaksi perlu dicek", []),
            ("Bills Lunas", "Bills Lunas", []),
            ("Tidak Dicatat Lagi", "Tidak Dicatat Lagi", []),
            ("Notifikasi Tidak Terbaca", "Notifikasi Tidak Terbaca", []),
            (PengingatBills.kategoriIngat, "Pengingat Jadwal", []), (PengingatBills.kategoriTanya, "Pengingat Jadwal", tombol),
        ].map { id, umum, aksi in
            UNNotificationCategory(
                identifier: id, actions: aksi, intentIdentifiers: [], hiddenPreviewsBodyPlaceholder: umum, options: [])
        }
        UNUserNotificationCenter.current().setNotificationCategories(Set(daftar))
    }

    /// Sesudah "Sudah" yang tidak mencatat: diketuk membuka app di Bills itu.
    static func susulan(
        _ nama: String, _ isi: String, _ lanjut: String, _ bills: UUID, _ tempo: Date, _ context: ModelContext
    ) async {
        Kabar.susulan(nama, isi, bills: bills, tempo: tempo, context)
        var info = PengingatBills.info(bills, tempo)
        info["lanjut"] = lanjut
        await kirim(
            id: bills, pengenal: "susulan-\(bills.uuidString)", info: info, judul: nama, isi: isi,
            tersembunyi: PengingatBills.kategoriIngat)
    }

    static func perluDicek(_ p: PerluDicek, sesudah: TimeInterval? = nil) async {
        let baris = p.modelContext.map { Kabar.perluDicek(p, $0) } ?? ""
        // Terjadwal bisa tampil sesudah HP dikunci: tanpa nominal dan Pocket.
        let isi = hpTerkunci || sesudah != nil ? "" : baris
        await kirim(
            id: p.id, kunci: "perluDicek", sesudah: sesudah, judul: "Transaksi Perlu Dicek",
            isi: isi.isEmpty ? "Buka Renzo untuk melengkapinya." : isi, tersembunyi: "Transaksi perlu dicek")
    }

    /// `userInfo`-nya tidak dirutekan: diketuk hanya membuka Renzo.
    static func tidakTerbaca(_ kabar: Pemberitahuan) async {
        await kirim(
            id: kabar.id, kunci: "tidakTerbaca", judul: kabar.judul, isi: kabar.isi, tersembunyi: kabar.judul)
    }

    static func dilewati(_ context: ModelContext) async {
        Kabar.dilewati(context)
        await kirim(
            id: UUID(), judul: "Tidak Dicatat Lagi", isi: PengenalPocket.isiKabarDilewati,
            tersembunyi: "Tidak Dicatat Lagi")
    }

    /// Popup app chat yang direm: satu notifikasi per app, diperbarui jumlahnya.
    static func direm(_ p: PerluDicek, ke: Int) async {
        let app = p.namaApp ?? ""
        if let context = p.modelContext { Kabar.perluDicek(p, context) }
        await kirim(
            id: p.id, pengenal: "rem-\(app)", kunci: "perluDicek", judul: "Transaksi Perlu Dicek",
            isi: "\(ke) dari \(app) menunggu di Perlu Dicek.", tersembunyi: "Transaksi perlu dicek")
    }

    static func diizinkan() async -> Bool {
        let izin = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return izin == .authorized || izin == .provisional
    }

    /// `userInfo` hanya id, supaya FE bisa membuka layarnya.
    private static func kirim(
        id: UUID, pengenal: String? = nil, kunci: String = "", info: [String: Any]? = nil,
        sesudah: TimeInterval? = nil, judul: String, isi: String,
        tersembunyi: String
    ) async {
        let pusat = UNUserNotificationCenter.current()
        guard await diizinkan() else { return }
        daftarkanKategori()
        let konten = UNMutableNotificationContent()
        konten.title = judul
        konten.body = isi
        konten.sound = .default
        konten.categoryIdentifier = tersembunyi
        konten.userInfo = info ?? [kunci: id.uuidString]
        // Gagal mengirim notifikasi tidak membatalkan pencatatan.
        try? await pusat.add(UNNotificationRequest(identifier: pengenal ?? id.uuidString, content: konten,
            trigger: sesudah.map { UNTimeIntervalNotificationTrigger(timeInterval: $0, repeats: false) }))
    }
}
