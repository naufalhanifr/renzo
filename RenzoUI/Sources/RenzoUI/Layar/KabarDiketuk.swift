import RenzoCore
import SwiftData
import SwiftUI
import UserNotifications

/// Notifikasi hasil catat otomatis di sisi app: izinnya, ketukannya, dan pembersihannya.
@MainActor @Observable public final class KabarDiketuk: NSObject, @MainActor UNUserNotificationCenterDelegate {
    public static let bersama = KabarDiketuk()

    enum Tujuan: Equatable { case transaksi(UUID), perluDicek }

    /// Disimpan sampai app terbuka kuncinya.
    fileprivate(set) var tujuan: Tujuan?

    /// Harus dipanggil sebelum app selesai diluncurkan, supaya ketukan yang membuka app ikut diterima.
    public func pasang() { UNUserNotificationCenter.current().delegate = self }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        if let id = (info["transaksi"] as? String).flatMap(UUID.init) {
            tujuan = .transaksi(id)
        } else if info["perluDicek"] != nil {
            tujuan = .perluDicek
        }
    }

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
        case transaksi(Transaksi), perluDicek

        var id: String {
            switch self {
            case .transaksi(let t): t.id.uuidString
            case .perluDicek: "perluDicek"
            }
        }
    }

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var fase
    @Environment(\.menungguKunci) private var menungguKunci
    @State private var layar: Layar?
    @State private var dibuang: Transaksi?
    @State private var pesan: PesanToast?

    func body(content: Content) -> some View {
        content
            // Lapisan tersendiri, bukan dorongan dari akar: tetap tampil di atas layar yang sedang terbuka tanpa
            // menutupnya, jadi isian yang belum disimpan tidak hilang.
            // shortcut: bila sebuah lembar sedang terbuka, layarnya baru tampil sesudah lembarnya ditutup.
            .fullScreenCover(item: $layar, onDismiss: hapus) { layar in
                NavigationStack {
                    switch layar {
                    case .transaksi(let t):
                        DetailTransaksi(transaksi: t) {
                            dibuang = t
                            self.layar = nil
                        }
                    case .perluDicek: DaftarPerluDicek()
                    }
                }
            }
            .toast($pesan)
            .task(id: Keadaan(terbuka: fase == .active && !menungguKunci, tujuan: KabarDiketuk.bersama.tujuan)) {
                guard fase == .active, !menungguKunci else { return }
                switch KabarDiketuk.bersama.tujuan {
                // Transaksi yang sudah dihapus: tetap di Home.
                case .transaksi(let id):
                    let cari = FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })
                    if let t = try? context.fetch(cari).first { layar = .transaksi(t) }
                case .perluDicek: layar = .perluDicek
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
        guard let t = dibuang else { return }
        dibuang = nil
        pesan = hapusTransaksi(t, context)
    }
}
