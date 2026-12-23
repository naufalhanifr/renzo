import Foundation
import RenzoCore

/// Satu kartu hari di Home Daily.
struct RiwayatHari: Identifiable {
    enum Baris: Identifiable {
        case transaksi(Transaksi)
        case perluDicek(PerluDicek)

        var id: UUID {
            switch self {
            case .transaksi(let t): t.id
            case .perluDicek(let p): p.id
            }
        }

        var tanggal: Date {
            switch self {
            case .transaksi(let t): t.tanggal
            case .perluDicek(let p): p.tanggal
            }
        }
    }

    let id: Date
    let baris: [Baris]
    let masuk: Int
    let keluar: Int

    /// Hari terbaru di atas. Perlu dicek ikut tampil tetapi tidak dihitung; Refund mengurangi Pengeluaran asalnya.
    static func susun(_ transaksi: [Transaksi], _ perluDicek: [PerluDicek], di periode: Periode) -> [RiwayatHari] {
        let semua = (transaksi.map(Baris.transaksi) + Pencatat.tampil(perluDicek).map(Baris.perluDicek))
            .filter { periode.memuat($0.tanggal) }
        return Dictionary(grouping: semua) { Calendar.renzo.startOfDay(for: $0.tanggal) }
            .map { hari, baris in
                var masuk = 0, keluar = 0
                for case .transaksi(let t) in baris {
                    switch t.jenis {
                    case .pemasukan: masuk += t.nominal
                    case .pengeluaran: keluar += t.nominal - t.refund.reduce(0) { $0 + $1.nominal }
                    case .transfer, .penyesuaian, .refund: break
                    }
                }
                return RiwayatHari(
                    id: hari, baris: baris.sorted { $0.tanggal > $1.tanggal }, masuk: masuk, keluar: keluar)
            }
            .sorted { $0.id > $1.id }
    }
}
