import Foundation
import RenzoCore
import SwiftData
import UserNotifications

/// Notifikasi lokal hasil pencatatan. Izinnya diminta di dalam app; di sini hanya diperiksa.
/// Isinya hanya hasil baca, tidak pernah teks notifikasi aslinya.
@MainActor enum KabarCatat {
    static func tercatat(_ t: Transaksi, menggantikan lama: UUID?, _ context: ModelContext) async {
        if let lama {
            let pusat = UNUserNotificationCenter.current()
            pusat.removePendingNotificationRequests(withIdentifiers: [lama.uuidString])
            pusat.removeDeliveredNotifications(withIdentifiers: [lama.uuidString])
        }
        let isi = (try? Pencatat.ringkasanHasil(t, context)) ?? Pencatat.ringkasan(t)
        // Terkunci: tanpa nominal, Judul, dan Pocket.
        let lunas = Pencatat.lunasLewatKartu(t) ? t.bills?.nama : nil
        await kirim(
            id: t.id, kunci: "transaksi",
            judul: hpTerkunci
                ? (lunas == nil ? "Transaksi Tercatat" : "Bills Lunas")
                : lunas.map { "\($0) Lunas" } ?? "Pencatatan \(t.judul) Berhasil",
            isi: hpTerkunci ? "Buka Renzo untuk melihatnya." : isi,
            tersembunyi: lunas == nil ? "Transaksi tercatat" : "Bills Lunas")
        // Lunas: pengingat dan pertanyaan tempo itu ditarik.
        if t.bills != nil { try? await PengingatBills.jadwalkan(context, mintaIzin: false) }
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
            (PengingatBills.kategoriIngat, "Pengingat Bills", []), (PengingatBills.kategoriTanya, "Pengingat Bills", tombol),
        ].map { id, umum, aksi in
            UNNotificationCategory(
                identifier: id, actions: aksi, intentIdentifiers: [], hiddenPreviewsBodyPlaceholder: umum, options: [])
        }
        UNUserNotificationCenter.current().setNotificationCategories(Set(daftar))
    }

    /// Sesudah "Sudah" yang tidak mencatat: diketuk membuka app di Bills itu.
    static func susulan(_ nama: String, _ isi: String, _ lanjut: String, _ bills: UUID, _ tempo: Date) async {
        var info = PengingatBills.info(bills, tempo)
        info["lanjut"] = lanjut
        await kirim(
            id: bills, pengenal: "susulan-\(bills.uuidString)", info: info, judul: nama, isi: isi,
            tersembunyi: PengingatBills.kategoriIngat)
    }

    static func perluDicek(_ p: PerluDicek) async {
        let isi = hpTerkunci
            ? "" : [p.judul, p.nominal.map(Rupiah.teks) ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        await kirim(
            id: p.id, kunci: "perluDicek", judul: "Transaksi Perlu Dicek",
            isi: isi.isEmpty ? "Buka Renzo untuk melengkapinya." : isi, tersembunyi: "Transaksi perlu dicek")
    }

    static func dilewati(_ pengenal: String) async {
        let dari = hpTerkunci ? "kantong itu" : pengenal
        await kirim(
            id: UUID(), judul: "Tidak Dicatat Lagi",
            isi: "Transaksi dari \(dari) akan dilewati. Sambungkan ulang app di Pocket kalau berubah pikiran.",
            tersembunyi: "Tidak Dicatat Lagi")
    }

    /// Popup app chat yang direm: satu notifikasi per app, diperbarui jumlahnya.
    static func direm(_ p: PerluDicek, ke: Int) async {
        let app = p.namaApp ?? ""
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
        id: UUID, pengenal: String? = nil, kunci: String = "", info: [String: Any]? = nil, judul: String, isi: String,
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
        try? await pusat.add(UNNotificationRequest(identifier: pengenal ?? id.uuidString, content: konten, trigger: nil))
    }
}
