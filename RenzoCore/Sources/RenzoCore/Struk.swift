import Foundation

extension PesananSplit {
    /// Data tersimpan bisa datang dari cadangan yang diubah: angka liar dibuang sebelum dipakai layar.
    var wajar: PesananSplit {
        func nominal(_ n: Int) -> Int { (0...Rupiah.maksimum).contains(n) ? n : 0 }
        var hasil = PesananSplit(item: [], pajak: nominal(pajak), layanan: nominal(layanan), diskon: nominal(diskon))
        hasil.item = item.filter { (1...999).contains($0.jumlah) && (0...Rupiah.maksimum).contains($0.harga) }.map {
            var i = $0
            i.pemesan.removeAll { !(1...999).contains($0.porsi) }
            return i
        }
        return hasil
    }

    /// Total menurut daftar pesanannya: semua item + pajak + layanan − diskon.
    public var jumlahTertulis: Int {
        func batasi(_ n: Int) -> Int { min(max(n, 0), Rupiah.maksimum) }
        let isi = item.reduce(0) { jumlah, i in
            let (nilai, luap) = batasi(i.jumlah).multipliedReportingOverflow(by: batasi(i.harga))
            return batasi(jumlah + (luap ? Rupiah.maksimum : batasi(nilai)))
        }
        return isi + batasi(pajak) + batasi(layanan) - batasi(diskon)
    }

    /// Untuk peringatan "pesanan tidak sama dengan total"; 0 berarti pas. Simpan tetap boleh.
    public func selisih(dari total: Int) -> Int { total - jumlahTertulis }
}

extension Pembaca {
    private static let uang = #"(?:(?:Rp|IDR)\.?\s*)?(\d{1,3}(?:[.,]\d{3})+|\d{3,9})(?:[.,]\d{2}(?!\d))?"#
    private static let kali = #"(\d{1,3})\s*[x×@]\s*@?\s*"#
    private static let bukanPesanan =
        #"\b(sub ?total|total|grand|tunai|cash|kembali(an)?|change|bayar|dibayar|debit|kredit|qris|dpp|pembulatan|rounding|saldo|npwp|telp|telepon|phone|kasir|hemat)\b"#

    /// Daftar pesanan dari teks struk, untuk "Dari Struk". Total tetap dari `baca`; yang tidak terbaca dibetulkan
    /// pemilik, tidak ditebak. Bentuk yang dikenali: "Nama 2 x 25.000 50.000", nama lalu "2 x 25.000" di baris
    /// berikutnya, "2 Nama 50.000", dan "Nama 25.000" (dengan pemisah ribuan).
    public static func pesanan(baris: [String]) -> PesananSplit {
        var hasil = PesananSplit(item: [])
        var namaSebelumnya: String?
        func tambah(_ nama: String, _ jumlah: Int, _ harga: Int) {
            let nama = NamaTeks.rapikan(nama)
            guard hasil.item.count < 200, jumlah > 0, !nama.isEmpty else { return }
            hasil.item.append(.init(nama: nama, jumlah: jumlah, harga: harga))
        }
        // Di atas batas nominal dianggap tidak terbaca.
        func angka(_ teks: String?) -> Int? {
            teks.flatMap { Int($0.filter(\.isNumber)) }.flatMap { $0 <= Rupiah.maksimum ? $0 : nil }
        }
        for mentah in tanpaBilahStatus(baris).prefix(500) {
            // Spasi berulang dirapatkan dulu: deretan panjang membuat regex di bawah mundur berkali-kali.
            let satu = mentah.prefix(200).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let nama = namaSebelumnya
            namaSebelumnya = nil
            // Pajak, layanan, dan diskon: angka terakhir di barisnya. "Sudah termasuk" tidak ditambahkan lagi.
            let potongan = satu.memuat(#"\b(diskon|discount|disc|potongan|voucher)\b"#)
            let pajak = satu.memuat(#"\b(pajak|tax|pb ?1|ppn)\b"#)
            let layanan = satu.memuat(#"\b(service|servis|layanan)\b"#)
            if satu.memuat(bukanPesanan) || satu.memuat(sudahDihitung) || satu.memuat(#"\btermasuk\b"#) { continue }
            if potongan || pajak || layanan {
                guard let n = angka(satu.semua(uang + #"\)?\s*$"#).last?.grup[0] ?? nil) else { continue }
                // Jumlahnya juga tidak melewati batas.
                func tambahkan(_ ke: inout Int) { ke = min(ke + n, Rupiah.maksimum) }
                if potongan { tambahkan(&hasil.diskon) } else if pajak { tambahkan(&hasil.pajak) } else { tambahkan(&hasil.layanan) }
            } else if let c = satu.semua(#"^"# + kali + uang + #"(?:\s+"# + uang + #")?$"#).first {
                if let nama, let q = angka(c.grup[0]), let harga = angka(c.grup[1]) { tambah(nama, q, harga) }
            } else if let c = satu.semua(#"^([^\p{L}]*\p{L}.*?)\s+"# + kali + uang + #"(?:\s+"# + uang + #")?$"#).first {
                if let q = angka(c.grup[1]), let harga = angka(c.grup[2]) { tambah(c.grup[0]!, q, harga) }
            } else if let c = satu.semua(#"^(\d{1,2})\s*[x×]?\s+(\p{L}.*?)\s+"# + uang + #"$"#).first {
                guard let q = angka(c.grup[0]), q > 0, let total = angka(c.grup[2]) else { continue }
                // Tidak habis dibagi: satu baris seharga totalnya.
                if total % q == 0 { tambah(c.grup[1]!, q, total / q) } else { tambah("\(q)× \(c.grup[1]!)", 1, total) }
            } else if let c = satu.semua(#"^([^\p{L}]*\p{L}.*?)\s+(?:(?:Rp|IDR)\.?\s*)?(\d{1,3}(?:[.,]\d{3})+)(?:[.,]\d{2})?$"#).first {
                if let harga = angka(c.grup[1]) { tambah(c.grup[0]!, 1, harga) }
            } else if satu.memuat(#"\p{L}"#), satu.semua(uang).isEmpty {
                namaSebelumnya = satu
            }
        }
        return hasil
    }
}
