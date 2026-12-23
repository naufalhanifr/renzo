import Foundation
import SwiftData

/// Isi halaman Pemberitahuan dan jadwal Pengingat Bills.
public enum Kabar {
    /// Dipanggil saat app dibuka. Aman dipanggil berulang: satu kabar per jenis, sasaran, dan waktu kejadian.
    public static func perbarui(_ context: ModelContext, hariIni: Date = .now, kalender: Calendar = .renzo) throws {
        var ada = try context.fetch(FetchDescriptor<Pemberitahuan>())
        func tambah(_ jenis: JenisPemberitahuan, _ judul: String, _ isi: String, sasaran: UUID, tanggal: Date) {
            guard !ada.contains(where: {
                $0.jenis == jenis && $0.sasaran == sasaran && kalender.isDate($0.tanggal, inSameDayAs: tanggal)
            }) else { return }
            let kabar = Pemberitahuan(jenis: jenis, judul: judul, isi: isi, tanggal: tanggal)
            kabar.sasaran = sasaran
            context.insert(kabar)
            ada.append(kabar)
        }
        /// Satu baris per jenis dan sasaran: yang lama diganti isinya.
        func perbaruiSatu(
            _ jenis: JenisPemberitahuan, _ judul: String, _ isi: String, sasaran: UUID, tanggal: Date, belumDibaca: Bool
        ) {
            let lama = ada.filter { $0.jenis == jenis && $0.sasaran == sasaran }.max { $0.tanggal < $1.tanggal }
            guard let lama else { return tambah(jenis, judul, isi, sasaran: sasaran, tanggal: tanggal) }
            guard tanggal > lama.tanggal else { return }
            (lama.isi, lama.tanggal) = (isi, tanggal)
            if belumDibaca { lama.dibaca = false }
        }
        func jamSembilan(_ tanggal: Date, geser: Int) -> Date {
            let hari = kalender.date(byAdding: .day, value: geser, to: tanggal)!
            return kalender.date(bySettingHour: 9, minute: 0, second: 0, of: hari)!
        }
        let awalHari = kalender.startOfDay(for: hariIni)
        let besok = kalender.date(byAdding: .day, value: 1, to: awalHari)!
        let tanggalMulai = try RenzoStore.pengaturan(context).tanggalMulaiPeriode
        let periode = Periode(tanggalMulai: tanggalMulai, memuat: hariIni, kalender: kalender)
        // Besok bisa sudah masuk Periode berikutnya.
        let periodeBesok = Periode(tanggalMulai: tanggalMulai, memuat: besok, kalender: kalender)
        for bills in try context.fetch(FetchDescriptor<Bills>()) {
            let isi = "\(bills.nama) · \(Rupiah.teks(bills.nominal))"
            func belumLunas(_ tempo: Date) -> Bool {
                Hitung.statusBills(bills, jatuhTempo: tempo, hariIni: hariIni, kalender: kalender) != .lunas
            }
            // Terlewat: sama jangkauannya dengan daftar Bills. Harian dan mingguan hanya satu baris, yang terbaru.
            let terlewat = Hitung.jatuhTempoDitagih(bills, di: periode, hariIni: hariIni, kalender: kalender)
                .filter { $0 < awalHari && belumLunas($0) }
            for tempo in bills.ulang.perTanggal ? Array(terlewat.suffix(1)) : terlewat {
                let tanggal = jamSembilan(tempo, geser: 1)
                if bills.ulang.perTanggal {
                    // Harian tidak menyalakan titik merah lagi tiap hari.
                    perbaruiSatu(
                        .billsTerlewat, "Bills terlewat", isi, sasaran: bills.id, tanggal: tanggal,
                        belumDibaca: bills.ulang == .mingguan)
                } else {
                    tambah(.billsTerlewat, "Bills terlewat", isi, sasaran: bills.id, tanggal: tanggal)
                }
            }
            if Hitung.jatuhTempo(bills, di: periodeBesok, kalender: kalender).contains(besok), belumLunas(besok) {
                let tanggal = jamSembilan(besok, geser: -1)
                if bills.ulang != .harian {
                    tambah(.billsBesok, "Bills jatuh tempo besok", isi, sasaran: bills.id, tanggal: tanggal)
                } else if bills.pengingat {
                    perbaruiSatu(
                        .billsBesok, "Bills jatuh tempo besok", isi, sasaran: bills.id, tanggal: tanggal,
                        belumDibaca: false)
                }
            }
        }
        // Hasil baca yang tidak diselesaikan di kartu.
        let batas = hariIni - Pencatat.selangMirip
        for p in try context.fetch(FetchDescriptor<PerluDicek>()) where p.dibuat < batas {
            let isi = [p.judul, p.nominal.map(Rupiah.teks) ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
            tambah(.perluDicek, "Transaksi perlu dicek", isi, sasaran: p.id, tanggal: p.tanggal)
        }
        try context.simpanAtauBatal()
    }

    /// Jatuh tempo yang dimaksud kabar Bills: waktunya selalu sehari sebelum atau sesudah tempo itu.
    public static func jatuhTempo(_ kabar: Pemberitahuan, kalender: Calendar = .renzo) -> Date? {
        let geser: Int
        switch kabar.jenis {
        case .billsBesok: geser = 1
        case .billsTerlewat: geser = -1
        default: return nil
        }
        return kalender.date(byAdding: .day, value: geser, to: kalender.startOfDay(for: kabar.tanggal))
    }

    public struct Pengingat: Equatable, Sendable {
        public let id: String
        /// Jam 09.00, sehari sebelum jatuh tempo.
        public let waktu: Date
        /// Nama Bills saja, tanpa nominal dan Pocket: "Iuran RT" atau "Iuran RT dan 2 lainnya".
        public let isi: String
    }

    /// Batas notifikasi terjadwal iOS.
    static let pengingatMaksimum = 64

    /// Satu pengingat per hari, paling banyak 64 yang terdekat, dari tiga jatuh tempo belum Lunas berikutnya tiap Bills yang Pengingatnya menyala.
    public static func pengingat(_ bills: [Bills], sekarang: Date = .now, kalender: Calendar = .renzo) -> [Pengingat] {
        var perWaktu: [Date: [String]] = [:]
        for b in bills.filter(\.pengingat).sorted(by: { $0.nama < $1.nama }) {
            var sejak = sekarang
            var sisa = 3
            while sisa > 0 {
                let tempo = Hitung.jatuhTempoBerikutnya(b, sejak: sejak, kalender: kalender)
                let kemarin = kalender.date(byAdding: .day, value: -1, to: tempo)!
                let waktu = kalender.date(bySettingHour: 9, minute: 0, second: 0, of: kemarin)!
                if waktu > sekarang {
                    perWaktu[waktu, default: []].append(b.nama)
                    sisa -= 1
                }
                sejak = kalender.date(byAdding: .day, value: 1, to: tempo)!
            }
        }
        return perWaktu.sorted { $0.key < $1.key }.prefix(pengingatMaksimum).map { waktu, nama in
            Pengingat(
                id: "bills-\(Int(waktu.timeIntervalSince1970))", waktu: waktu,
                isi: nama.count == 1 ? nama[0] : "\(nama[0]) dan \(nama.count - 1) lainnya")
        }
    }
}
