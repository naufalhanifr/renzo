import Foundation
import RenzoCore
import SwiftData
import Testing

@MainActor struct BillsTests {
    let context: ModelContext
    let pocket: Pocket
    let listrik: Kategori

    init() throws {
        context = ModelContext(try wadahUji())
        try RenzoStore.isiAwal(context)
        pocket = try KelolaPocket.buat(nama: "GoPay", jenis: .ewallet, saldoAwal: 900_000, aplikasi: ["GoPay"], context)
        listrik = try #require(try context.fetch(FetchDescriptor<Kategori>()).first { $0.nama == "Listrik" })
    }

    func bills(_ tanggal: Date = tgl(2026, 12, 20)) throws -> Bills {
        try KelolaBills.simpan(
            IsianBills(
                jenis: .bills, nama: "PLN Rumah", nominal: 385_000, jatuhTempoPertama: tanggal, pocket: pocket,
                kategori: listrik), context)
    }

    @Test func tandaiLunasSekaliSaja() throws {
        let b = try bills()
        let tempo = tgl(2026, 12, 20)
        #expect(try KelolaBills.tandaiLunas(b, jatuhTempo: tempo, tanggal: tgl(2026, 12, 19), context) != nil)
        #expect(try KelolaBills.tandaiLunas(b, jatuhTempo: tempo, tanggal: tgl(2026, 12, 19), context) == nil)
        #expect(Hitung.saldo(pocket) == 515_000)
    }

    @Test func pembayaranDariNotifikasiTerhubung() throws {
        let b = try bills()
        let hasil = try #require(
            Pembaca.baca(
                judul: "Pembayaran berhasil", isi: "Kamu membayar Rp385.000 ke PLN Rumah", app: "GoPay",
                diterima: tgl(2026, 12, 19)))
        let p = try #require(try Pencatat.simpanKePerluDicek(hasil, app: "GoPay", context))
        let t = try Pencatat.konfirmasi(p, context)
        #expect(t.bills === b)
        #expect(Hitung.statusBills(b, jatuhTempo: tgl(2026, 12, 20), hariIni: tgl(2026, 12, 19)) == .lunas)
    }

    @Test func kabarDibuatSekaliDanPengingatSehariSebelumnya() throws {
        let b = try bills()
        for _ in 1...2 { try Kabar.perbarui(context, hariIni: tgl(2026, 12, 19)) }
        #expect(try context.fetch(FetchDescriptor<Pemberitahuan>()).map(\.jenis) == [.billsBesok])
        try Kabar.perbarui(context, hariIni: tgl(2026, 12, 22))
        #expect(try context.fetch(FetchDescriptor<Pemberitahuan>()).contains { $0.jenis == .billsTerlewat })
        #expect(
            Kabar.jadwal([b], sekarang: tgl(2026, 12, 18)).filter { $0.bills == nil }.map(\.waktu)
                == [tgl(2026, 12, 19, 9, 0), tgl(2027, 1, 19, 9, 0)])
        // Jam pengingatnya sudah lewat: pakai bulan berikutnya.
        #expect(Kabar.jadwal([b], sekarang: tgl(2026, 12, 19, 10, 0)).first { $0.bills == nil }?.waktu == tgl(2027, 1, 19, 9, 0))
    }

    @Test func kabarMemakaiTeksDanWaktuKejadian() throws {
        let b = try bills()
        try Kabar.perbarui(context, hariIni: tgl(2026, 12, 19, 14, 0))
        try Kabar.perbarui(context, hariIni: tgl(2026, 12, 19, 20, 0))
        let kabar = try context.fetch(FetchDescriptor<Pemberitahuan>())
        #expect(kabar.map(\.judul) == ["Bills Jatuh Tempo Besok"])
        #expect(kabar.first?.isi == "\(b.nama) · \(Rupiah.teks(b.nominal))")
        #expect(kabar.first?.sasaran == b.id)
        #expect(kabar.first?.tanggal == tgl(2026, 12, 19, 9, 0))
    }

    @Test func pengingatSehariDigabungTanpaNominal() {
        let dua = ["Iuran RT", "Air"].map {
            Bills(jenis: .bills, nama: $0, nominal: 50_000, jatuhTempoPertama: tgl(2026, 12, 20), pocket: nil, kategori: nil)
        }
        let ingat = Kabar.jadwal(dua, sekarang: tgl(2026, 12, 18)).filter { $0.bills == nil }
        #expect(ingat.map(\.isi) == Array(repeating: "Besok Air dan 1 lainnya jatuh tempo.", count: 2))
    }

    @Test func budgetPerKategoriDanCari() throws {
        try KelolaBudget.atur(listrik, nominal: 500_000, context)
        #expect(listrik.budget?.nominal == 500_000)
        let t = try #require(
            try KelolaBills.tandaiLunas(
                bills(), jatuhTempo: tgl(2026, 12, 20), tanggal: tgl(2026, 12, 19), context))
        let periode = Periode(tanggalMulai: 1, memuat: tgl(2026, 12, 19))
        #expect(Hitung.perKategori([t], jenis: .pengeluaran, di: periode).map(\.total) == [385_000])
        for kata in ["pln", "listrik", "gopay", "Rp 385.000", "385000"] {
            #expect(Hitung.cari(kata, di: [t]).count == 1, "\(kata)")
        }
        #expect(Hitung.cari("kopi", di: [t]).isEmpty)
        try KelolaBudget.atur(listrik, nominal: 0, context)
        #expect(try context.fetch(FetchDescriptor<Budget>()).isEmpty)
    }
}
