import Foundation

extension Calendar {
    /// Masehi, Indonesia, minggu mulai Senin; tidak ikut pengaturan kalender HP.
    public static var renzo: Calendar {
        var kalender = Calendar(identifier: .gregorian)
        kalender.locale = Locale(identifier: "id_ID")
        kalender.firstWeekday = 2
        return kalender
    }
}

public struct Periode: Hashable, Sendable {
    /// Awal hari pertama.
    public let mulai: Date
    /// Awal hari terakhir.
    public let selesai: Date
    /// Awal Periode berikutnya. Isi Periode: `mulai <= tanggal && tanggal < batas`.
    public let batas: Date
    /// `1 Des – 31 Des 2026`, atau `25 Des 2026 – 24 Jan 2027` bila berganti tahun.
    public let label: String
    let tanggalMulai: Int

    /// Bila tanggal mulai tidak ada di suatu bulan, Periode mulai di hari terakhir bulan itu.
    public init(tanggalMulai: Int, memuat tanggal: Date, kalender: Calendar = .renzo) {
        let bulanIni = kalender.dateInterval(of: .month, for: tanggal)!.start
        func awal(_ geser: Int) -> Date {
            kalender.tanggal(tanggalMulai, diBulan: kalender.date(byAdding: .month, value: geser, to: bulanIni)!)
        }
        self.tanggalMulai = tanggalMulai
        let sudahMulai = tanggal >= awal(0)
        mulai = sudahMulai ? awal(0) : awal(-1)
        batas = sudahMulai ? awal(1) : awal(0)
        selesai = kalender.date(byAdding: .day, value: -1, to: batas)!

        let bulan = ["Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des"]
        let a = kalender.dateComponents([.day, .month, .year], from: mulai)
        let b = kalender.dateComponents([.day, .month, .year], from: selesai)
        label =
            "\(a.day!) \(bulan[a.month! - 1])" + (a.year == b.year ? "" : " \(a.year!)")
            + " – \(b.day!) \(bulan[b.month! - 1]) \(b.year!)"
    }

    public func memuat(_ tanggal: Date) -> Bool { mulai <= tanggal && tanggal < batas }
}

extension Calendar {
    /// Tanggal tanpa jam disimpan pukul 12.00 supaya harinya tidak bergeser saat zona waktu pindah.
    func siang(_ tanggal: Date) -> Date { date(bySettingHour: 12, minute: 0, second: 0, of: tanggal)! }

    /// Tanggal ke-`hari` di bulan itu, atau hari terakhir bila bulannya lebih pendek.
    func tanggal(_ hari: Int, diBulan bulan: Date) -> Date {
        let awal = dateInterval(of: .month, for: bulan)!.start
        let jumlah = range(of: .day, in: .month, for: awal)!.count
        return date(byAdding: .day, value: min(max(hari, 1), jumlah) - 1, to: awal)!
    }
}
