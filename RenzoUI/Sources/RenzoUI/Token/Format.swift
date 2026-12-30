import RenzoCore
import SwiftUI

enum Tanggal {
    /// `Sabtu, 19 Des 2026`
    static func hari(_ tanggal: Date) -> String { teks(tanggal, "EEEE, d MMM yyyy") }
    /// `19 Des 2026, 12.30`
    static func lengkap(_ tanggal: Date) -> String { teks(tanggal, "d MMM yyyy, HH.mm") }
    /// `19 Des 2026`
    static func tanpaHari(_ tanggal: Date) -> String { teks(tanggal, "d MMM yyyy") }
    /// `Rab, 30 Des 2026`
    static func hariPendek(_ tanggal: Date) -> String { teks(tanggal, "EEE, d MMM yyyy") }
    /// `Des`
    static func bulan(_ tanggal: Date) -> String { teks(tanggal, "MMM") }
    /// `19 Des`
    static func pendek(_ tanggal: Date) -> String { teks(tanggal, "d MMM") }
    /// `12.30`
    static func jam(_ tanggal: Date) -> String { teks(tanggal, "HH.mm") }

    private static func teks(_ tanggal: Date, _ pola: String) -> String {
        let format = DateFormatter()
        format.calendar = .renzo
        format.locale = Calendar.renzo.locale
        format.dateFormat = pola
        return format.string(from: tanggal)
    }
}

extension JenisTransaksi {
    /// Tanda di depan nominal: minus untuk Pengeluaran, plus untuk Pemasukan dan Refund, tanpa tanda untuk Transfer.
    func teks(_ nominal: Int) -> String {
        switch self {
        case .pengeluaran: Rupiah.teks(-nominal)
        // Nol selalu "Rp 0" tanpa tanda.
        case .pemasukan, .refund: (nominal == 0 ? "" : "+") + Rupiah.teks(nominal)
        case .transfer, .penyesuaian: Rupiah.teks(nominal)
        }
    }

    var warna: Color {
        switch self {
        case .pengeluaran: Warna.pengeluaran
        case .pemasukan: Warna.pemasukan
        case .refund, .transfer, .penyesuaian: Warna.teksPrimary
        }
    }
}
