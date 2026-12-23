import Foundation
import RenzoCore
import SwiftData
import Testing

func tgl(_ tahun: Int, _ bulan: Int, _ hari: Int, _ jam: Int = 0, _ menit: Int = 0) -> Date {
    Calendar.renzo.date(from: DateComponents(year: tahun, month: bulan, day: hari, hour: jam, minute: menit))!
}

@MainActor struct ContohDataTests {
    let context: ModelContext
    let transaksi: [Transaksi]
    let des = Periode(tanggalMulai: 1, memuat: ContohData.hariIni)

    init() throws {
        context = ModelContext(try wadahUji())
        try ContohData.isi(context)
        transaksi = try context.fetch(FetchDescriptor<Transaksi>())
    }

    @Test func ringkasanHome() throws {
        let total = Hitung.total(transaksi, di: des)
        #expect(total.total == 9_854_000)
        #expect(total.pemasukan == 16_860_000)
        #expect(total.pengeluaran == 7_006_000)
        #expect(des.label == "1 Des – 31 Des 2026")
        #expect(try context.fetchCount(FetchDescriptor<PerluDicek>()) == 3)
    }

    @Test(arguments: [(11, 15_400_000, 6_420_000), (10, 15_400_000, 7_300_000)])
    func homeMonthly(bulan: Int, masuk: Int, keluar: Int) {
        let total = Hitung.total(transaksi, di: Periode(tanggalMulai: 1, memuat: tgl(2026, bulan, 15)))
        #expect(total.pemasukan == masuk)
        #expect(total.pengeluaran == keluar)
    }

    @Test func kalenderPerHari() {
        let figma: [Int: (String?, String?)] = [
            1: ("12jt", "784rb"), 2: (nil, "90rb"), 3: (nil, "250rb"), 4: (nil, "120rb"), 5: (nil, "1,5jt"),
            6: ("2,5jt", nil), 7: (nil, "240rb"), 8: (nil, "476rb"), 9: (nil, "110rb"), 10: ("1,2jt", "130rb"),
            11: (nil, "270rb"), 12: (nil, "1,7jt"), 14: (nil, "320rb"), 15: (nil, "260rb"), 16: (nil, "90rb"),
            17: (nil, "120rb"), 18: (nil, "364rb"), 19: ("1,2jt", "172rb"),
        ]
        for hari in 1...31 {
            func jumlah(_ jenis: JenisTransaksi) -> String? {
                let n = transaksi.filter {
                    $0.jenis == jenis && Calendar.renzo.isDate($0.tanggal, inSameDayAs: tgl(2026, 12, hari))
                }.reduce(0) { $0 + $1.nominal }
                return n == 0 ? nil : Rupiah.ringkas(n)
            }
            #expect(jumlah(.pemasukan) == figma[hari]?.0, "\(hari) Des")
            #expect(jumlah(.pengeluaran) == figma[hari]?.1, "\(hari) Des")
        }
    }

    @Test func perKategoriDanPerPocket() {
        func jumlah(_ cocok: (Transaksi) -> Bool) -> Int {
            transaksi.filter { $0.jenis == .pengeluaran && des.memuat($0.tanggal) && cocok($0) }
                .reduce(0) { $0 + $1.nominal }
        }
        for (nama, n) in [
            ("Makan", 2_856_000), ("Belanja", 1_300_000), ("Transport", 1_150_000), ("Hiburan", 800_000),
            ("Ngopi", 756_000), ("Lainnya", 900_000),
        ] { #expect(jumlah { $0.kategori?.namaTampil == nama || $0.kategori?.induk?.nama == nama } == n, "\(nama)") }
        for (nama, n) in [
            ("Mandiri", 2_760_000), ("SeaBank", 1_500_000), ("Jago", 1_240_000), ("Tunai", 761_000),
            ("GoPay", 495_000), ("OVO", 250_000),
        ] { #expect(jumlah { $0.pocket?.nama == nama } == n, "\(nama)") }
        for (nama, n) in [("Makan", 1_100_000), ("Belanja", 690_000), ("Transport", 550_000), ("Lainnya", 420_000)] {
            #expect(jumlah { $0.pocket?.nama == "Mandiri" && $0.kategori?.namaTampil == nama } == n, "Mandiri \(nama)")
        }
    }

    @Test func jumlahSubSamaDenganKategorinya() {
        for k in Hitung.perKategori(transaksi, jenis: .pengeluaran, di: des) {
            let sub = Hitung.perSub(transaksi, di: k.kategori, periode: des)
            #expect(sub.reduce(0) { $0 + $1.total } == k.total, "\(k.kategori.nama)")
            let daftar = Hitung.milik(k.kategori, di: transaksi.filter { des.memuat($0.tanggal) })
            #expect(Hitung.total(daftar, di: des).pengeluaran == k.total, "\(k.kategori.nama)")
        }
    }

    @Test func saldo() throws {
        let pocket = try context.fetch(FetchDescriptor<Pocket>())
        #expect(Hitung.saldoTotal(pocket) == 39_920_000)
        #expect(Hitung.saldo(pocket.first { $0.nama == "Mandiri" }!) == 18_350_000)
        #expect(Hitung.saldo(pocket.first { $0.nama == "BNI" }!) == 1_200_000)
    }

    @Test func billsDanAmanDibelanjakan() throws {
        let bills = try context.fetch(FetchDescriptor<Bills>())
        let belum = Hitung.billsBelumLunas(bills, di: des, hariIni: ContohData.hariIni)
        #expect(belum == 1_240_000)
        let aman = Hitung.amanDibelanjakan(
            total: 9_854_000, billsBelumLunas: belum, periode: des, hariIni: ContohData.hariIni)
        #expect(aman.perHari == 717_000)
        #expect(aman.bebasPeriode == 8_614_000)
        #expect(aman.sisaHari == 12)

        func status(_ nama: String) -> StatusBills {
            let b = bills.first { $0.nama == nama }!
            return Hitung.statusBills(
                b, jatuhTempo: Hitung.jatuhTempo(b, di: des).first!, hariIni: ContohData.hariIni)
        }
        #expect(status("Listrik") == .akanDatang)
        #expect(status("Iuran RT") == .terlewat)
        #expect(status("Air PDAM") == .lunas)
        let musik = bills.first { $0.nama == "Nada Musik" }!
        #expect(status("Nada Musik") == .lunas)
        #expect(Hitung.jatuhTempo(musik, di: des) == [tgl(2026, 12, 1)])
        #expect(Hitung.jatuhTempoBerikutnya(musik, sejak: ContohData.hariIni) == tgl(2027, 1, 1))
    }

    @Test func budget() throws {
        let makan = try context.fetch(FetchDescriptor<Budget>()).first { $0.kategori?.nama == "Makan" }!
        #expect(Hitung.pemakaianBudget(makan, transaksi, di: des) == 2_856_000)
    }

    @Test func isiAwalTidakDobel() throws {
        let jumlah = try context.fetchCount(FetchDescriptor<Kategori>())
        try RenzoStore.isiAwal(context)
        #expect(try context.fetchCount(FetchDescriptor<Kategori>()) == jumlah)
        #expect(try context.fetchCount(FetchDescriptor<Pengaturan>()) == 1)
    }

    // Dipakai @Query di RenzoUI: predikat enum harus jalan di SwiftData, bukan hanya di memori.
    @Test func predikatPeriodeDanRelasi() throws {
        let (a, b) = (des.mulai, des.batas)
        let isi = try context.fetch(
            FetchDescriptor<Transaksi>(predicate: #Predicate { $0.tanggal >= a && $0.tanggal < b }))
        #expect(Hitung.total(isi, di: des).total == 9_854_000)
    }
}
