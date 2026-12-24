import RenzoCore
import SwiftData
import SwiftUI
import UserNotifications

/// Notifikasi hasil catat otomatis di sisi app: izinnya, ketukannya, dan pembersihannya.
@MainActor @Observable public final class KabarDiketuk: NSObject, @MainActor UNUserNotificationCenterDelegate {
    public static let bersama = KabarDiketuk()

    enum Tujuan: Equatable { case transaksi(UUID), perluDicek, bills(UUID, tempo: Date, lanjut: String?), kartu(UUID) }

    /// Diisi app dari Intents, yang tidak bisa diimpor di sini: tombol "Sudah"/"Belum" dan sasaran Pengingat Bills.
    private var tanggapi: (@MainActor (String, [AnyHashable: Any]) async -> Bool)?
    private var sasaran: (([AnyHashable: Any]) -> (id: UUID, tempo: Date)?)?

    /// Disimpan sampai app terbuka kuncinya.
    fileprivate(set) var tujuan: Tujuan?

    /// Harus dipanggil sebelum app selesai diluncurkan, supaya ketukan yang membuka app ikut diterima.
    public func pasang(
        tanggapi: @escaping @MainActor (String, [AnyHashable: Any]) async -> Bool,
        sasaran: @escaping ([AnyHashable: Any]) -> (id: UUID, tempo: Date)?
    ) {
        self.tanggapi = tanggapi
        self.sasaran = sasaran
        UNUserNotificationCenter.current().delegate = self
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        // Ditunggu sampai selesai: app bisa hanya dibangunkan sebentar di latar belakang.
        if await tanggapi?(response.actionIdentifier, info) == true { return }
        if let bills = sasaran?(info) {
            tujuan = .bills(bills.id, tempo: bills.tempo, lanjut: info["lanjut"] as? String)
        } else if let id = (info["transaksi"] as? String).flatMap(UUID.init) {
            tujuan = .transaksi(id)
        } else if info["perluDicek"] != nil {
            tujuan = .perluDicek
        }
    }

    /// "Ubah di Renzo" di popup: kartu Konfirmasi Perlu Dicek itu, sesudah kunci dibuka.
    public func buka(kartu id: UUID) { tujuan = .kartu(id) }

    /// iOS hanya bertanya sekali; panggilan berikutnya langsung kembali.
    static func mintaIzin() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// Hanya hasil catat otomatis; Pengingat Bills dibiarkan.
    static func bersihkan() async {
        let pusat = UNUserNotificationCenter.current()
        let ids = await pusat.deliveredNotifications()
            .filter {
                let info = $0.request.content.userInfo
                return info["transaksi"] != nil || info["perluDicek"] != nil
            }
            .map(\.request.identifier)
        pusat.removeDeliveredNotifications(withIdentifiers: ids)
    }
}

extension View {
    /// Membuka layar tujuan notifikasi yang diketuk, sesudah kunci dibuka.
    public func bukaKabar() -> some View { modifier(BukaKabar()) }
}

private struct BukaKabar: ViewModifier {
    private struct Keadaan: Equatable {
        let terbuka: Bool
        let tujuan: KabarDiketuk.Tujuan?
    }

    private enum Layar: Identifiable {
        case transaksi(Transaksi), perluDicek, bills(TempoBills, lanjut: String?)

        var id: String {
            switch self {
            case .transaksi(let t): t.id.uuidString
            case .perluDicek: "perluDicek"
            case .bills(let item, let lanjut): item.id + (lanjut ?? "")
            }
        }
    }

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var fase
    @Environment(\.menungguKunci) private var menungguKunci
    @Environment(\.hariIni) private var hariIni
    @State private var layar: Layar?
    @Environment(\.billsBerubah) private var billsBerubah
    @State private var dibuang: Transaksi?
    @State private var billsDibuang: Bills?
    @State private var pesan: PesanToast?
    @State private var kartu: PerluDicek?

    func body(content: Content) -> some View {
        content
            // Lapisan tersendiri, bukan dorongan dari akar: tetap tampil di atas layar yang sedang terbuka tanpa
            // menutupnya, jadi isian yang belum disimpan tidak hilang.
            // shortcut: bila sebuah lembar sedang terbuka, layarnya baru tampil sesudah lembarnya ditutup.
            .halaman(tampil: Binding(get: { layar != nil }, set: { if !$0 { layar = nil } }), selesai: hapus) { tutup in
                switch layar {
                case .transaksi(let t):
                    DetailTransaksi(transaksi: t) {
                        dibuang = t
                        tutup()
                    }
                case .perluDicek: DaftarPerluDicek()
                case .bills(let item, let lanjut):
                    DetailBills(
                        bills: item.bills, tempoDibuka: item.tempo, hariIni: hariIni,
                        hapus: {
                            billsDibuang = item.bills
                            tutup()
                        }, lanjut: lanjut)
                case nil: EmptyView()
                }
            }
            .toast($pesan)
            .kartuKonfirmasi($kartu)
            .task(id: Keadaan(terbuka: fase == .active && !menungguKunci, tujuan: KabarDiketuk.bersama.tujuan)) {
                guard fase == .active, !menungguKunci else { return }
                switch KabarDiketuk.bersama.tujuan {
                // Transaksi yang sudah dihapus: tetap di Home.
                case .transaksi(let id):
                    let cari = FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })
                    if let t = try? context.fetch(cari).first { layar = .transaksi(t) }
                case .perluDicek: layar = .perluDicek
                // Sudah diurus: tidak ada yang dibuka.
                case .kartu(let id):
                    let cari = FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.id == id })
                    if let p = try? context.fetch(cari).first {
                        layar = nil
                        kartu = p
                    }
                // Sudah dihapus atau lunas: tetap di Home, tanpa dialog.
                case .bills(let id, let tempo, let lanjut):
                    if let b = try? Kabar.masihDitanya(id, tempo: tempo, context) {
                        // Yang mirip bisa masih di Perlu Dicek: belum ada catatan yang bisa dipilih di Detail Bills.
                        let calon = try? KelolaBills.calonPembayaran(b, jatuhTempo: tempo, context)
                        layar = lanjut == "mirip" && calon?.isEmpty == true
                            ? .perluDicek : .bills(TempoBills(bills: b, tempo: tempo), lanjut: lanjut)
                    }
                case nil: break
                }
                KabarDiketuk.bersama.tujuan = nil
                await KabarDiketuk.bersihkan()
                // Pemilik lama yang sudah menyambungkan app tetapi belum pernah ditanya.
                if (try? context.fetch(FetchDescriptor<Pocket>()))?.contains(where: { !$0.aplikasi.isEmpty }) == true {
                    await KabarDiketuk.mintaIzin()
                }
            }
    }

    private func hapus() {
        if let b = billsDibuang {
            billsDibuang = nil
            pesan = hapusBills(b, context, billsBerubah) { pesan = $0 }
        }
        guard let t = dibuang else { return }
        dibuang = nil
        pesan = hapusTransaksi(t, context, billsBerubah) { pesan = $0 }
    }
}
