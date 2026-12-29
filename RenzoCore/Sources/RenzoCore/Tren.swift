import Foundation

/// Pilihan di bawah grafik Tren (PRD §4.6). `periode` tampil sebagai "Bulan".
public enum SatuanTren: String, CaseIterable, Sendable { case hari, minggu, periode, tahun }

/// Satu titik grafik Tren. Isinya `mulai <= tanggal && tanggal < batas`.
public struct TitikTren: Hashable, Sendable {
    /// Awal hari pertama.
    public let mulai: Date
    /// Awal titik berikutnya; untuk minggu yang terpotong, awal hari sesudah batas Periode.
    public let batas: Date
    public let nilai: Int
}

public struct Tren: Equatable, Sendable {
    /// Urut dari yang terlama; tidak pernah kosong.
    public let titik: [TitikTren]
    /// Rata-rata dari titik yang tampil, dibulatkan ke bawah.
    public var rataRata: Int { titik.reduce(0) { $0 + $1.nilai } / titik.count }
    /// Kemarin, Minggu Lalu, Periode Lalu, atau Tahun Lalu; nil bila hanya ada satu titik.
    public var lalu: TitikTren? { titik.count > 1 ? titik[titik.count - 2] : nil }
    /// Hari Ini, Minggu Ini, Periode Ini, atau Tahun Ini.
    public var ini: TitikTren { titik.last! }
}

extension Hitung {
    /// Tren Pengeluaran atau Pemasukan, tanpa Transfer. Aturan Refund sama dengan `total`.
    /// - Hari: tiap hari di `periode`, sampai hari ini, atau sampai akhir Periode bila sudah lewat.
    /// - Minggu: minggu mulai Senin di `periode`, sama batas akhirnya dengan Hari; minggu pertama dan terakhir
    ///   boleh terpotong batas Periode.
    /// - Periode: sampai `periode`, paling banyak 6, tidak lebih awal dari Transaksi pertama.
    /// - Tahun: tahun kalender sejak Transaksi pertama sampai tahun `periode`, paling jauh tahun ini.
    public static func tren(
        _ transaksi: [Transaksi], pemasukan: Bool, satuan: SatuanTren, periode: Periode, hariIni: Date = .now,
        kalender: Calendar = .renzo
    ) -> Tren {
        let hariIni = kalender.startOfDay(for: hariIni)
        // Hari terakhir yang tampil, juga untuk Periode yang belum tiba: paling tidak hari pertamanya.
        let akhir = max(periode.mulai, min(hariIni, periode.selesai))
        let sampai = kalender.date(byAdding: .day, value: 1, to: akhir)!
        let pertama = transaksi.map(\.tanggal).min()
        var rentang: [Range<Date>] = []
        switch satuan {
        case .hari:
            var hari = periode.mulai
            while hari < sampai {
                let besok = kalender.date(byAdding: .day, value: 1, to: hari)!
                rentang.append(hari..<besok)
                hari = besok
            }
        case .minggu:
            var awal = periode.mulai
            while awal < sampai {
                let senin = kalender.dateInterval(of: .weekOfYear, for: awal)!.end
                rentang.append(awal..<min(senin, periode.batas))
                awal = senin
            }
        case .periode:
            var daftar = [periode]
            while daftar.count < 6, let pertama, pertama < daftar[0].mulai {
                let sebelum = kalender.date(byAdding: .day, value: -1, to: daftar[0].mulai)!
                daftar.insert(Periode(tanggalMulai: periode.tanggalMulai, memuat: sebelum, kalender: kalender), at: 0)
            }
            rentang = daftar.map { $0.mulai..<$0.batas }
        case .tahun:
            let ini = kalender.dateInterval(of: .year, for: akhir)!
            var awal = pertama.map { min(kalender.dateInterval(of: .year, for: $0)!.start, ini.start) } ?? ini.start
            while awal <= ini.start {
                let depan = kalender.date(byAdding: .year, value: 1, to: awal)!
                rentang.append(awal..<depan)
                awal = depan
            }
        }
        return Tren(
            titik: rentang.map { r in
                let jumlah = total(transaksi, di: r)
                return TitikTren(
                    mulai: r.lowerBound, batas: r.upperBound, nilai: pemasukan ? jumlah.pemasukan : jumlah.pengeluaran)
            })
    }
}
