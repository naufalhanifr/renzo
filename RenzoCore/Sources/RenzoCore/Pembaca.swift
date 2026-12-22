import Foundation

public struct HasilBaca: Equatable, Sendable {
    /// `nil` bila nominal tidak terbaca.
    public var nominal: Int?
    public var jenis: JenisTransaksi
    /// Uang masuk ke Pocket penerima notifikasi. Menentukan sisi Pocket saat `jenis` transfer.
    public var masuk: Bool
    public var namaTerbaca: String?
    /// `nil` bila nama tidak terbaca; `Pencatat` menyusunnya dari Kategori.
    public var judul: String?
    public var tanggal: Date
    /// Nama Kategori bawaan yang ditebak dari teks. Teks aslinya tidak ikut dibawa.
    public var tebakanKategori: String?
}

/// Pembaca umum teks notifikasi, bukan template per bank. Teks masuk tidak disimpan dan tidak ditulis ke log.
///
/// Pola yang sudah terbukti hanya kalimat GoPay "Rp… udah dikirim ke [BANK] [NAMA]". Pola lain masih dugaan.
public enum Pembaca {
    /// `nil` untuk promo, OTP, transaksi gagal, paylater, kartu kredit, dan pesan yang bukan Transaksi.
    public static func baca(judul: String, isi: String, app: String, diterima: Date) -> HasilBaca? {
        let teks = rapikan(String(String.UnicodeScalarView((judul + "\n" + isi).unicodeScalars.prefix(1_000))))
        guard !bukanTransaksi(teks) else { return nil }
        // Titik di dalam nominal tidak boleh dibaca sebagai akhir kalimat.
        let tanpaNominal = teks.ganti(polaNominal, "¤")

        let refund = teks.memuat(#"\brefund\b|pengembalian dana|dana (telah |sudah |udah )?(dikembalikan|kembali)"#)
        let isiSaldo = teks.memuat(#"\b(top ?up|isi saldo)\b"#)
        let setorTunai = teks.memuat(#"\b(setor tunai|setoran tunai|cash deposit)\b"#)
        let tarikTunai = teks.memuat(#"\b(tarik tunai|penarikan tunai|penarikan (di )?atm|cash withdrawal)\b"#)
        let nominal = nominal(teks)
        // Bila ragu, nominal ditambah tanda selesai cukup: lebih baik masuk Perlu dicek daripada hilang.
        guard refund || isiSaldo || tarikTunai || setorTunai || teks.memuat(kataMasuk) || teks.memuat(kataKeluar)
                || (nominal != nil && teks.memuat(#"\b(berhasil|sukses|success(ful)?)\b"#))
        else { return nil }
        // Tanpa nominal, hanya kalimat yang tegas menyebut transaksi selesai yang dianggap Transaksi.
        guard nominal != nil || tanpaNominal.memuat(transaksiTegas) else { return nil }

        let tanpaAngka = tanpaNominal.ganti(#"(?<![A-Za-z0-9])(?=[x-]*[\d*•])[\dx*•-]{4,}"#, "¤")
        let tunai = tarikTunai || setorTunai
        let masuk = refund || setorTunai || (!tarikTunai && uangMasuk(tanpaAngka, isiSaldo: isiSaldo))
        var nama = tunai ? "Tunai" : nama(tanpaAngka, masuk: masuk, isiSaldo: isiSaldo)
        if let n = nama, n.lowercased() == app.lowercased() { nama = nil }

        let jenis: JenisTransaksi =
            refund ? .refund : isiSaldo || tunai ? .transfer : masuk ? .pemasukan : .pengeluaran
        let berupaTransfer =
            teks.memuat(#"\b(transfer|trf|dikirim|terkirim|kirim uang|sent)\b"#)
            && !teks.memuat(#"\b(pembayaran|bayar|dibayar|membayar|belanja|pembelian|qris|merchant|paid|payment|purchase)\b"#)
        let judulBaru = nama.map { nama in
            switch jenis {
            case .refund: "Refund " + nama
            case .pemasukan: "Transfer dari " + nama
            case .transfer: tarikTunai ? "Tarik tunai" : setorTunai ? "Setor tunai" : "Top up " + nama
            default: (berupaTransfer ? "Transfer ke " : "Bayar ") + nama
            }
        }
        return HasilBaca(
            nominal: nominal, jenis: jenis, masuk: masuk, namaTerbaca: nama, judul: judulBaru, tanggal: diterima,
            tebakanKategori: tebakKategori(nama, teks, jenis))
    }

    // MARK: Nominal

    private static let polaNominal =
        #"(?<![A-Za-z])(?:Rp|IDR)\.?\s*(\d{1,3}(?:[.,]\d{3})+(?!\d)|\d+)(?:[.,](\d{1,2})(?!\d))?(?:\s?(rb|ribu|jt|juta)\b)?"#

    /// Nominal pertama yang bukan saldo, biaya, atau hadiah.
    static func nominal(_ teks: String) -> Int? {
        for cocok in teks.semua(polaNominal) {
            let sebelum = String(teks[..<cocok.range.lowerBound].suffix(28))
            if sebelum.memuat(#"(saldo|biaya|admin|fee|cashback|poin|koin|limit|min(imal|imum)?)\b[^.!?\n¤]*$"#),
                !sebelum.memuat(#"\b(top ?up|isi) saldo\b[^.!?\n]*$|\b(bertambah|ditambahkan|berkurang|terpotong|dipotong|didebet|didebit)\b[^.!?\n]*$"#)
            {
                continue
            }
            guard let utuh = Int(cocok.grup[0]!.filter(\.isNumber)) else { continue }
            let pecahan = cocok.grup[1] ?? ""
            let pengali = ["rb": 1_000, "ribu": 1_000, "jt": 1_000_000, "juta": 1_000_000][
                cocok.grup[2]?.lowercased() ?? ""]
            guard let pengali else { return utuh > 0 && utuh <= Rupiah.maksimum ? utuh : nil }  // sen dibuang
            let (hasil, luber) = utuh.multipliedReportingOverflow(by: pengali)
            guard !luber, hasil <= Rupiah.maksimum else { return nil }
            let tambahan = (Int(pecahan) ?? 0) * pengali / (pecahan.count == 1 ? 10 : 100)
            return hasil + tambahan <= Rupiah.maksimum ? hasil + tambahan : nil
        }
        return nil
    }

    // MARK: Penyaring

    private static let selesai =
        #"berhasil|sukses|telah|sudah|udah|diterima|menerima|terkirim|dikirim|mengirim|masuk|dibayar|dibeli|didebet|didebit|dikreditkan|berkurang|bertambah|terpotong|dipotong|autodebet|auto ?debit|paid|sent|received|successful|success|transferred|debited|credited"#
    private static let transaksiTegas =
        #"\b(transfer|pembayaran|bayar|transaksi|pembelian|top ?up|isi saldo|penarikan( tunai)?|tarik tunai|setor(an)? tunai|autodebet|refund|payment|purchase)\b[^.!?\n]{0,60}\b(berhasil|sukses|success(ful)?|dibeli)\b|\b(berhasil|sukses)\b[^.!?\n]{0,12}\b(transfer|bayar|kirim uang)\b"#
    private static let transaksiSelesai =
        transaksiTegas
        + #"|\b(udah|sudah|telah|berhasil) (dikirim|terkirim|diterima|dibayar|masuk)\b|\bmenerima (transfer|dana|uang)\b"#

    private static func bukanTransaksi(_ teks: String) -> Bool {
        // Kode 4–8 angka di dekat kata OTP selalu OTP, walaupun ada nominalnya.
        if teks.memuat(#"\b(otp|kode (verifikasi|rahasia|keamanan|akses)|verification code)\b"#),
            !teks.ganti(polaNominal, "¤").memuat(transaksiSelesai) || teks.memuat(#"\b(otp|kode)\b[^.\n]{0,40}(?<![\d.,])\d{4,8}(?![\d.,]*\d)"#)
        {
            return true
        }
        let tegas = teks.ganti(polaNominal, "¤").memuat(transaksiSelesai)
        if teks.memuat(#"\b(gagal|ditolak|dibatalkan|kedaluwarsa|kadaluarsa|failed|declined|cancell?ed|expired)\b"#),
            !teks.memuat(#"\brefund\b[^\n]*\b(berhasil|sukses|diterima|masuk)\b|dana[^.\n]*dikembalikan"#)
        {
            return true
        }
        // Kata ini sering menyertai pembayaran yang sudah beres ("pesanan sedang diproses").
        if teks.memuat(
            #"\b(menunggu|diproses|jatuh tempo|segera bayar|belum (di)?bayar|pending|processing|due)\b"#), !tegas
        {
            return true
        }
        // Permintaan uang, tagihan masuk, dan ajakan patungan belum memindahkan uang.
        if teks.memuat(
            #"\b(menerima|terima) (tagihan|permintaan)\b|\bpermintaan (uang|dana|pembayaran|transfer)\b|\b(me)?minta\b|\btagihan (baru|dari)\b|\b(patungan|split bill|request(ed|s)?)\b"#),
            !teks.memuat(#"\b(berhasil|sukses|successful|dibayar)\b"#)
        {
            return true
        }
        if teks.memuat(#"\b(pay ?later|\w+ ?later|kartu kredit|credit card|pinjaman|pinjam)\b"#) { return true }
        if teks.memuat(
            #"\b(promo|diskon|cashback|voucher|kupon|gratis|dapatkan|dapetin|menang|hadiah|klaim|yuk|buruan|cuma|mulai dari|hemat|undian|bonus|penawaran|potongan|hingga|s/d|min\.|minimal|discount|reward|free|win|claim|offer|off)\b"#),
            !tegas
        {
            return true
        }
        // Kabar pengiriman barang dari Shopee atau Gojek juga memakai kata "dikirim" dan "diterima".
        if teks.memuat(#"\b(pesanan|paket|kurir|resi)\b"#),
            !teks.memuat(#"\b(pembayaran|bayar|dibayar|pembelian|dibeli|refund|transfer|berkurang|autodebet|paid)\b"#)
        {
            return true
        }
        return !teks.memuat(#"\b("# + selesai + #")\b"#)
    }

    // MARK: Arah dan nama

    private static let kataMasuk =
        #"\b(menerima|terima|diterima|masuk|dikreditkan|ditambahkan|kiriman|transfer dari|mengirim(kan)?|bertambah|received|credited)\b"#
    private static let kataKeluar =
        #"\b(dikirim|terkirim|kirim|transfer|trf|pembayaran|bayar|dibayar|membayar|belanja|pembelian|transaksi|didebet|didebit|debit|autodebet|berkurang|terpotong|dipotong|beli|dibeli|paid|sent|payment|purchase|debited)\b"#

    private static func uangMasuk(_ teks: String, isiSaldo: Bool) -> Bool {
        if teks.memuat(#"\bmengirim(kan)?\b[^\n]{0,40}\b(ke|kepada|untuk) (kamu|anda)\b|\bsent you\b"#) { return true }
        if teks.memuat(#"\b(received|credited|menerima|kamu terima|dikreditkan|(dana|uang|transfer|saldo) masuk|masuk ke)\b"#) { return true }
        let adaTujuan = teks.memuat(#"\b(ke|kepada|to)\b"#)
        if isiSaldo { return teks.memuat(#"\bdari\b"#) || teks.memuat(#"\b(ditambahkan|bertambah)\b"#) }
        if teks.memuat(#"\b(transfer|kiriman|uang|dana)\b[^.!?\n]{0,24}\bdari\b"#), !adaTujuan { return true }
        return (teks.memuat(kataMasuk) && !teks.memuat(kataKeluar)) || (teks.memuat(#"\bditerima dari\b"#) && !adaTujuan)
    }

    private static let akhirNama =
        #"(?=\s*(?:¤|\n|$|[,!?(;]|\.(?:\s|$)|:|\s-\s)|\s+(?:sebesar|senilai|sejumlah|seharga|pada|tgl|tanggal|jam|pukul|berhasil|sukses|telah|sudah|udah|mengirim|on|at|using|from|to|successful|via|dengan|menggunakan|pakai|melalui|lewat|dari|ke|di|untuk|yang|no|ref|a/n|a\.n\.?|an\.)\b)"#

    private static func nama(_ teks: String, masuk: Bool, isiSaldo: Bool) -> String? {
        let depan =
            isiSaldo && !masuk
            ? [#"\btop ?up(?: saldo)?\s+"#, #"\bisi saldo\s+"#, #"\bke\s+"#]
            : masuk
                ? [#"\ba\.?/?n\.?\s+"#, #"\bdari\s+"#, #"\bfrom\s+"#, #"^(?=[^\n]{0,40}\b(?:mengirim|sent you)\b)"#]
                : [#"\ba\.?/?n\.?\s+"#, #"\b(?:ke|kepada|to)\s+(?:¤\s*)?"#, #"\bdi\s+"#, #"\bat\s+"#, #"\b(?:pembayaran|bayar|pembelian|untuk)\s+"#]
        // Refund menyebut tokonya langsung: "Refund Toko X".
        let pola = masuk && !isiSaldo ? depan + [#"\b(?:refund|pengembalian dana)\s+(?:dari\s+)?"#] : depan
        for awal in pola {
            for cocok in teks.semua(awal + #"([^\s¤].{0,60}?)"# + akhirNama) {
                if let nama = bersihkan(cocok.grup[0]!, simpanBank: isiSaldo) { return nama }
            }
        }
        return nil
    }

    private static let bank =
        #"bank central asia|bank jago|bank mandiri|bank bri|bank bni|bank bca|bca digital|bca|bri|bni|bsi|btn|mandiri|jago|seabank|cimb niaga|cimb|permatabank|permata|danamon|blu|jenius|smbc|btpn|bank neo|neobank|allo bank|superbank|krom|gopay|ovo|dana|shopeepay|linkaja|astrapay"#

    /// Membuang nama bank di depan nama orang, dan menolak kata umum seperti "rekening kamu".
    private static func bersihkan(_ mentah: String, simpanBank: Bool) -> String? {
        var nama = mentah.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        nama = nama.ganti(#"^(rekening|rek|akun|saldo|merchant|toko merchant)\b\.?\s*"#, "")
        if !simpanBank {
            let tanpaBank = nama.ganti(#"^(?:"# + bank + #")\b[\s-]*"#, "")
            if !tanpaBank.isEmpty { nama = tanpaBank }
        }
        nama = nama.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        if nama.count < 2
            || nama.memuat(
                #"^(paket|pulsa|tagihan|cicilan|pesanan|order|you|your|kamu|anda|mu|nya|ini|itu|sini|dana|uang|transfer|berhasil|sukses|telah|sudah|udah|qris|tunai|aplikasi|app|transaksi|pembayaran|nominal|total|tujuan|penerima|pengirim|teman|dompet)\b"#)
        {
            // "DANA" juga nama e-wallet, jadi hanya boleh saat Top up.
            if !(simpanBank && nama.lowercased() == "dana") { return nil }
        }
        guard nama == nama.uppercased(), nama.contains(where: \.isLetter) else { return nama }
        let tetap: Set = ["PT", "CV", "UD", "TBK", "ATM", "SPBU", "OVO", "DANA", "BCA", "BRI", "BNI", "BSI", "BTN", "PLN"]
        return nama.split(separator: " ").map { tetap.contains(String($0)) ? String($0) : $0.capitalized }
            .joined(separator: " ")
    }

    // MARK: Kategori

    private static let petunjuk: [(kategori: String, pola: String)] = [
        ("Biaya admin", #"\bbiaya (admin|layanan)\b"#),
        ("Listrik", #"\b(pln|listrik)\b"#),
        ("Ngopi", #"\b(kopi|coffee|kafe|cafe|kedai|espresso)\b"#),
        ("Makan", #"\b(warung|resto|restoran|rumah makan|bakso|soto|nasi|ayam|sate|mie?|geprek|padang|seafood|dapur|gofood|grabfood|shopeefood|bakery|roti|martabak|catering)\b"#),
        ("Transport", #"\b(goride|gocar|grab|ojek|taksi|taxi|parkir|tol|kereta|kai|krl|mrt|lrt|transjakarta|spbu|bensin|pertamina|bengkel|tiket)\b"#),
        ("Kesehatan", #"\b(apotek|apotik|klinik|rumah sakit|dokter|farma)\b"#),
        ("Hiburan", #"\b(bioskop|cinema|film|musik|game|konser|karaoke|streaming)\b"#),
        ("Belanja", #"\b(toko|store|shop|swalayan|minimarket|supermarket|\w*mart|market|mall|butik)\b"#),
    ]

    private static func tebakKategori(_ nama: String?, _ teks: String, _ jenis: JenisTransaksi) -> String? {
        if jenis == .pemasukan { return teks.memuat(#"\b(gaji|salary|payroll)\b"#) ? "Gaji" : nil }
        guard jenis == .pengeluaran else { return nil }
        for sumber in [nama, teks].compactMap({ $0 }) {
            if let cocok = petunjuk.first(where: { sumber.memuat($0.pola) }) { return cocok.kategori }
        }
        return nil
    }

    private static func rapikan(_ teks: String) -> String {
        let rapi = teks.ganti(#"[\x{00A0}\x{202F}\x{2009}\t ]+"#, " ")
        // Karakter kontrol dan format tidak terlihat, tetapi bisa membalik tampilan nama.
        return String(String.UnicodeScalarView(rapi.unicodeScalars.filter {
            $0 == "\n" || ($0.properties.generalCategory != .control && $0.properties.generalCategory != .format)
        }))
    }
}

// MARK: Regex

private struct Cocok {
    let range: Range<String.Index>
    let grup: [String?]
}

extension String {
    private static func regex(_ pola: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pola, options: [.caseInsensitive, .anchorsMatchLines])
    }

    fileprivate func memuat(_ pola: String) -> Bool {
        Self.regex(pola).firstMatch(in: self, range: NSRange(startIndex..., in: self)) != nil
    }

    fileprivate func ganti(_ pola: String, _ pengganti: String) -> String {
        Self.regex(pola).stringByReplacingMatches(
            in: self, range: NSRange(startIndex..., in: self), withTemplate: pengganti)
    }

    fileprivate func semua(_ pola: String) -> [Cocok] {
        Self.regex(pola).matches(in: self, range: NSRange(startIndex..., in: self)).map { m in
            Cocok(
                range: Range(m.range, in: self)!,
                grup: (1..<max(1, m.numberOfRanges)).map { Range(m.range(at: $0), in: self).map { String(self[$0]) } })
        }
    }
}
