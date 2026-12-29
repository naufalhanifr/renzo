import Foundation
import SwiftData

public enum StatusBills: Sendable { case akanDatang, lunas, terlewat }

/// Gabungan jatuh tempo satu Bills yang statusnya sama.
public struct RingkasBills: Equatable, Sendable {
    public let status: StatusBills
    public let jatuhTempo: Date
    public let jumlah: Int
    public let total: Int
}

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
        total(transaksi, di: periode.mulai..<periode.batas)
    }

    /// Sama dengan `total` untuk rentang mana pun, misalnya satu hari atau satu tahun di Tren.
    public static func total(_ transaksi: [Transaksi], di rentang: Range<Date>) -> Total {
        var pengurang = Pengurang()
        return transaksi.reduce(into: Total()) { hasil, t in
            switch t.jenis {
            case .pemasukan where rentang.contains(t.tanggal): hasil.pemasukan += t.nominal
            default: hasil.pengeluaran += pengeluaran(t, rentang, &pengurang)
            }
        }
    }

    /// Terpakai per Budget di Periode itu; Budget Kategori menghitung semua sub-nya. Aturan refund sama dengan `total`.
    public static func pemakaianBudget(_ budget: Budget, _ transaksi: [Transaksi], di periode: Periode) -> Int {
        let sasaran = budget.kategori?.id
        var pengurang = Pengurang()
        return transaksi.reduce(0) { jumlah, t in
            let kategori = t.jenis == .refund ? t.refundDari?.kategori : t.kategori
            let cocok = kategori?.id == sasaran || sasaran != nil && kategori?.induk?.id == sasaran
            return cocok ? jumlah + pengeluaran(t, periode.mulai..<periode.batas, &pengurang) : jumlah
        }
    }

    /// Total semua Budget. Budget sub ikut hanya bila Kategorinya tanpa Budget, supaya tidak terhitung dua kali.
    public static func totalBudget(_ budget: [Budget], _ transaksi: [Transaksi], di periode: Periode)
        -> (batas: Int, terpakai: Int)
    {
        budget.filter { $0.kategori?.induk?.budget == nil }.reduce((0, 0)) {
            ($0.0 + $1.nominal, $0.1 + pemakaianBudget($1, transaksi, di: periode))
        }
    }

    private static func pengeluaran(_ t: Transaksi, _ rentang: Range<Date>, _ pengurang: inout Pengurang) -> Int {
        switch t.jenis {
        case .pengeluaran where rentang.contains(t.tanggal): t.nominal
        case .refund where t.refundDari.map({ rentang.contains($0.tanggal) }) == true:
            -pengurang.terhitung(t, dari: t.refundDari!)
        default: 0
        }
    }

    /// Bagian tiap Refund yang mengurangi Pengeluaran: Refund dan uang Split Bill bersama tidak pernah melebihi
    /// nominal asalnya. Yang lebih dulu dihitung lebih dulu. Saldo tetap memakai nominal penuh.
    /// Dihitung sekali per Pengeluaran asal: menjumlahkan ulang di tiap Refund naik kuadrat.
    private struct Pengurang {
        private var nilai: [UUID: Int] = [:]
        private var sudah: Set<UUID> = []

        mutating func terhitung(_ refund: Transaksi, dari asal: Transaksi) -> Int {
            if sudah.insert(asal.id).inserted {
                let urut = asal.refund.map { (kunci: ($0.tanggal, $0.dibuat, $0.id.uuidString), id: $0.id, nominal: $0.nominal) }
                    .sorted { $0.kunci < $1.kunci }
                let batas = asal.nominal
                var sebelum = 0
                for r in urut {
                    nilai[r.id] = min(r.nominal, max(0, batas - sebelum))
                    sebelum += r.nominal
                }
            }
            return nilai[refund.id] ?? 0
        }
    }

    // MARK: Bills
    // Fungsi yang melihat Lunas membaca store lewat query, bukan `bills.pembayaran`.

    /// Untuk `@Query` di layar yang menampilkan status Bills. SwiftUI tidak melihat query di dalam `Hitung`, jadi
    /// layarnya harus mengamati ini supaya digambar ulang saat pembayaran dicatat atau dihapus.
    public static func pembayaranTerbaru(
        sejak: Date = .now, kalender: Calendar = .renzo
    ) -> FetchDescriptor<Transaksi> {
        // Dua bulan ke belakang mencakup Periode lalu, satu-satunya tagihan lama yang masih dibawa.
        let bulanIni = kalender.dateInterval(of: .month, for: sejak)!.start
        let awal = kalender.date(byAdding: .month, value: -2, to: bulanIni)!
        let kosong = Date.distantPast
        return FetchDescriptor<Transaksi>(predicate: #Predicate { ($0.jatuhTempoDibayar ?? kosong) >= awal })
    }

    /// "12" pada "12 dari 36": yang dibayar sebelum dicatat di Renzo ditambah pembayaran terhubung. Tidak disimpan,
    /// jadi hapus pembayaran ikut memundurkan.
    public static func jumlahDibayar(_ bills: Bills) -> Int {
        let id = bills.id
        let query = FetchDescriptor<Transaksi>(predicate: #Predicate { $0.bills?.id == id })
        return bills.sudahDibayarAwal + ((try? bills.modelContext?.fetchCount(query)) ?? bills.pembayaran.count)
    }

    /// Sudah dibayar sebanyak `berakhirSetelah`: tanpa tempo, pengingat, atau pengaruh ke Aman Dibelanjakan.
    public static func selesai(_ bills: Bills) -> Bool { sisaBayar(bills) == 0 }

    private static func sisaBayar(_ bills: Bills) -> Int {
        bills.berakhirSetelah.map { max(0, $0 - jumlahDibayar(bills)) } ?? .max
    }

    /// Jatuh tempo Bills di dalam Periode. Tanggal 29–31 jatuh di hari terakhir bila bulannya lebih pendek.
    public static func jatuhTempo(_ bills: Bills, di periode: Periode, kalender: Calendar = .renzo) -> [Date] {
        Array(jadwal(bills, sejak: periode.mulai, kalender).prefix { $0 < periode.batas })
    }

    /// Jatuh tempo pada jadwal sekarang yang setara dengan `tanggal`: hari yang sama untuk harian dan mingguan,
    /// bulan yang sama untuk bulanan dan tahunan.
    public static func jatuhTempo(_ bills: Bills, sepadan tanggal: Date, kalender: Calendar = .renzo) -> Date? {
        let satuan: Calendar.Component = bills.ulang.perTanggal ? .day : .month
        let awal = kalender.dateInterval(of: satuan, for: tanggal)!.start
        return jadwal(bills, sejak: awal, kalender).first { _ in true }.flatMap {
            kalender.isDate($0, equalTo: tanggal, toGranularity: satuan) ? $0 : nil
        }
    }

    /// Yang ditagih di Periode itu, terlama dulu. Periode berjalan juga membawa yang belum Lunas dari satu
    /// Periode sebelumnya; yang lebih lama tidak ditagih lagi.
    public static func jatuhTempoDitagih(
        _ bills: Bills, di periode: Periode, hariIni: Date = .now, kalender: Calendar = .renzo
    ) -> [Date] {
        let sendiri = jatuhTempo(bills, di: periode, kalender: kalender)
        guard periode.memuat(hariIni) else { return sendiri }
        // "Sekali" yang terlambat tetap ditagih, berapa pun umurnya.
        let pertama = kalender.startOfDay(for: bills.jatuhTempoPertama)
        if bills.berakhirSetelah == 1, pertama < periode.mulai { return belumLunas(bills, [pertama], kalender) }
        let lalu = Periode(tanggalMulai: periode.tanggalMulai, memuat: periode.mulai - 1, kalender: kalender)
        return belumLunas(bills, jatuhTempo(bills, di: lalu, kalender: kalender), kalender) + sendiri
    }

    /// Jatuh tempo yang ditampilkan untuk satu Bills: yang belum Lunas di Periode berjalan, terlama dulu; bila semuanya
    /// Lunas atau Periode ini tidak punya, yang berikutnya walau di Periode depan (No 259).
    public static func jatuhTempoTampil(
        _ bills: Bills, di periode: Periode, hariIni: Date = .now, kalender: Calendar = .renzo
    ) -> Date {
        belumLunas(bills, jatuhTempo(bills, di: periode, kalender: kalender), kalender).first
            ?? jatuhTempoBerikutnya(bills, sejak: hariIni, kalender: kalender)
    }

    /// Jatuh tempo pertama yang belum dibayar mulai `sejak`. Dipakai saat Periode ini tidak punya jatuh tempo.
    public static func jatuhTempoBerikutnya(_ bills: Bills, sejak: Date, kalender: Calendar = .renzo) -> Date {
        // Jadwalnya tidak berujung, jadi selalu ada. Yang Selesai: tanggal jadwal biasa, supaya tetap ada isinya.
        belumDibayar(bills, sejak: sejak, kalender).first { _ in true }
            ?? jadwal(bills, sejak: sejak, kalender).first { _ in true }
            ?? kalender.startOfDay(for: bills.jatuhTempoPertama)
    }

    /// Tanggal jadwal yang paling dekat dengan `hari`, paling jauh 7 hari.
    static func terdekat(_ bills: Bills, _ hari: Date, _ kalender: Calendar) -> Date? {
        let awal = kalender.date(byAdding: .day, value: -7, to: hari)!
        let akhir = kalender.date(byAdding: .day, value: 7, to: hari)!
        return jadwal(bills, sejak: awal, kalender).prefix { $0 <= akhir }
            .min { abs($0.timeIntervalSince(hari)) < abs($1.timeIntervalSince(hari)) }
    }

    public static func statusBills(
        _ bills: Bills, jatuhTempo: Date, hariIni: Date, kalender: Calendar = .renzo
    ) -> StatusBills {
        if dibayar(bills, jatuhTempo, kalender) { return .lunas }
        return kalender.startOfDay(for: jatuhTempo) < kalender.startOfDay(for: hariIni) ? .terlewat : .akanDatang
    }

    /// Jumlah nominal `jatuhTempoDitagih` yang belum Lunas, termasuk Subscription dan yang Terlewat. Jadwal Pemasukan
    /// tidak pernah ikut.
    public static func billsBelumLunas(
        _ bills: [Bills], di periode: Periode, hariIni: Date = .now, kalender: Calendar = .renzo
    ) -> Int {
        belumTercatat(bills.tagihan, periode, hariIni, kalender)
    }

    /// "Belum Masuk Periode Ini", hanya untuk tab Pemasukan: tidak ikut hitungan lain. Hanya tanggal di Periode itu;
    /// yang Terlambat dari Periode lalu tidak ikut (No 248).
    public static func belumMasuk(
        _ bills: [Bills], di periode: Periode, hariIni: Date = .now, kalender: Calendar = .renzo
    ) -> Int {
        bills.jadwalPemasukan.reduce(0) { jumlah, b in
            jumlah + b.nominal * belumLunas(b, jatuhTempo(b, di: periode, kalender: kalender), kalender).count
        }
    }

    private static func belumTercatat(
        _ bills: [Bills], _ periode: Periode, _ hariIni: Date, _ kalender: Calendar
    ) -> Int {
        bills.reduce(0) { jumlah, b in
            let belum = belumLunas(
                b, jatuhTempoDitagih(b, di: periode, hariIni: hariIni, kalender: kalender), kalender)
            return jumlah + b.nominal * belum.count
        }
    }

    /// Jatuh tempo satu Bills digabung per status, untuk baris daftar: paling banyak satu per status, urut
    /// Terlewat, Akan datang, Lunas. `jatuhTempo`: Terlewat yang terlama, Akan datang yang terdekat, Lunas yang
    /// terbaru. `berikutnya` (Jadwal): tanpa Lunas; bila Periode ini tidak punya jatuh tempo sendiri atau yang ada sudah
    /// Lunas, yang berikutnya ikut sebagai Akan datang.
    public static func ringkasBills(
        _ bills: Bills, di periode: Periode, hariIni: Date = .now, berikutnya: Bool = false,
        kalender: Calendar = .renzo
    ) -> [RingkasBills] {
        guard !selesai(bills) else { return [] }
        var tempo = jatuhTempoDitagih(bills, di: periode, hariIni: hariIni, kalender: kalender)
        let sendiri = berikutnya ? jatuhTempo(bills, di: periode, kalender: kalender) : []
        // Tempo di luar sisa bayar tidak ditagih, dan bukan Lunas.
        let tanpaBayar = Set(tanpaPembayaran(bills, tempo, kalender))
        var belum = Set(belumLunas(bills, tempo, kalender))
        tempo.removeAll { tanpaBayar.contains($0) && !belum.contains($0) }
        let hari = kalender.startOfDay(for: hariIni)
        if berikutnya {
            // Jadwal: Lunas bukan baris sendiri. Yang Lunas, atau Periode tanpa jatuh tempo, diganti yang berikutnya
            // sebagai Akan datang, walau di Periode depan (No 259).
            let adaLunas = tempo.contains { !belum.contains($0) }
            tempo.removeAll { !belum.contains($0) }
            let tanpaAkanDatang = !tempo.contains { $0 >= hari } && tempo.count < sisaBayar(bills)
            if (sendiri.isEmpty || adaLunas) && tanpaAkanDatang {
                let depan = jatuhTempoBerikutnya(bills, sejak: hariIni, kalender: kalender)
                tempo.append(depan)
                belum.insert(depan)
            }
        }
        let kelompok = Dictionary(grouping: tempo) {
            !belum.contains($0) ? StatusBills.lunas : $0 < hari ? .terlewat : .akanDatang
        }
        return [StatusBills.terlewat, .akanDatang, .lunas].compactMap { status in
            kelompok[status].map {
                RingkasBills(
                    status: status, jatuhTempo: status == .lunas ? $0.last! : $0.first!, jumlah: $0.count,
                    total: bills.nominal * $0.count)
            }
        }
    }

    /// Perkiraan biaya per bulan, untuk ringkasan Subs. Dibulatkan sekali, di totalnya.
    public static func perBulan(_ bills: [Bills]) -> Int {
        let total = bills.tagihan.filter { !selesai($0) }.reduce(0.0) { jumlah, b in
            let kali: Double =
                switch b.ulang {
                case .harian: 365.0 / 12
                case .mingguan: 52.0 / 12
                case .bulanan: 1
                case .tahunan: 1.0 / 12
                }
            return jumlah + Double(b.nominal) * kali / Double(max(1, b.setiap))
        }
        return Int(total.rounded())
    }

    /// Semua jatuh tempo mulai `sejak`, tanpa ujung. Langsung melompat ke sana, tidak berjalan dari tanggal mulai.
    private static func jadwal(_ bills: Bills, sejak: Date, _ kalender: Calendar) -> some Sequence<Date> {
        let pertama = kalender.startOfDay(for: bills.jatuhTempoPertama)
        let awal = max(kalender.startOfDay(for: sejak), pertama)
        let setiap = max(1, bills.setiap)
        let ke: Int
        let tanggal: (Int) -> Date
        if bills.ulang.perTanggal {
            let langkah = setiap * (bills.ulang == .mingguan ? 7 : 1)
            ke = (kalender.dateComponents([.day], from: pertama, to: awal).day! + langkah - 1) / langkah
            tanggal = { kalender.date(byAdding: .day, value: $0 * langkah, to: pertama)! }
        } else {
            let langkah = setiap * (bills.ulang == .tahunan ? 12 : 1)
            let bulan = kalender.dateInterval(of: .month, for: pertama)!.start
            let bulanAwal = kalender.dateInterval(of: .month, for: awal)!.start
            let hari = kalender.component(.day, from: pertama)
            ke = kalender.dateComponents([.month], from: bulan, to: bulanAwal).month! / langkah
            tanggal = { kalender.tanggal(hari, diBulan: kalender.date(byAdding: .month, value: $0 * langkah, to: bulan)!) }
        }
        // "Sekali" (berakhir sesudah 1 kali) hanya punya tanggal pertamanya.
        let sekali = bills.berakhirSetelah == 1
        return sequence(first: ke) { $0 + 1 }.lazy.map(tanggal).drop { $0 < awal }.prefix { !sekali || $0 == pertama }
    }

    private static func kunci(_ bills: Bills, _ jatuhTempo: Date, _ kalender: Calendar) -> Date {
        // Bulanan per bulan, bukan per hari: tanggal Bills bisa diubah sesudah dibayar, dan tempo hanya satu per bulan.
        kalender.dateInterval(of: bills.ulang.perTanggal ? .day : .month, for: jatuhTempo)!.start
    }

    /// Kunci tempo yang sudah dibayar dengan `jatuhTempoDibayar` dari `dari` sampai sebelum `sampai`. Diambil lewat
    /// query berbatas tanggal: membaca seluruh `pembayaran` lambat untuk Bills harian bertahun-tahun.
    private static func terbayar(
        _ bills: Bills, dari: Date, sampai: Date = .distantFuture, _ kalender: Calendar
    ) -> Set<Date> {
        let awal = kalender.dateInterval(of: bills.ulang.perTanggal ? .day : .month, for: dari)!.start
        let id = bills.id
        let kosong = Date.distantPast
        let query = FetchDescriptor<Transaksi>(
            predicate: #Predicate {
                $0.bills?.id == id && ($0.jatuhTempoDibayar ?? kosong) >= awal
                    && ($0.jatuhTempoDibayar ?? kosong) < sampai
            })
        // Bills yang belum disimpan, atau query gagal: baca relasinya.
        let calon = (try? bills.modelContext?.fetch(query)) ?? bills.pembayaran
        return Set(
            calon.compactMap { t in
                t.jatuhTempoDibayar.flatMap { $0 >= awal && $0 < sampai ? kunci(bills, $0, kalender) : nil }
            })
    }

    /// Yang belum Lunas dari `tempo`, yang urut terlama dulu, paling banyak sisa bayarnya.
    static func belumLunas(_ bills: Bills, _ tempo: [Date], _ kalender: Calendar) -> [Date] {
        Array(tanpaPembayaran(bills, tempo, kalender).prefix(sisaBayar(bills)))
    }

    private static func tanpaPembayaran(_ bills: Bills, _ tempo: [Date], _ kalender: Calendar) -> [Date] {
        guard let pertama = tempo.first else { return [] }
        let sudah = terbayar(bills, dari: pertama, kalender)
        return tempo.filter { !sudah.contains(kunci(bills, $0, kalender)) }
    }

    /// Semua jatuh tempo belum Lunas mulai `sejak`, tanpa ujung.
    static func belumDibayar(_ bills: Bills, sejak: Date, _ kalender: Calendar) -> some Sequence<Date> {
        let sudah = terbayar(bills, dari: sejak, kalender)
        return jadwal(bills, sejak: sejak, kalender).lazy.filter { !sudah.contains(kunci(bills, $0, kalender)) }
            .prefix(sisaBayar(bills))
    }

    private static func dibayar(_ bills: Bills, _ jatuhTempo: Date, _ kalender: Calendar) -> Bool {
        // Selesai: tidak ada tempo yang masih bisa dibayar.
        if selesai(bills) { return true }
        let rentang = kalender.dateInterval(of: bills.ulang.perTanggal ? .day : .month, for: jatuhTempo)!
        return !terbayar(bills, dari: rentang.start, sampai: rentang.end, kalender).isEmpty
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
