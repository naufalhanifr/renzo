import Foundation
import SwiftData

// Salinan beku model 0.4.0 sampai 0.5.3, persis seperti saat itu, supaya `SkemaV1` dan `SkemaV2` tetap menggambarkan
// store lama walau model sekarang berubah (04. Database Schema, Migrasi dari SkemaV1). Jangan diubah.
extension SkemaV2 {
    @Model final class Pocket {
        @Attribute(.unique) var id: UUID
        var nama: String
        var jenis: JenisPocket
        var saldoAwal: Int
        var disembunyikan: Bool
        var urutan: Int
        var dibuat: Date

        @Relationship(inverse: \Transaksi.pocket) var transaksi: [Transaksi] = []
        @Relationship(inverse: \Transaksi.pocketTujuan) var transferMasuk: [Transaksi] = []
        @Relationship(deleteRule: .cascade, inverse: \AplikasiNotifikasi.pocket)
        var aplikasi: [AplikasiNotifikasi] = []
        @Relationship(inverse: \PerluDicek.pocket) var perluDicek: [PerluDicek] = []
        @Relationship(inverse: \PerluDicek.pocketTujuan) var perluDicekTujuan: [PerluDicek] = []
        @Relationship(inverse: \Bills.pocket) var bills: [Bills] = []

        init(nama: String, jenis: JenisPocket, saldoAwal: Int = 0, urutan: Int = 0) {
            id = UUID()
            self.nama = nama
            self.jenis = jenis
            self.saldoAwal = saldoAwal
            disembunyikan = false
            self.urutan = urutan
            dibuat = .now
        }
    }

    @Model final class AplikasiNotifikasi {
        @Attribute(.unique) var namaApp: String
        var pocket: Pocket?

        init(namaApp: String, pocket: Pocket) {
            self.namaApp = namaApp
            self.pocket = pocket
        }
    }

    @Model final class Kategori {
        @Attribute(.unique) var id: UUID
        var nama: String
        var jenis: JenisKategori
        var ikon: String
        var bawaan: Bool
        var urutan: Int

        @Relationship(inverse: \Transaksi.kategori) var transaksi: [Transaksi] = []
        @Relationship(deleteRule: .cascade, inverse: \Budget.kategori) var budget: Budget?
        @Relationship(inverse: \PerluDicek.kategori) var perluDicek: [PerluDicek] = []
        @Relationship(inverse: \Bills.kategori) var bills: [Bills] = []
        var induk: Kategori?
        @Relationship(inverse: \Kategori.induk) var sub: [Kategori] = []
        var dihapus: Bool = false
        var tanda: String? = nil

        init(nama: String, jenis: JenisKategori, ikon: String, bawaan: Bool = false, urutan: Int = 0) {
            id = UUID()
            self.nama = nama
            self.jenis = jenis
            self.ikon = ikon
            self.bawaan = bawaan
            self.urutan = urutan
        }
    }

    @Model final class Transaksi {
        #Index<Transaksi>([\.tanggal])

        @Attribute(.unique) var id: UUID
        var jenis: JenisTransaksi
        var nominal: Int
        var judul: String
        var namaTerbaca: String?
        var tanggal: Date
        var pocket: Pocket?
        var pocketTujuan: Pocket?
        var kategori: Kategori?
        var bills: Bills?
        var jatuhTempoDibayar: Date?
        var refundDari: Transaksi?
        @Relationship(inverse: \Transaksi.refundDari) var refund: [Transaksi] = []
        @Relationship(inverse: \PerluDicek.refundDari) var perluDicekRefund: [PerluDicek] = []
        var sumber: Sumber
        var sidikGambar: String? = nil
        var jejakOtomatis: String? = nil
        var notifikasiDibuang: Bool
        var nominalBillsSebelum: Int? = nil
        var kompensasi: UUID? = nil
        var pengirim: UUID?
        var dibuat: Date

        init(
            jenis: JenisTransaksi, nominal: Int, judul: String, tanggal: Date, pocket: Pocket?,
            pocketTujuan: Pocket? = nil, kategori: Kategori? = nil, namaTerbaca: String? = nil,
            bills: Bills? = nil, jatuhTempoDibayar: Date? = nil, refundDari: Transaksi? = nil,
            sumber: Sumber = .manual
        ) {
            id = UUID()
            self.jenis = jenis
            self.nominal = nominal
            self.judul = judul
            self.namaTerbaca = namaTerbaca
            self.tanggal = tanggal
            self.pocket = pocket
            self.pocketTujuan = pocketTujuan
            self.kategori = kategori
            self.bills = bills
            self.jatuhTempoDibayar = jatuhTempoDibayar
            self.refundDari = refundDari
            self.sumber = sumber
            notifikasiDibuang = false
            dibuat = .now
        }
    }

    @Model final class PerluDicek {
        @Attribute(.unique) var id: UUID
        var sumber: Sumber
        var nominal: Int?
        var jenis: JenisTransaksi
        var namaTerbaca: String?
        var judul: String
        var tanggal: Date
        var pocket: Pocket?
        var pocketTujuan: Pocket?
        var kategori: Kategori?
        var refundDari: Transaksi?
        var dibuat: Date
        var pengirim: UUID?
        var namaApp: String?
        var gantikan: UUID?
        var belumPasti: Bool = false
        var indukBiaya: UUID? = nil
        var sidik: String? = nil
        var jenisDipilih: Bool = false
        var sidikGambar: String? = nil

        init(
            sumber: Sumber, nominal: Int?, jenis: JenisTransaksi, judul: String, tanggal: Date,
            pocket: Pocket?, pocketTujuan: Pocket? = nil, kategori: Kategori? = nil,
            namaTerbaca: String? = nil, refundDari: Transaksi? = nil
        ) {
            id = UUID()
            self.sumber = sumber
            self.nominal = nominal
            self.jenis = jenis
            self.namaTerbaca = namaTerbaca
            self.judul = judul
            self.tanggal = tanggal
            self.pocket = pocket
            self.pocketTujuan = pocketTujuan
            self.kategori = kategori
            self.refundDari = refundDari
            dibuat = .now
        }
    }

    @Model final class Bills {
        @Attribute(.unique) var id: UUID
        var jenis: JenisBills
        var nama: String
        var nominal: Int
        var jatuhTempoPertama: Date
        var ulang: Ulang
        var setiap: Int = 1
        var pocket: Pocket?
        var kategori: Kategori?
        var pengingat: Bool
        var otomatis: Bool? = nil
        var berakhirSetelah: Int? = nil
        var sudahDibayarAwal: Int = 0
        var namaDiingat: String? = nil

        @Relationship(inverse: \Transaksi.bills) var pembayaran: [Transaksi] = []

        init(
            jenis: JenisBills, nama: String, nominal: Int, jatuhTempoPertama: Date, ulang: Ulang = .bulanan,
            setiap: Int = 1, pocket: Pocket?, kategori: Kategori?, pengingat: Bool = true
        ) {
            id = UUID()
            self.jenis = jenis
            self.nama = nama
            self.nominal = nominal
            self.jatuhTempoPertama = jatuhTempoPertama
            self.ulang = ulang
            self.setiap = setiap
            self.pocket = pocket
            self.kategori = kategori
            self.pengingat = pengingat
        }
    }

    @Model final class Budget {
        var kategori: Kategori?
        var nominal: Int

        init(kategori: Kategori, nominal: Int) {
            self.kategori = kategori
            self.nominal = nominal
        }
    }

    @Model final class Pemberitahuan {
        @Attribute(.unique) var id: UUID
        var jenis: JenisPemberitahuan
        var judul: String
        var isi: String
        var tanggal: Date
        var dibaca: Bool
        var sasaran: UUID? = nil

        init(jenis: JenisPemberitahuan, judul: String, isi: String, tanggal: Date) {
            id = UUID()
            self.jenis = jenis
            self.judul = judul
            self.isi = isi
            self.tanggal = tanggal
            dibaca = false
        }
    }

    @Model final class IngatanJenis {
        @Attribute(.unique) var sidik: String
        var jenis: JenisTransaksi

        init(sidik: String, jenis: JenisTransaksi) {
            self.sidik = sidik
            self.jenis = jenis
        }
    }

    @Model final class Pengaturan {
        var tanggalMulaiPeriode: Int = 1
        var faceID: Bool = false
        var saldoDisembunyikan: Bool = false
        var pocketTerakhir: UUID?
        var pembukaanSelesai: Bool = false

        init() {}
    }

    @Model final class BagianSplit {
        @Attribute(.unique) var id: UUID
        var transaksi: UUID
        var nama: String
        var nominal: Int
        var saya: Bool
        var urutan: Int
        var diikhlaskan: Bool
        var dibuat: Date
        var pembayaran: [UUID] = []

        init(transaksi: UUID, nama: String, nominal: Int, saya: Bool, urutan: Int) {
            id = UUID()
            self.transaksi = transaksi
            self.nama = nama
            self.nominal = nominal
            self.saya = saya
            self.urutan = urutan
            diikhlaskan = false
            dibuat = .now
        }
    }

    @Model final class StrukSplit {
        @Attribute(.unique) var transaksi: UUID
        var pesanan: Data

        init(transaksi: UUID, pesanan: Data) {
            self.transaksi = transaksi
            self.pesanan = pesanan
        }
    }
}
