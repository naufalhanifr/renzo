import Foundation
import RenzoCore
import Testing

@Test(arguments: [
    (0, "Rp 0"), (500, "Rp 500"), (45_000, "Rp 45.000"), (9_854_000, "Rp 9.854.000"), (-45_000, "−Rp 45.000"),
])
func rupiahTeks(nominal: Int, teks: String) { #expect(Rupiah.teks(nominal) == teks) }

@Test(arguments: [
    (0, 1, "0"), (500, 1, "500"), (784_000, 1, "784rb"), (12_000_000, 1, "12jt"), (1_510_000, 1, "1,5jt"),
    (-1_300_000, 1, "−1,3jt"), (999_600, 1, "1jt"), (1_150_000, 2, "1,15jt"), (1_050_000, 2, "1,05jt"),
    (1_300_000, 2, "1,3jt"), (1_999_999, 1, "2jt"), (1_250_000_000, 1, "1.250jt"),
])
func rupiahRingkas(nominal: Int, desimal: Int, teks: String) {
    #expect(Rupiah.ringkas(nominal, desimal: desimal) == teks)
}

/// (tanggal mulai, tanggal yang dimuat, mulai, selesai)
@Test(arguments: [
    (1, tgl(2026, 12, 19), tgl(2026, 12, 1), tgl(2026, 12, 31)),
    (1, tgl(2026, 12, 1), tgl(2026, 12, 1), tgl(2026, 12, 31)),
    (1, tgl(2026, 12, 31, 23, 59), tgl(2026, 12, 1), tgl(2026, 12, 31)),
    (25, tgl(2026, 12, 24, 23, 59), tgl(2026, 11, 25), tgl(2026, 12, 24)),
    (25, tgl(2026, 12, 25), tgl(2026, 12, 25), tgl(2027, 1, 24)),
    // Februari 2027 (28 hari): mulai di hari terakhir.
    (29, tgl(2027, 2, 27), tgl(2027, 1, 29), tgl(2027, 2, 27)),
    (29, tgl(2027, 2, 28), tgl(2027, 2, 28), tgl(2027, 3, 28)),
    (30, tgl(2027, 2, 28), tgl(2027, 2, 28), tgl(2027, 3, 29)),
    (31, tgl(2027, 2, 27), tgl(2027, 1, 31), tgl(2027, 2, 27)),
    (31, tgl(2027, 3, 30), tgl(2027, 2, 28), tgl(2027, 3, 30)),
    (31, tgl(2027, 3, 31), tgl(2027, 3, 31), tgl(2027, 4, 29)),
    (31, tgl(2027, 4, 30), tgl(2027, 4, 30), tgl(2027, 5, 30)),
    // Kabisat 2028.
    (29, tgl(2028, 2, 29), tgl(2028, 2, 29), tgl(2028, 3, 28)),
    (30, tgl(2028, 2, 28), tgl(2028, 1, 30), tgl(2028, 2, 28)),
    (31, tgl(2028, 2, 29), tgl(2028, 2, 29), tgl(2028, 3, 30)),
])
func periode(tanggalMulai: Int, memuat: Date, mulai: Date, selesai: Date) {
    let p = Periode(tanggalMulai: tanggalMulai, memuat: memuat)
    #expect(p.mulai == mulai)
    #expect(p.selesai == selesai)
    #expect(p.memuat(memuat))
}

@Test(arguments: [1, 25, 29, 30, 31])
func periodeBersambungTanpaCelah(tanggalMulai: Int) {
    var p = Periode(tanggalMulai: tanggalMulai, memuat: tgl(2026, 1, 1))
    for _ in 0..<30 {
        let berikut = Periode(tanggalMulai: tanggalMulai, memuat: p.batas)
        #expect(berikut.mulai == p.batas)
        #expect(!p.memuat(p.batas))
        p = berikut
    }
}

@Test func labelPeriodeLintasTahun() {
    #expect(Periode(tanggalMulai: 25, memuat: tgl(2026, 12, 25)).label == "25 Des 2026 – 24 Jan 2027")
    #expect(Periode(tanggalMulai: 25, memuat: tgl(2026, 12, 1)).label == "25 Nov – 24 Des 2026")
}
