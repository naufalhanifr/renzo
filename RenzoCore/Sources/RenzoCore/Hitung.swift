import Foundation

public enum StatusBills: Sendable { case akanDatang, lunas, terlewat }

/// Semua angka ringkasan dihitung dari Transaksi dan tidak pernah disimpan.
public enum Hitung {
    public struct Total: Equatable, Sendable {
        public var pemasukan = 0
        public var pengeluaran = 0
        public var total: Int { pemasukan - pengeluaran }
    }

    public static func saldo(_ pocket: Pocket) -> Int {
        pocket.transaksi.reduce(pocket.saldoAwal) { saldo, t in
            switch t.jenis {
            case .pemasukan, .refund, .penyesuaian: saldo + t.nominal
            case .pengeluaran, .transfer: saldo - t.nominal
            }
        } + pocket.transferMasuk.reduce(0) { $0 + $1.nominal }
    }

    /// Saldo total: Pocket yang disembunyikan tidak dihitung.
    public static func saldoTotal(_ pocket: [Pocket]) -> Int {
        pocket.reduce(0) { $1.disembunyikan ? $0 : $0 + saldo($1) }
    }

    /// Transfer dan Penyesuaian tidak dihitung. Refund mengurangi Pengeluaran di Periode Pengeluaran asalnya,
    /// jadi `transaksi` harus memuat refund walaupun tanggal refund-nya di luar Periode.
    public static func total(_ transaksi: [Transaksi], di periode: Periode) -> Total {
        transaksi.reduce(into: Total()) { hasil, t in
            switch t.jenis {
            case .pemasukan where periode.memuat(t.tanggal): hasil.pemasukan += t.nominal
            default: hasil.pengeluaran += pengeluaran(t, periode)
            }
        }
    }

    /// Terpakai per Kategori Budget di Periode itu. Aturan refund sama dengan `total`.
    public static func pemakaianBudget(_ budget: Budget, _ transaksi: [Transaksi], di periode: Periode) -> Int {
        transaksi.reduce(0) { jumlah, t in
            let kategori = t.jenis == .refund ? t.refundDari?.kategori : t.kategori
            return kategori?.id == budget.kategori?.id ? jumlah + pengeluaran(t, periode) : jumlah
        }
    }

    private static func pengeluaran(_ t: Transaksi, _ periode: Periode) -> Int {
        switch t.jenis {
        case .pengeluaran where periode.memuat(t.tanggal): t.nominal
        case .refund where t.refundDari.map({ periode.memuat($0.tanggal) }) == true: -t.nominal
        default: 0
        }
    }

    // MARK: Bills

    /// Jatuh tempo Bills di dalam Periode. Tanggal 29–31 jatuh di hari terakhir bila bulannya lebih pendek.
    public static func jatuhTempo(_ bills: Bills, di periode: Periode, kalender: Calendar = .renzo) -> [Date] {
        var hasil: [Date] = []
        var bulan = kalender.dateInterval(of: .month, for: periode.mulai)!.start
        while bulan < periode.batas {
            if let tanggal = jatuhTempo(bills, diBulan: bulan, kalender), periode.memuat(tanggal) {
                hasil.append(tanggal)
            }
            bulan = kalender.date(byAdding: .month, value: 1, to: bulan)!
        }
        return hasil
    }

    /// Yang ditagih di Periode itu, terlama dulu. Periode berjalan juga membawa yang belum Lunas dari satu
    /// Periode sebelumnya; yang lebih lama tidak ditagih lagi.
    public static func jatuhTempoDitagih(
        _ bills: Bills, di periode: Periode, hariIni: Date = .now, kalender: Calendar = .renzo
    ) -> [Date] {
        let sendiri = jatuhTempo(bills, di: periode, kalender: kalender)
        guard periode.memuat(hariIni) else { return sendiri }
        let lalu = Periode(tanggalMulai: periode.tanggalMulai, memuat: periode.mulai - 1, kalender: kalender)
        return jatuhTempo(bills, di: lalu, kalender: kalender).filter { !dibayar(bills, $0, kalender) } + sendiri
    }

    /// Jatuh tempo pertama yang belum dibayar mulai `sejak`. Dipakai saat Periode ini tidak punya jatuh tempo.
    public static func jatuhTempoBerikutnya(_ bills: Bills, sejak: Date, kalender: Calendar = .renzo) -> Date {
        let awalHari = kalender.startOfDay(for: sejak)
        var bulan = kalender.dateInterval(of: .month, for: max(awalHari, bills.jatuhTempoPertama))!.start
        while true {
            if let tanggal = jatuhTempo(bills, diBulan: bulan, kalender), tanggal >= awalHari,
                !dibayar(bills, tanggal, kalender)
            {
                return tanggal
            }
            bulan = kalender.date(byAdding: .month, value: 1, to: bulan)!
        }
    }

    public static func statusBills(
        _ bills: Bills, jatuhTempo: Date, hariIni: Date, kalender: Calendar = .renzo
    ) -> StatusBills {
        if dibayar(bills, jatuhTempo, kalender) { return .lunas }
        return kalender.startOfDay(for: jatuhTempo) < kalender.startOfDay(for: hariIni) ? .terlewat : .akanDatang
    }

    /// Jumlah nominal `jatuhTempoDitagih` yang belum Lunas, termasuk Subscription dan yang Terlewat.
    public static func billsBelumLunas(
        _ bills: [Bills], di periode: Periode, hariIni: Date = .now, kalender: Calendar = .renzo
    ) -> Int {
        bills.reduce(0) { jumlah, b in
            let belum = jatuhTempoDitagih(b, di: periode, hariIni: hariIni, kalender: kalender)
                .filter { !dibayar(b, $0, kalender) }
            return jumlah + b.nominal * belum.count
        }
    }

    private static func jatuhTempo(_ bills: Bills, diBulan bulan: Date, _ kalender: Calendar) -> Date? {
        let pertama = kalender.dateComponents([.day, .month], from: bills.jatuhTempoPertama)
        if bills.ulang == .tahunan, kalender.component(.month, from: bulan) != pertama.month { return nil }
        let tanggal = kalender.tanggal(pertama.day!, diBulan: bulan)
        return tanggal >= kalender.startOfDay(for: bills.jatuhTempoPertama) ? tanggal : nil
    }

    private static func dibayar(_ bills: Bills, _ jatuhTempo: Date, _ kalender: Calendar) -> Bool {
        // Per bulan, bukan per hari: tanggal Bills bisa diubah sesudah dibayar, dan tempo hanya satu per bulan.
        bills.pembayaran.contains { t in
            t.jatuhTempoDibayar.map { kalender.isDate($0, equalTo: jatuhTempo, toGranularity: .month) } == true
        }
    }

    // MARK: Aman dibelanjakan

    public struct AmanDibelanjakan: Equatable, Sendable {
        public let perHari: Int
        public let bebasPeriode: Int
        public let sisaHari: Int
    }

    /// Sisa hari tidak menghitung hari ini, seperti di Figma (19 Des, Periode sampai 31 Des: 12 hari).
    /// Di hari terakhir pembaginya 1.
    public static func amanDibelanjakan(
        total: Int, billsBelumLunas: Int, periode: Periode, hariIni: Date, kalender: Calendar = .renzo
    ) -> AmanDibelanjakan {
        let bebas = total - billsBelumLunas
        let sisa = kalender.dateComponents([.day], from: kalender.startOfDay(for: hariIni), to: periode.selesai).day!
        let perHari = max(0, bebas) / max(1, sisa) / 1_000 * 1_000
        return AmanDibelanjakan(perHari: perHari, bebasPeriode: bebas, sisaHari: max(0, sisa))
    }
}
