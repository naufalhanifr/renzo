import RenzoCore
import SwiftData
import SwiftUI
import Testing
import UIKit

@testable import RenzoUI

@Test func fontOutfitTerdaftar() {
    GayaTeks.fontTerdaftar
    #expect(UIFont(name: "Outfit-Regular", size: 14) != nil)
    #expect(UIFont(name: "Outfit-Medium", size: 14) != nil)
}

@Test func tandaNominal() {
    #expect(JenisTransaksi.pengeluaran.teks(45_000) == "−Rp 45.000")
    #expect(JenisTransaksi.pemasukan.teks(1_200_000) == "+Rp 1.200.000")
    #expect(JenisTransaksi.refund.teks(27_000) == "+Rp 27.000")
    #expect(JenisTransaksi.transfer.teks(500_000) == "Rp 500.000")
}

@Test func formatTanggal() {
    #expect(Tanggal.hari(ContohData.hariIni) == "Sabtu, 19 Des 2026")
    #expect(Tanggal.lengkap(ContohData.hariIni) == "19 Des 2026, 14.00")
}

@MainActor @Test func setiapIkonKategoriPunyaAset() throws {
    let wadah = try RenzoStore.container(inMemory: true)
    try RenzoStore.isiAwal(wadah.mainContext)
    for kategori in try wadah.mainContext.fetch(FetchDescriptor<Kategori>()) {
        #expect(UIImage(named: kategori.ikon, in: .module, with: nil) != nil, "\(kategori.ikon)")
    }
}

@MainActor @Test func riwayatSamaDenganHomeDaily() throws {
    let wadah = try RenzoStore.container(inMemory: true)
    let context = wadah.mainContext
    try ContohData.isi(context)
    let periode = Periode(tanggalMulai: 1, memuat: ContohData.hariIni)
    func riwayat() throws -> [RiwayatHari] {
        RiwayatHari.susun(try context.fetch(FetchDescriptor()), try context.fetch(FetchDescriptor()), di: periode)
    }

    let hari = try riwayat()
    #expect(hari.prefix(2).map { Tanggal.hari($0.id) } == ["Sabtu, 19 Des 2026", "Jumat, 18 Des 2026"])
    #expect(hari[0].masuk == 1_200_000 && hari[0].keluar == 172_000 && hari[0].baris.count == 4)
    #expect(hari[1].masuk == 0 && hari[1].keluar == 364_000 && hari[1].baris.count == 4)
    #expect(hari.reduce(0) { $0 + $1.keluar } == 7_006_000)

    let asal = try #require(try context.fetch(FetchDescriptor<Transaksi>()).first { $0.nominal == 127_000 })
    context.insert(
        Transaksi(
            jenis: .refund, nominal: 27_000, judul: "Refund", tanggal: ContohData.hariIni, pocket: asal.pocket,
            refundDari: asal))
    #expect(try riwayat()[0].keluar == 145_000)
}

@MainActor @Test func daftarIkonLengkapDanUnik() {
    let aset = KelompokIkon.semua.flatMap(\.isi).map(\.aset)
    #expect(aset.count == 218)
    #expect(Set(aset).count == aset.count)
    for nama in aset {
        #expect(UIImage(named: nama, in: .module, with: nil) != nil, "\(nama)")
    }
}

@Test @MainActor func tulisanStatusSambungan() {
    let kalender = Calendar.renzo
    func tanggal(_ t: Int, _ b: Int, _ h: Int, _ j: Int = 12) -> Date {
        kalender.date(from: DateComponents(year: t, month: b, day: h, hour: j))!
    }
    let kini = tanggal(2026, 12, 23, 1)
    func kapan(_ d: Date) -> String? { tulisanSambungan(d, hariIni: kini).kapan }
    #expect(tulisanSambungan(nil, hariIni: kini).status == "Belum ada notifikasi masuk")
    #expect(kapan(tanggal(2026, 12, 23)) == "Terakhir hari ini, 12.00")
    // Lewat tengah malam tetap "kemarin", walau belum 24 jam.
    #expect(kapan(tanggal(2026, 12, 22, 23)) == "Terakhir kemarin, 23.00")
    #expect(kapan(tanggal(2026, 12, 20)) == "Terakhir 20 Des, 12.00")
    #expect(kapan(tanggal(2025, 12, 23)) == "Terakhir 23 Des 2025, 12.00")
}

@Test func irisanDonatDariJamDuaBelas() {
    func kena(_ x: Double, _ y: Double) -> Int? { irisan(di: CGPoint(x: x, y: y), sisi: 220, nilai: [50, 25, 25]) }
    #expect(kena(210, 110) == 0)
    #expect(kena(40, 180) == 1)
    #expect(kena(40, 40) == 2)
    // Tengah dan tempat nominal di dalam lubang.
    #expect(kena(110, 110) == nil)
    #expect(kena(185, 110) == nil)
}

@Test func warnaBagianBerjauhanBilaSedikit() {
    let empat = (0..<4).map { warnaBagian($0, dari: 4) }
    #expect((0..<3).map { warnaBagian($0, dari: 3) } == [empat[0], empat[3], warnaBagian(5, dari: 6)])
    #expect(warnaBagian(1, dari: 2) == empat[3])
    #expect(warnaBagian(9, dari: 7) == warnaBagian(5, dari: 7))
}

@MainActor @Test func kelompokSubSamaDenganStats() throws {
    let wadah = try RenzoStore.container(inMemory: true)
    let context = wadah.mainContext
    try ContohData.isi(context)
    let periode = Periode(tanggalMulai: 1, memuat: ContohData.hariIni)
    func semua() throws -> [Transaksi] { try context.fetch(FetchDescriptor()) }
    let induk = try #require(Hitung.perKategori(try semua(), jenis: .pengeluaran, di: periode).first).kategori
    let milik = Hitung.milik(induk, di: try semua()).filter { $0.jenis == .pengeluaran && periode.memuat($0.tanggal) }
    #expect(milik.count > 3)
    // Catatan lama tanpa sub, Refund penuh di bulan berikutnya, dan sub terhapus yang masih punya Transaksi.
    milik[0].kategori = induk
    let habis = milik[1]
    let subHabis = try #require(habis.kategori)
    for t in milik.dropFirst(2) where t.kategori === subHabis { t.kategori = induk }
    subHabis.dihapus = true
    context.insert(
        Transaksi(
            jenis: .refund, nominal: habis.nominal, judul: "Refund", tanggal: periode.selesai.addingTimeInterval(86_400),
            pocket: habis.pocket, refundDari: habis))
    try context.save()

    let kelompok = KelompokSub.susun(try semua(), di: induk, periode: periode)
    let stats = Hitung.perKategori(try semua(), jenis: .pengeluaran, di: periode).first { $0.kategori === induk }
    #expect(kelompok.reduce(0) { $0 + $1.total } == stats?.total)
    let tampil = kelompok.flatMap(\.transaksi).map(\.id)
    #expect(tampil.count == milik.count + 1 && Set(tampil).count == tampil.count)
    #expect(kelompok.contains { $0.kategori === induk })
    #expect(kelompok.first { $0.kategori === subHabis }.map { $0.total == 0 && $0.transaksi.count == 2 } == true)
}

/// iOS memotong popup di atas 340 pt. Lebar iPhone SE, pemilik dengan huruf terbesar.
@MainActor @Test(arguments: [true, false]) func popupBerbiayaTidakTerpotong(mirip: Bool) {
    let kartu = KartuKonfirmasi(
        nominal: 250_000, jenis: .pengeluaran, judul: "Bayar Warung Contoh", kategori: "Makan", pocket: "Bank Contoh",
        tanggal: ContohData.hariIni, mirip: mirip ? ("Bayar Warung Contoh", 250_000, ContohData.hariIni) : nil,
        ringkas: true, tombolSistem: true, subKategori: "Jajan", adaSub: true, dariApp: "Bank Contoh", biaya: 2_500
    ) { _, label in label }
    let huruf = hurufPopup(kartu, diminta: .accessibility5)
    let ukuran = UIHostingController(rootView: kartu.environment(\.dynamicTypeSize, huruf))
        .sizeThatFits(in: CGSize(width: 343, height: 2000))
    #expect(ukuran.height <= 340)
}

@Test func kartuBerikutnyaDiPerluDicek() {
    let id = (0..<4).map { _ in UUID() }
    #expect(berikutnya(sesudah: id[1], di: id, sisa: [id[0], id[2], id[3]]) == id[2])
    // Pasangannya ikut hilang, atau yang dikonfirmasi paling bawah.
    #expect(berikutnya(sesudah: id[1], di: id, sisa: [id[0], id[3]]) == id[3])
    #expect(berikutnya(sesudah: id[3], di: id, sisa: [id[0], id[1]]) == id[0])
    #expect(berikutnya(sesudah: id[0], di: id, sisa: []) == nil)
}

@MainActor @Test(arguments: [true, false], [true, false]) func hurufPopupMembesarSejauhMuat(mirip: Bool, orang: Bool) {
    let kartu = KartuKonfirmasi(
        nominal: 250_000, jenis: .pengeluaran, judul: "Bayar Warung Contoh", kategori: "Makan", pocket: "Bank Contoh",
        tanggal: ContohData.hariIni, mirip: mirip ? ("Bayar Warung Contoh", 250_000, ContohData.hariIni) : nil,
        ringkas: true, tombolSistem: true, subKategori: "Jajan", adaSub: true, dariApp: "Bank Contoh",
        orang: orang ? .terpilih("Teman Karangan") : nil
    ) { _, label in label }
    let ukuran = hurufPopup(kartu, diminta: .accessibility5)
    let tinggi = UIHostingController(rootView: kartu.environment(\.dynamicTypeSize, ukuran))
        .sizeThatFits(in: CGSize(width: 320, height: 2000)).height
    #expect(ukuran == .large || ukuran > .large && tinggi <= 340)
    // Tanpa banner ada ruang untuk membesar; ukuran pemilik yang kecil tidak diubah.
    #expect(mirip || orang || ukuran > .large)
    #expect(hurufPopup(kartu, diminta: .small) == .small)
}

/// Baris "Nama", "Jenis", dan "Ubah di Renzo" tidak boleh mendorong popup melewati batas iOS di ukuran bawaan.
@MainActor @Test(arguments: [
    "biasa", "mirip", "berubah", "biaya", "transfer", "lebihBesar", "lebihBesar+biaya", "mirip+biaya",
    "mirip+lebihBesar+biaya", "berubah+biaya", "berubah+lebihBesar", "refund", "refund+mirip", "subKosong",
    "namaPanjang", "namaPanjang+mirip+biaya", "namaPanjang+lebihBesar+biaya", "namaPanjang+mirip+lebihBesar+biaya", "mirip+menunggu",
    "mirip+tanpaApp", "transfer+mirip+biaya", "belumPasti", "tanpaNominal",
    "orang", "orang+mirip", "orangKosong+mirip", "orang+namaPanjang+mirip", "refund+split", "refund+split+mirip", "orang+mirip+besar",
    "tanpaNominal+biaya", "berubah+biaya+besar", "namaPanjang+mirip+biaya+besar", "refund+mirip+besar",
    // Mirip lebih dari satu catatan (SE No 84, 85): Pemasukan, Kategori belum diisi.
    "lebihDariSatu", "lebihDariSatu+lebihBesar", "lebihDariSatu+namaPanjang", "lebihDariSatu+tanpaApp", "lebihDariSatu+besar",
]) func popupMuatDiUkuranBawaan(isi: String) {
    let ada = Set(isi.split(separator: "+").map(String.init))
    let banyak = ada.contains("lebihDariSatu")
    let jenis: JenisTransaksi =
        ada.contains("transfer") ? .transfer : ada.contains("refund") ? .refund : banyak ? .pemasukan : .pengeluaran
    let kosong = ada.contains("subKosong") || banyak
    let besar = ada.contains("besar") ? 999_999_999_999 : nil
    let judul = ada.contains("namaPanjang")
        ? "Bayar Warung Contoh Cabang Pasar Baru Sebelah Toko Karangan" : "Bayar Warung Contoh"
    let kartu = KartuKonfirmasi(
        nominal: ada.contains("tanpaNominal") ? nil : besar ?? 250_000, jenis: jenis, judul: judul,
        kategori: kosong ? nil : "Makan", pocket: "Bank Contoh", tanggal: ContohData.hariIni,
        pocketTujuan: "Dompet Contoh",
        mirip: ada.contains("mirip") ? (judul, besar ?? 250_000, ContohData.hariIni) : nil,
        menggantikan: jenis == .transfer ? "Bayar Warung Contoh" : nil,
        ringkas: true, tombolSistem: true, belumPasti: ada.contains("belumPasti"),
        subKategori: kosong ? nil : "Jajan", adaSub: jenis == .pengeluaran || banyak, dariApp: ada.contains("tanpaApp") ? nil : "Bank Contoh",
        biaya: ada.contains("biaya") ? 2_500 : nil, nominalLama: ada.contains("berubah") ? besar.map { $0 - 1 } ?? 200_000 : nil,
        miripMenunggu: ada.contains("menunggu"), miripLebihDariSatu: banyak, lebihBesar: ada.contains("lebihBesar"),
        orang: ada.contains("orangKosong") ? .kosong : ada.contains("orang") ? .terpilih("Teman Karangan") : nil,
        splitBill: ada.contains("split") ? "Teman Karangan" : nil
    // Tombol sungguhan seperti di popup: tanpa `Button`, gaya tombolnya (tinggi 44) tidak ikut terukur.
    ) { _, label in Button {} label: { label } }
    let tinggi = UIHostingController(rootView: kartu.environment(\.dynamicTypeSize, .large))
        .sizeThatFits(in: CGSize(width: 320, height: 2000)).height
    print("tinggi popup \(isi): \(tinggi)")
    #expect(tinggi <= 340)
}

/// Segmen sama lebar: lebar idealnya label terpanjang kali jumlah segmen, tiap segmen sepertiga (QA No 251).
@MainActor @Test func segmenSamaLebar() {
    let pendek = Text("A").fixedSize(), panjang = Text("Pengeluaran Contoh").fixedSize()
    let satu = UIHostingController(rootView: panjang).sizeThatFits(in: CGSize(width: 2000, height: 100)).width
    let ideal = UIHostingController(rootView: SamaLebar { pendek; panjang; pendek }.fixedSize())
        .sizeThatFits(in: CGSize(width: 2000, height: 100)).width
    #expect(abs(ideal - satu * 3) < 1)
    let tetap = UIHostingController(rootView: SamaLebar { pendek; panjang; pendek })
        .sizeThatFits(in: CGSize(width: 300, height: 100)).width
    #expect(tetap == 300)
}

/// Tombol selesai menyisipkan "\n" di tempat kursor, menimpa yang sedang dipilih (QA No 220).
@Test(arguments: [
    ("Kopi Susu Aren", "\n Susu Aren", "Kopi Susu Aren"), ("Kopi Susu Aren", "Kopi \n Aren", "Kopi Susu Aren"),
    ("Kopi Susu Aren", "Kopi Susu \n", "Kopi Susu Aren"), ("Kopi Susu Aren", "\n", "Kopi Susu Aren"),
    ("Kopi", "Kopi\n", "Kopi"), ("Kopi", "Ko\npi", "Kopi"),
    ("", "Kopi\nSusu", "Kopi Susu"), ("Teh", "TehKopi\nSusu", "TehKopi Susu"),
    // Tempelan beberapa baris (QA No 225): baris baru menjadi spasi, yang di ujung dibuang.
    ("", "Baris Satu\r\nBaris Dua", "Baris Satu Baris Dua"), ("", "Satu\n\nDua\n", "Satu Dua"),
    ("", "Kopi \n \n Susu", "Kopi Susu"),
])
func tombolSelesaiTidakMenghapusPilihan(lama: String, baru: String, hasil: String) {
    var teks = baru
    teks.selesaikanBaris(sebelumnya: lama)
    #expect(teks == hasil)
}

@Test func hapusOrangMeratakanPorsiPesanannyaSaja() {
    let (saya, budi, ani) = (UUID(), UUID(), UUID())
    func item(_ pemesan: [(UUID, Int)]) -> PesananSplit.Item {
        .init(nama: "Es Teh", jumlah: 4, harga: 5_000, pemesan: pemesan.map { .init(bagian: $0.0, porsi: $0.1) })
    }
    var p = PesananSplit(item: [item([(saya, 2), (budi, 1), (ani, 1)]), item([(saya, 3), (budi, 1)])])
    p.cabut(ani)
    #expect(p.item == [item([(saya, 1), (budi, 1)]), item([(saya, 3), (budi, 1)])])
}
