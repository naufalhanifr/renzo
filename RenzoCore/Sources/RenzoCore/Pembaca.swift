import CryptoKit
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
    /// Biaya admin yang disebut bersama transfer atau pembayaran; dicatat sebagai Pengeluaran sendiri.
    public var biaya: Int? = nil
    /// `false` bila kalimatnya tidak jelas uang masuk atau keluar; pemilik yang memilih jenisnya.
    public var pasti = true
    /// Sidik bentuk kalimat notifikasi; dipakai mengingat jenis yang dipilih pemilik. Bukan teksnya.
    public var sidik: String? = nil
    /// "Kantong Jajan" atau "•••• 1234" milik pemilik, untuk menebak Pocket.
    public var pengenal: String? = nil
    /// Sebutannya bisa milik pihak lain ("kartu ****9876", "di Kantong Ajaib"): tidak pernah dilewati atau diingat.
    public var pengenalRagu = false
    /// Sisi penerima dan app atau bank yang disebut teksnya: hanya untuk mencocokkan, tidak disimpan.
    public var pengenalLawan: String? = nil
    public var appDisebut: [String] = []
    /// Pengirimnya pemilik sendiri dan tujuannya rekeningnya: pindahan, bila bank tujuannya Pocket terdaftar.
    public var keSendiri = false
    /// `false` hanya dari gambar tanpa jam yang pasti: Mirip diperiksa sehari penuh.
    public var jamPasti = true
    /// Gambar dengan "Total Biaya" yang artinya tidak bisa dipastikan.
    public var nominalRagu = false
}

/// Pembaca umum teks notifikasi, bukan template per bank. Teks masuk tidak disimpan dan tidak ditulis ke log.
///
/// Pola yang sudah terbukti hanya kalimat GoPay "Rp… udah dikirim ke [BANK] [NAMA]". Pola lain masih dugaan.
public enum Pembaca {
    /// `nil` untuk promo, OTP, transaksi gagal, paylater, kartu kredit, dan pesan yang bukan Transaksi.
    /// `ingat` memberi jenis yang dulu dipilih pemilik untuk bentuk kalimat yang sama.
    public static func baca(
        judul: String, isi: String, app: String, sendiri: [String] = [], diterima: Date, ingat: (String) -> JenisTransaksi? = { _ in nil }
    ) -> HasilBaca? {
        let teks = disamakan(judul, isi)
        let saringan = saring(teks)
        guard saringan != .buang else { return nil }
        // Kredit yang tidak jelas dipakai atau dibayar: pemilik yang menentukan.
        let ragu = saringan == .ragu || teks.memuat(polaKredit) && !teks.memuat(bayarTagihan)
        func urai(_ t: String) -> HasilBaca? {
            uraikan(t, app: app, sendiri: sendiri, diterima: diterima, ragu: ragu, ingat: ingat)
        }
        let inti = tanpaEkor(teks)
        func lengkapi(_ h: HasilBaca?) -> HasilBaca? {
            guard var h else { return nil }
            if keterangan(inti) { h.pasti = false }
            // Nama yang dipotong atau disamarkan bank tetap bertanda, supaya tidak dianggap utuh.
            if let nama = h.namaTerbaca,
                inti.range(
                    // "NAMA ****1234" itu nomor rekening di belakang nama utuh, bukan potongan.
                    of: NSRegularExpression.escapedPattern(for: nama) + #"(?! [*•x]+ ?\d) ?(\*|•|…|\.\.|x{3})"#,
                    options: [.regularExpression, .caseInsensitive]) != nil
            {
                h.namaTerbaca = nama + "…"
            }
            h.pengenal = pengenal(inti, masuk: h.masuk)
            h.pengenalRagu = h.pengenal != nil && pengenal(inti, masuk: h.masuk, hanyaJelas: true) != h.pengenal
            h.pengenalLawan = pengenal(inti, masuk: !h.masuk).flatMap { $0 == h.pengenal ? nil : $0 }
            // "dari Kantong A" dan "ke Kantong B" yang sudah terjadi: arahnya jelas, dan namanya bukan nama toko.
            if h.pengenal?.hasPrefix("Kantong ") == true, h.pengenalLawan?.hasPrefix("Kantong ") == true,
                inti.memuat(#"\bdari (kantong|kantung|pocket|saku)\b"#), inti.memuat(#"\bke (kantong|kantung|pocket|saku)\b"#),
                inti.memuat(#"\b(berhasil|sukses|sudah|telah|dipindahkan|memindahkan|masuk)\b"#)
            {
                (h.jenis, h.pasti, h.judul, h.namaTerbaca) = (.transfer, true, nil, nil)
            }
            if h.pengenalLawan != nil {
                let kata = " " + NamaTeks.kata(inti).joined(separator: " ") + " "
                h.appDisebut = (AplikasiDidukung.semua + bankDisebut).filter {
                    kata.contains(" " + NamaTeks.kata($0).joined(separator: " ") + " ")
                }
            }
            return h
        }
        // Jenis, arah, dan nama diambil dari judul dan kalimat yang memuat nominal. Kalimat lain baru dipakai
        // bila kalimat itu tidak menentukan arah, atau hanya untuk melengkapi nama.
        let fokus = kalimatBernominal(inti)
        // Tanda uang keluar di kalimat lain tetap dihitung untuk rekening tersamar.
        let kirimKeLuar = inti.memuat(#"\bmasuk ke (rekening|rek\.?) ?[*•x]"#) && inti.memuat(tandaKirim)
        guard !kirimKeLuar, fokus != inti, let dekat = urai(fokus), dekat.pasti else { return lengkapi(urai(inti)) }
        if dekat.namaTerbaca == nil, let utuh = urai(inti), utuh.namaTerbaca != nil,
            (utuh.jenis, utuh.masuk) == (dekat.jenis, dekat.masuk)
        {
            return lengkapi(utuh)
        }
        return lengkapi(dekat)
    }

    private static let kataSelesai =
        #"\b(berhasil|sukses|successful|selesai|masuk|diterima|didebet|didebit|terpotong|dipotong|dibayar|debited|charged)\b|\b(udah|sudah|telah) (di)?(potong|bayar|debet|debit)|(?<!biaya )\b(transfer|bayar|pembayaran|kirim|dikirim)( (rp|idr)\.? ?[\d.,]+)? ke\b"#
    private static let pengumumanBiaya =
        #"\bbiaya\b[^\n]*\b(jadi|menjadi)\b|\b(kini|mulai \d{1,2} \p{L}+)\b[^\n]*\bbiaya\b|\bbiaya\b[^\n]*\b(kini|mulai \d{1,2} \p{L}+)\b"#

    /// Ringkasan periode lalu dan pengumuman biaya tanpa kejadiannya sendiri: belum pasti, tidak dibuang.
    private static func keterangan(_ teks: String) -> Bool {
        !teks.memuat(kataSelesai)
            && teks.memuat(#"\b(ringkasan|rangkuman)\b|\b(bulan|minggu|tahun) (lalu|kemarin)\b|"# + pengumumanBiaya + #"|\bbiaya\b[^\n]*\bper (transfer|transaksi)\b"#)
    }

    private static func kalimatBernominal(_ teks: String) -> String {
        let baris = teks.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        // Titik sesudah "Rp", sapaan, atau singkatan satu huruf bukan akhir kalimat.
        let kalimat = baris.dropFirst().joined(separator: "\n")
            .ganti(#"(?<![ .\n][A-Za-z])(?<!\b(?:Rp|IDR|Bpk|Ibu|Sdr|Hj|Dr|No|Jl|Rek))([.!?])[ \t]+"#, "$1\n")
            .split(separator: "\n").map(String.init)
        let bernominal = kalimat.filter { $0.memuat(polaNominal) }
        guard !bernominal.isEmpty, bernominal.count < kalimat.count else { return teks }
        return ([baris[0]] + bernominal).joined(separator: "\n")
    }

    /// Teks notifikasi tanpa catatan bebas, dengan penulisan nominal dan "top up" yang sudah disamakan.
    private static func disamakan(_ judul: String, _ isi: String) -> String {
        let semua = rapikan(String(String.UnicodeScalarView((judul + "\n" + isi).unicodeScalars.prefix(1_000))))
        // Catatan bebas dari pengirim tidak boleh menentukan jenis, nama, atau nominal.
        // "Top-up", "Rp1.500 .000", "50.000 rupiah", dan "Transfer 50.000 ke" disamakan dulu.
        let teks = semua.ganti(#"\b(catatan|pesan|berita|keterangan|ket|note)\s*:[^\n]*"#, "")
            .ganti(#"\btop-up\b"#, "top up")
            .ganti(#"\bs\.d\."#, "sd")
            .ganti(#"((?:Rp|IDR)\.? ?\d[\d.,]*) dr "#, "$1 dari ")
            .ganti(#"(\d) ([.,]\d{3})(?!\d)"#, "$1$2")
            .ganti(#"(?<![\d.,]|Rp|Rp |IDR |Rp\.|Rp\. )(\d{1,3}(?:\.\d{3})+) rupiah\b"#, "Rp$1")
            .ganti(#"\b(transfer|trf|sebesar) (\d{1,3}(?:\.\d{3})+)(?![\d.])"#, "$1 Rp$2")
        return teks
    }

    /// Kalimat yang memuat nominal transaksinya, tanpa catatan dan ekor promo.
    static func kalimatNominal(_ judul: String, _ isi: String) -> String {
        tanpaEkor(disamakan(judul, isi))
            .ganti(#"(?<!\b(?:Rp|IDR))([.!?])[ \t]+"#, "$1\n")
            .components(separatedBy: "\n")
            .filter { $0.memuat(polaNominal) }
            .joined(separator: "\n")
    }

    /// Kalimat ajakan, promo, dan "jika gagal …" tidak boleh menentukan jenis, arah, nama, atau nominal.
    private static func tanpaEkor(_ teks: String) -> String {
        let inti = teks.ganti(#"([.!?])[ \t]+(?=(yuk|ayo|jangan|dapatkan|dapetin|nikmati|ajak|promo|info)\b)"#, "$1\n")
            .ganti(#"\b(jika|kalau|apabila)\b[^\n]*"#, "")
            // Syarat dan uang kembali yang belum terjadi bukan tanda Refund. Titik di dalam nominal dilewati.
            .ganti(#"\b(bila|dalam hal)\b(?:[^.!?\n]|\.(?=\d))*"#, "")
            .ganti(#"(?:(?<=[.!?,;] )|^)(?:[^.!?\n,;]|\.(?=\d))*\b(akan|bisa|dapat) (di ?)?(kembalikan|refund)\b(?:[^.!?\n]|\.(?=\d))*"#, "")
            .ganti(#"^[ \t]*(yuk|ayo|jangan|dapatkan|dapetin|nikmati|ajak|promo|info)\b[^\n]*"#, "")
        // Kalimat pengumuman biaya bukan biaya transaksi ini.
        let kalimat = inti.ganti(#"(?<!\b(?:Rp|IDR))([.!?])[ \t]+(?=\p{Lu})"#, "$1\n").components(separatedBy: "\n")
        let nyata = kalimat.filter { !$0.memuat(pengumumanBiaya) || $0.memuat(kataSelesai) }
        if nyata.count < kalimat.count, nyata.joined(separator: "\n").memuat(polaNominal) {
            return nyata.joined(separator: "\n")
        }
        // Bila nominalnya justru ada di ekor, teks utuh yang dipakai.
        return inti.memuat(polaNominal) || !teks.memuat(polaNominal) ? inti : teks
    }

    private static func uraikan(
        _ teks: String, app: String, sendiri: [String], diterima: Date, ragu: Bool, ingat: (String) -> JenisTransaksi?
    ) -> HasilBaca? {
        // Titik di dalam nominal tidak boleh dibaca sebagai akhir kalimat.
        let tanpaNominal = teks.ganti(polaNominal, "¤")

        let refund = teks.memuat(polaRefund)
        let isiSaldo = teks.memuat(#"\b(top ?up|isi saldo|jadi saldo|isi (gopay|ovo|dana|shopeepay|linkaja|astrapay))\b|\bsaldo\b[^.\n]{0,30}\bterisi\b"#)
        let setorTunai = teks.memuat(#"\b(setor( uang)? tunai|setoran tunai|cash deposit)\b"#)
        let tarikTunai = teks.memuat(#"\b((tarik|penarikan)( uang)? tunai|penarikan\b(?:[^.\n]|\.(?=\d)){0,30}\batm|cash withdrawal)\b"#)
        // Susunan kalimat yang tidak dikenal pun masuk Perlu dicek selama ada angka rupiah dan tidak ada tanda
        // untuk diabaikan. Tanpa angka, hanya kalimat yang tegas menyebut transaksi selesai.
        let (nominal, biaya, biayaRagu) = angka(teks)
        // Semua angkanya Rp0: tidak ada uang yang berpindah.
        guard !daftarAngka(teks).isEmpty || !teks.memuat(polaNominal) else { return nil }
        // Mata uang asing tetap masuk Perlu dicek, nominalnya diisi pemilik.
        let asing = teks.memuat(valas)
        guard adaAngka(teks) || asing || tanpaNominal.memuat(transaksiTegas) else { return nil }

        let tanpaAngka = tanpaNominal.ganti(#"(?<![A-Za-z0-9])(?=[x-]*[\d*•])[\dx*•-]{4,}"#, "¤")
        let tunai = tarikTunai || setorTunai
        let terbacaSendiri: Bool? =
            ragu ? nil : setorTunai ? true : tarikTunai ? false : arah(tanpaAngka, app: app, sendiri: sendiri, isiSaldo: isiSaldo, refund: refund)
        // Bacaan arah ikut disidik: pilihan untuk kalimat yang ragu tidak boleh menimpa kalimat yang arahnya jelas.
        let sidik = sidik(teks, app, arah: terbacaSendiri)
        let keSendiri =
            !ragu && !isiSaldo && terbacaSendiri == nil && teks.memuat(keRekening) && !adaPenerimaLain(teks)
            && dariPemilik(teks, app: app, sendiri: sendiri)
        // Ingatan hanya untuk kalimat yang arahnya tidak terbaca: sidik tidak memuat nama, jadi satu koreksi akan
        // ikut membalik kiriman orang lain, atau pindahan ke rekening sendiri.
        let dipilih = terbacaSendiri == nil && !keSendiri ? sidik.flatMap(ingat) : nil
        let terbaca: Bool? =
            switch dipilih {
            case .pemasukan, .refund: true
            case .pengeluaran: false
            default: terbacaSendiri
            }
        var masuk = terbaca == true
        var nama = tunai ? "Tunai" : nama(tanpaAngka, masuk: masuk, isiSaldo: isiSaldo)
        if let n = nama, n.lowercased() == app.lowercased() || n.lowercased().hasPrefix("top up") { nama = nil }
        // "Isi saldo DANA via BCA" di DANA: tujuannya app ini sendiri, jadi yang dicari asalnya.
        if isiSaldo, nama == nil,
            let asal = teks.semua(#"\b(?:via|dari(?: top ?up| rekening)?)\s+("# + bank + #")\b"#).first?.grup[0],
            asal.lowercased() != app.lowercased()
        {
            nama = asal
            masuk = true
        }

        // Refund yang arahnya tidak jelas tidak boleh tampil sebagai Refund.
        var jenis: JenisTransaksi =
            dipilih
            ?? (refund && terbaca != nil ? .refund : isiSaldo || tunai ? .transfer : masuk ? .pemasukan : .pengeluaran)
        let berupaTransfer =
            teks.memuat(#"\b(transfer|trf|dikirim|terkirim|kirim uang|sent)\b"#)
            && !teks.memuat(#"\b(pembayaran|bayar|dibayar|membayar|belanja|pembelian|qris|merchant|paid|payment|purchase)\b"#)
        var judulBaru = nama.map(JudulOtomatis.rapikan).map { nama in
            switch jenis {
            case .refund: "Refund " + nama
            case .pemasukan: "Transfer dari " + nama
            case .transfer: tarikTunai ? "Tarik Tunai" : setorTunai ? "Setor Tunai" : "Top Up " + nama
            default: (berupaTransfer ? "Transfer ke " : "Bayar ") + nama
            }
        }
        var pasti = dipilih != nil || terbaca != nil
        let sudahTermasuk = teks.memuat(#"\b(termasuk|include[ds]?|including|total (bayar|pembayaran))\b"#)
        var tebakan = tebakKategori(
            nama, biaya == nil && !sudahTermasuk ? teks : teks.ganti(#"\bbiaya[^.\n]*"#, ""), jenis)
        if dipilih == nil, !refund, biayaSaja(teks, keluar: terbacaSendiri == false), terbacaSendiri != true {
            (jenis, masuk, nama, judulBaru, tebakan) = (.pengeluaran, false, nil, judulBiaya, "Admin")
            pasti = !ragu
        }
        if biayaRagu, !masuk { pasti = false }
        // Lawannya bank tujuan; "ke rekeningmu" bukan nama.
        if keSendiri {
            nama = teks.semua(namaTujuanSendiri).first?.grup[0]
            judulBaru = nil
        }
        return HasilBaca(
            nominal: nominal, jenis: jenis, masuk: masuk, namaTerbaca: nama, judul: judulBaru,
            tanggal: waktu(teks, diterima), tebakanKategori: tebakan, biaya: masuk ? nil : biaya, pasti: pasti,
            sidik: sidik, keSendiri: keSendiri)
    }

    static let judulBiaya = "Bayar Admin"

    static let bankDisebut = ["Mandiri", "BCA", "BRI", "BNI", "BSI", "CIMB", "Permata", "Danamon"]

    /// Nama kantong atau 4 angka terakhir di sisi pemilik. Sisi lawan tidak diambil; lebih dari satu calon berarti
    /// tidak ditebak.
    static func pengenal(_ teks: String, masuk: Bool, hanyaJelas: Bool = false) -> String? {
        let kataNama = #"(?!(?:kamu|anda|mu|ke|dari|berhasil|sukses|sudah|telah|udah|rp|idr|sebesar|senilai)\b)(?-i:\p{Lu})[\p{L}\p{N}]*"#
        let pola = [
            #"(?:[*•●]|x{2})[*•●x]*[ -]?(\d{4})(?![\d*•●x])"#,
            #"\b(?:kantong|kantung|pocket|saku) ("# + kataNama + #"(?: "# + kataNama + #"){0,3})"#,
        ]
        // Teks dalam tanda kutip adalah pesan orang, bukan keterangan bank.
        let teks = teks.ganti(#""[^"\n]*"|“[^”\n]*”"#, " ")
        var calon: Set<String> = []
        for (urutan, p) in pola.enumerated() {
            for cocok in teks.semua(p) {
                // Arah terakhir di kalimat yang sama menentukan itu rekening siapa.
                let depan = String(teks[..<cocok.range.lowerBound]).ganti(#"(?s)^.*[.!?;](?=\s)"#, "")
                // "di rekening" hanya penanda sisi penerima bila uangnya masuk.
                let kata = #"\b(dari|from|sumber|asal|pengirim|ke|kepada|to|penerima|tujuan"# + (masuk ? #"|di(?= rek)"# : "") + #")\b"#
                let arah = depan.semua(kata).last?.grup[0]?.lowercased()
                if let arah, ["ke", "kepada", "to", "penerima", "tujuan", "di"].contains(arah) != masuk { continue }
                let isi = cocok.grup[0]!
                // Nomor pembayaran atau pelanggan, bukan rekening pemilik.
                let layanan =
                    #"\b(va|virtual account|pelanggan|meter|pln|pdam|bpjs)\b(?:(?!\b(dari|from|rek|rekening)\b)[^.!?\n]){0,20}$"#
                if urutan == 0, depan.memuat(layanan) { continue }
                // Jelas milik pemilik: penanda asal atau rekening tepat di depannya.
                let penanda =
                    #"\b(dari|from|ke|to|sumber( dana)?|asal|pakai|menggunakan|dengan|rek(ening)?|tabungan"#
                    // "Transaksi Kartu ****1234" pada uang keluar jelas kartu pemilik.
                    + (masuk ? "" : #"|(transaksi|belanja)( dengan)? kartu( (debit|kredit))?"#) + #")\b\.?( ?:)?( (bank|rek(ening)?\.?|kartu|debit|tabungan|kamu|anda|mu|"#
                    + bankDisebut.joined(separator: "|") + #"))*\s*$"#
                if hanyaJelas, !String(teks[..<cocok.range.lowerBound]).memuat(penanda) { continue }
                if urutan == 0 {
                    calon.insert("•••• " + isi)
                } else if !isi.memuat(#"\d{5}"#) {
                    calon.insert("Kantong " + isi.capitalized)
                }
            }
        }
        return calon.count == 1 ? calon.first : nil
    }

    /// Notifikasi yang isinya hanya biaya: satu nominal, dan kata biaya, admin, atau fee menerangkannya langsung.
    /// Kecilnya nominal tidak dipakai menebak. "fee" sendirian bisa berarti honor, jadi hanya bila jelas keluar.
    private static func biayaSaja(_ teks: String, keluar: Bool) -> Bool {
        let calon = daftarAngka(teks).filter { !bukanUang($0.sebelum) }
        guard calon.count == 1, !teks.memuat(#"\b(kembali|pengembalian|dikembalikan|batal|pembatalan|koreksi|void|reversal)\b"#) else { return false }
        let label =
            #"\b(biaya( (admin(istrasi)?|layanan|transaksi|transfer|top ?up( (gopay|ovo|dana|shopeepay|linkaja|astrapay))?|tarik tunai|bulanan|penanganan|bi[- ]?fast|antar ?bank))*|admin( fee)?"#
            + (keluar ? "|fee" : "") + #")( (sebesar|senilai|sejumlah))?\s*:?\s*$"#
        return calon[0].sebelum.memuat(label)
    }

    /// Jam yang tertulis di notifikasi didahulukan; selain itu waktu notifikasi tiba.
    private static func waktu(_ teks: String, _ diterima: Date) -> Date {
        guard teks.memuat(#"\b([01]?\d|2[0-3])[:.][0-5]\d(?![\d.,])"#), let tertulis = tanggal(teks, .renzo),
            tertulis <= diterima + 300, tertulis > diterima - 30 * 86_400
        else { return diterima }
        return tertulis
    }

    // MARK: Bentuk kalimat

    /// Kata transaksi milik Renzo. Kata lain, termasuk nama orang dan toko, serta angka, tidak ikut disidik.
    private static let kataBentuk: Set<String> = [
        "kamu", "anda", "telah", "sudah", "udah", "berhasil", "sukses", "transfer", "kirim", "dikirim", "terkirim",
        "mengirim", "mentransfer", "ditransfer", "terima", "diterima", "menerima", "masuk", "keluar", "ke", "dari",
        "kepada", "di", "untuk", "pembayaran", "bayar", "dibayar", "membayar", "transaksi", "pembelian", "beli",
        "membeli", "dibeli", "top", "up", "isi", "saldo", "tarik", "setor", "tunai", "rekening", "dana", "uang",
        "refund", "pengembalian", "kembali", "dikembalikan", "batal", "dibatalkan", "debet", "didebet", "debit",
        "kredit", "dikreditkan", "berkurang", "bertambah", "sebesar", "senilai", "qris", "bunga", "biaya", "admin",
        "via", "melalui", "dengan", "akun", "dipotong", "terpotong", "didebit", "autodebet", "nambah",
        "ditambahkan", "mendarat", "belanja", "menggunakan", "trx", "dikredit", "credited", "debited", "paid",
        "purchase", "incoming", "kiriman", "pemasukan", "pengeluaran", "penarikan", "terpakai", "kepakai", "dipakai",
        "digunakan", "charged", "terdebet", "kedebet", "kepotong", "sent", "received", "payment", "from", "to", "you", "your", "successful",
    ]

    /// `nil` bila kata yang tersisa kurang dari tiga: terlalu umum untuk diingat.
    private static func sidik(_ teks: String, _ app: String, arah: Bool?) -> String? {
        let kata = NamaTeks.kata(teks).filter(kataBentuk.contains)
        guard kata.count >= 3 else { return nil }
        let bacaan = arah.map { $0 ? "masuk" : "keluar" } ?? "ragu"
        let bentuk = [NamaTeks.kata(app).joined(separator: " "), kata.joined(separator: " "), bacaan].joined(separator: "|")
        return SHA256.hash(data: Data(bentuk.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Nominal

    private static let polaNominal =
        #"(?<![A-Za-z])(?:Rp|IDR)\.?\s*(\d{1,3}(?:[.,]\d{3})+(?!\d)|\d{1,3}(?: \d{3})+(?!\d)|\d+)(?:[.,](\d{1,2})(?!\d))?(?:\s?(rb|ribu|k|jt|juta|miliar|milyar)\b)?"#

    private static let pengali = [
        "rb": 1_000, "ribu": 1_000, "k": 1_000, "jt": 1_000_000, "juta": 1_000_000, "miliar": 1_000_000_000,
        "milyar": 1_000_000_000,
    ]

    /// Angka di kalimat, dengan keterangan yang mendahuluinya. `nilai` kosong bila di atas batas.
    private static func daftarAngka(_ teks: String) -> [(nilai: Int?, sebelum: String, sesudah: String)] {
        teks.semua(polaNominal).compactMap { cocok in
            let sebelum = String(teks[..<cocok.range.lowerBound].suffix(48))
            let sesudah = String(teks[cocok.range.upperBound...].prefix(48))
            guard let utuh = Int(cocok.grup[0]!.filter(\.isNumber)) else { return (nil, sebelum, sesudah) }
            let pecahan = cocok.grup[1] ?? ""
            var nilai = utuh  // sen dibuang
            if let kali = cocok.grup[2].flatMap({ pengali[$0.lowercased()] }) {
                let (hasil, luber) = utuh.multipliedReportingOverflow(by: kali)
                guard !luber, hasil <= Rupiah.maksimum else { return (nil, sebelum, sesudah) }
                nilai = hasil + (Int(pecahan) ?? 0) * kali / (pecahan.count == 1 ? 10 : 100)
            }
            if nilai == 0 { return nil }
            return (nilai <= Rupiah.maksimum ? nilai : nil, sebelum, sesudah)
        }
    }

    static let sudahDihitung = #"((sudah|udah|telah) termasuk(?!\s*(ppn|pajak))|termasuk (di|ke) ?dalam\b|included\b)"#

    private static func berlabel(_ sebelum: String, _ label: String) -> Bool {
        sebelum.memuat(#"\b("# + label + #")\b[^.!?\n]*$"#)
    }

    /// Saldo, limit, dan poin bukan uang yang berpindah.
    private static func bukanUang(_ sebelum: String) -> Bool {
        berlabel(sebelum, "saldo(?! masuk)|limit|poin|koin|min|minimal|minimum")
            && !berlabel(sebelum, "(top ?up|isi) saldo|nambah|bertambah|ditambahkan|terisi|berkurang|terpotong|dipotong|didebet|didebit")
    }

    private static func adaAngka(_ teks: String) -> Bool { daftarAngka(teks).contains { !bukanUang($0.sebelum) } }

    /// Nominal yang dibayar, dan biaya admin di sampingnya. Bila ragu angka yang mana, nominal `nil`:
    /// kosong lebih baik daripada salah.
    private static func angka(_ teks: String) -> (nominal: Int?, biaya: Int?, ragu: Bool) {
        let calon = daftarAngka(teks).filter { !bukanUang($0.sebelum) }
        // Keterangan yang paling dekat dengan angkanya yang berlaku.
        let sampingan = { (sebelum: String) in
            berlabel(sebelum, "biaya|biaya administrasi|admin|fee|cashback|diskon|hemat|potongan|voucher|bonus|ongkir|ongkos kirim|hingga|sd|s/d|hadiah|menangkan")
                && !sebelum.memuat(#"\b(bayar|dibayar|membayar|transfer|top ?up|sebesar)\b[^.!?\n]{0,12}$"#)
        }
        let dibayar = calon.filter { $0.sebelum.memuat(#"\b(dibayar|total bayar|total pembayaran)\b[^.!?\n]{0,12}$"#) }
        let pokok = dibayar.isEmpty ? calon.filter { !sampingan($0.sebelum) } : dibayar
        let nilai = Set((pokok.isEmpty ? calon : pokok).map(\.nilai))
        var nominal = nilai.count == 1 ? nilai.first! : nil
        // "Total pembayaran" atau "termasuk biaya": biayanya sudah ada di nominal.
        let adaTotal =
            calon.contains { $0.sebelum.memuat(#"\btotal (bayar|pembayaran)\b[^.!?\n]{0,12}$"#) }
            && !teks.memuat(#"\b(belum|tidak|di ?luar|not|ditambah|exclud\w+)\b[^.!?\n]{0,16}\b(biaya|admin|fee)\b"#)
        let biaya = pokok.isEmpty || adaTotal
            ? nil
            : calon.first {
                sampingan($0.sebelum) && berlabel($0.sebelum, "biaya|admin|fee")
                    && !berlabel($0.sebelum, "(?<!belum |tidak |not )(termasuk|include[ds]?|including)(?=[^,;+]*$)")
                    // "Biaya layanan Rp2.000 sudah termasuk."
                    && !$0.sesudah.memuat(#"^[\s,(]*"# + Pembaca.sudahDihitung)
                    && !$0.sesudah.memuat(#"^\s*\(\s*(sudah |udah )?termasuk\s*\)"#)
            }?.nilai ?? nil
        // "ditambah biaya admin Rp2.500, total pembayaran Rp52.500": totalnya sudah memuat biaya itu.
        if let b = biaya, let n = nominal, !dibayar.isEmpty, calon.contains(where: { $0.nilai == n - b }) {
            nominal = n - b
        }
        // Biaya disebut di samping "total pembayaran" tanpa keterangan termasuk: bisa di luar totalnya.
        let ragu = adaTotal
            && calon.contains {
                sampingan($0.sebelum) && berlabel($0.sebelum, "biaya|admin|fee")
                    && !$0.sebelum.memuat(#"\b(termasuk(?!\s*(ppn|pajak))|include[ds]?|including)\b[^.!?\n]{0,30}$"#)
                    && !$0.sesudah.memuat(#"^[\s,(]*("# + Pembaca.sudahDihitung + #"|termasuk\s*\))"#)
            }
        return (nominal, biaya, ragu)
    }

    static func nominal(_ teks: String) -> Int? { angka(teks).nominal }

    // MARK: Penyaring

    private static let transaksiTegas =
        #"\b(transfer|pembayaran|bayar|transaksi|pembelian|top ?up|isi saldo|penarikan( uang)?( tunai)?|tarik tunai|setor(an)? tunai|autodebet|refund|payment|purchase)\b[^.!?\n]{0,60}\b(berhasil|sukses|success(ful)?|dibeli)\b|\b(berhasil|sukses)\b[^.!?\n]{0,12}\b(transfer|bayar|kirim uang)\b"#
    private static let transaksiSelesai =
        transaksiTegas
        + #"|\b(udah|sudah|telah|berhasil) (dikirim|terkirim|diterima|dibayar|dibayarkan|masuk)\b|\bmenerima (transfer|dana|uang)\b"#
    /// Tanda bahwa pemilik sendiri yang sudah memindahkan uang.
    static let sudahJalan =
        transaksiSelesai
        + #"|\b(kamu|anda) (baru saja |udah |sudah )?(bayar|membayar|transfer|mentransfer|kirim|menggunakan)\b|\b(didebet|didebit|dikembalikan|trx)\b|\b(udah|sudah|telah) (masuk|mendarat)\b|\bdibayar\b"#
    private static let polaRefund =
        #"\brefund\b|\bpengembalian dana\b|\bdikembali(kan|in)\b|\bdana (telah |sudah |udah )?kembali\b|\breversal\b|\bdibatalkan\b[^\n]{0,80}\bkembali\b|\bretur\b[^\n]{0,80}\b(balik|kembali)\b|\bbalik ke\b[^\n]{0,30}\b(kamu|anda)\b|\bkami (sudah |telah )?kembalikan\b"#

    private static let kredit =
        #"(kartu kredit|credit card|KK|((gopay|spay|shopee|traveloka|home) ?)?(pay ?)?later|kredivo|akulaku)"#
    private static let polaKredit = #"\b"# + kredit + #"\b"#
    private static let pakaiKredit =
        #"\b(pakai|menggunakan|dengan|via|lewat|transaksi|belanja|limit)\b[^.\n]{0,20}"# + polaKredit
        + #"|"# + polaKredit + #"[^\n]{0,40}\b(di|at) \p{L}"#
    /// Tagihan kredit dibayar dari rekening atau saldo, sehingga Saldo Pocket berkurang.
    private static let bayarTagihan =
        #"\b(pembayaran|bayar|membayar|dibayar|pelunasan)( tagihan)? "# + kredit
        + #"\b(?=[^\n]*\b(dari|pakai|menggunakan) (rekening|saldo)\b)"#

    private static let valas = #"\b(USD|SGD|EUR|JPY|MYR|AUD|CNY|THB|GBP|SAR) ?\d"#

    /// Ada nominal dan tanda transaksi tegas di kalimat yang bukan ekor promo, peringatan, atau ringkasan.
    /// Pesan seperti ini tidak boleh dibuang hanya karena kata penyaring: pemilik tidak akan pernah tahu.
    private static func mantap(_ kalimat: String) -> Bool {
        // Nominalnya pun harus ada di luar ekor itu.
        let inti = kalimat.components(separatedBy: CharacterSet(charactersIn: ".!?,\n")).filter {
            !$0.memuat(
                #"\b(dapatkan|dapetin|promo|diskon|voucher|kupon|gratis|hadiah|buruan|hingga|investasi|yuk|ayo|ajak|bisa|nikmati|sekarang|tiap hari|per orang|mulai|(minggu|bulan|tahun) ini|target|konfirmasi untuk|pesanan|paket(?! data| internet)|kurir|resi|kiriman kamu|jangan|akan|setelah|agar|supaya|jika|kalau|apabila)\b"#)
        }.joined(separator: "\n")
        return (inti.contains("¤") || inti.memuat(valas))
            && inti.memuat(
                #"\b(berhasil|sukses|successful|masuk|didebet|didebit|dibayar|charged|debited|credited|diterima|dikirim|terkirim|terpotong|dipotong|berkurang|bertambah|terpakai|kepakai|mendarat|cair)\b"#)
    }

    private enum Saringan { case buang, ragu, lolos }

    /// Ada nominal di kalimat yang menyebut kejadian, bukan ajakan: transaksi yang hilang tidak bisa
    /// diketahui pemilik, sedangkan yang berlebih bisa dihapus.
    private static func adaKejadian(_ kalimat: String) -> Bool {
        kalimat.ganti(#"\b(untuk|buat|bagi|tiap|setiap) \p{L}+"#, "")
            .components(separatedBy: CharacterSet(charactersIn: ".!?\n"))
            .contains {
                ($0.contains("¤") || $0.memuat(valas))
                    && !$0.memuat(
                        #"\b(yuk|ayo|ajak|dapatkan|dapetin|nikmati|hingga|s/d|min|minimal|mulai|klaim|claim|gratis|buruan|hadiah|undian|menang(kan)?|bisa|penawaran|investasi|offer|win|free|sekarang|berhadiah|siap|menanti|cuma|makin|hemat|flash|cashback|(?<!pakai )(?<!dengan )(voucher|kupon)|jangan|akan|jika|kalau|apabila)\b"#)
                    && $0.memuat(
                        #"\b(pembayaran|bayar|dibayar|membayar|pembelian|dibeli|beli|transfer|trf|transaksi|qris|debit|didebet|didebit|autodebet|tarik|penarikan|setor|top ?up|berhasil|sukses|successful|masuk|keluar|diterima|dikirim|terkirim|mengirim|terpotong|dipotong|berkurang|bertambah|terpakai|kepakai|mendarat|cair|terisi|dibayarkan|nransfer|charged|debited|credited|spent|paid|received|sent|payment|purchase)\b"#)
            }
    }

    /// Dibuang hanya yang jelas bukan transaksi. Promo, kabar barang, dan "sedang diproses" yang menyebut
    /// kejadian tetap masuk Perlu dicek sebagai belum pasti.
    private static func saring(_ teks: String) -> Saringan {
        let kalimat = teks.ganti(polaNominal, "¤")
        let tegas = kalimat.memuat(transaksiSelesai)
        let mantap = mantap(kalimat)
        let lunak: Saringan = adaKejadian(kalimat) ? .ragu : .buang
        var kabur = false
        if teks.memuat(#"\bkode aktivasi\b[^.\n]{0,40}(?<![\d.,])\d{4,8}(?![\d.,]*\d)"#) { return .buang }
        // Kata transaksi dan kata selesai: kata ringkasan atau iklan di sekitarnya tidak boleh menghilangkan bukti ini.
        let bukti =
            (kalimat.memuat(transaksiTegas)
                || kalimat.memuat(kataKeluar + #"|\bsetor(an)?\b|\btop ?up\b"#)
                    && kalimat.memuat(
                        #"\b(berhasil|sukses|successful|didebet|didebit|terpotong)\b|\b(sudah|telah|udah) (di)?(potong|bayar)"#))
            && !kalimat.memuat(#"\btotal\b[^.!?\n]{0,20}\b(minggu|bulan|tahun) ini\b"#)
        let membayar = bukti && teks.memuat(#"\b(pembayaran|bayar|dibayar|autodebet|didebet|didebit)\b"#)
        // Persetujuan, rekening koran, batas kartu, pengumuman biaya, dan tawaran pinjaman.
        if teks.memuat(#"\b(menyetujui|setujui) (transaksi|pembayaran|transfer)\b"#) { return .buang }
        if !bukti, teks.memuat(#"\b(e-?statement|rekening koran)\b|\batur (batas|limit)\b|\b(akan|bakal) (naik|berubah)\b|\bsiapkan (uang|dana)\b"#) {
            return .buang
        }
        if !membayar, teks.memuat(#"\bpinjaman\b[^\n]*\b(cair|ajukan)\b"#) { return .buang }
        // Pesan yang benar-benar mengirim kode.
        if teks.memuat(#"\b(otp|kode (verifikasi|rahasia|keamanan|akses|pembayaran)|verification code|security code)\b"#),
            teks.memuat(#"\b(otp|kode|code)\b[^.\n]{0,40}(?<![\d.,])\d{4,8}(?![\d.,]*\d)"#)
        {
            return .buang
        }
        if teks.memuat(#"\b(gunakan|masukkan|input|enter) (pin|kode|otp)\s+\d{4,8}\b"#) { return .buang }
        // OTP, PIN, dan kode. Peringatan "jangan bagikan OTP" di ujung bukti transaksi tidak ikut membuang.
        let tanpaPeringatan = teks.ganti(#"\bjangan\b[^.!?\n]*"#, "")
        if !mantap,
            tanpaPeringatan.memuat(#"\b(otp|kode (verifikasi|rahasia|keamanan|akses|pembayaran)|verification code|security code)\b"#)
                || teks.memuat(#"\b(masukkan|input|enter) (pin|kode|otp)\b|\b(kode|token)\s+\d{4,8}\b"#)
                || teks.memuat(#"\bjangan (bagikan|beritahu|kasih tahu|berikan)\b[^\n]{0,30}(?<![\d.,])\d{4,8}(?![\d.,]*\d)"#)
        {
            return .buang
        }
        // Kode sekali pakai berbahasa Inggris. Peringatan "never share your passcode" di bukti bayar tidak ikut.
        let tanpaLarangan = kalimat.ganti(#"\b(never|don't|do not|jangan)\b[^.!?\n]*"#, "")
        if tanpaLarangan.memuat(#"\b(your code|passcode|one[- ]time (password|pin|code|passcode))\b"#),
            tanpaLarangan.memuat(#"(?<![\d.,])(\d{4,8}|\d{3} \d{3})(?![\d.,]*\d)"#)
        {
            return .buang
        }
        // Kode lain dan permintaan persetujuan. "Kode transaksi" atau "Konfirmasi pembayaran" bisa juga ada di bukti
        // selesai, jadi hanya dibuang bila kalimatnya tidak menyatakan selesai.
        if !tegas, !kalimat.memuat(#"\b(berhasil|sukses|successful)\b"#),
            tanpaLarangan.memuat(
                #"\b(use code|your (pin|code)|tac|kode (otorisasi|anda)|kode transaksi(?=[^.!?\n]{0,20}\buntuk\b))\b[^\d\n]{0,15}(?<![\d.,])\d{4,8}(?![\d.,]*\d)"#)
                || teks.memuat(
                    #"(^|[\n.!?] *|\b(please|tap to|silakan|mohon) )(approve|authorize|verify|confirm|konfirmasi|setujui)\b[^.!?\n]{0,20}\b(payment|transaction|pembayaran|transaksi|transfer)\b"#)
                || teks.memuat(#"\bperlu (di)?konfirmasi(kan)?\b|\bapakah (anda|kamu) (melakukan|mengenali)\b"#)
        {
            return .buang
        }
        // Pengingat, ringkasan, dan target menabung.
        if teks.memuat(#"\bjangan lupa\b|\bbesok ada\b"#), !tegas, !mantap { return .buang }
        if teks.memuat(
            #"\b(pengeluaran|pemasukan)(mu| kamu)?\b[^\n]{0,20}\b(minggu|bulan|tahun) ini\b|\btarget\b[^\n]{0,30}\b(tercapai|terkumpul)\b|\bkantong\b[^\n]{0,30}\b(sudah|udah) (rp|idr)"#), !mantap, !bukti
        {
            return .buang
        }
        // Gagal, tertunda, atau belum terjadi.
        // "Jika gagal, hubungi kami" bukan kabar gagal.
        let tanpaSyarat = teks.ganti(#"\b(jika|kalau|apabila|bila)\b[^.!?\n]*"#, "")
            // Poin atau voucher yang hangus bukan pembayaran yang gagal.
            .ganti(#"\b(poin|voucher|kupon|koin)\b[^.!?\n]*\b(kedaluwarsa|kadaluarsa|expired)\b"#, "")
            .ganti(#"\bgagal (di)?(kirim|antar)(?=[^\n]*\bkembalikan\b)"#, "")
        if tanpaSyarat.memuat(
            #"\b(gagal|ditolak|failed|declined|kedaluwarsa|kadaluarsa|expired|tertunda|terjadwal|lewat batas waktu)\b|\b(tidak|belum|nggak|ngga|gak|ga|tak) (ber?hasil|sukses)\b|\bbelum (di)?bayar\b"#)
        {
            return .buang
        }
        if teks.memuat(#"\b(dibatalkan|cancell?ed)\b"#), !teks.memuat(polaRefund) { return .buang }
        if teks.memuat(
            #"\bakan (di)?(lakukan|kirim|debet|terima|potong)|\bsegera\b[^.\n]{0,30}\b(bayar|pembayaran)\b|\bbayar sebelum\b|\bsaatnya bayar\b|\bsiapkan pembayaran\b|\bdijadwalkan\b|\bsetujui (transaksi|pembayaran|transfer)\b|\bminta dibayar\b|\bselesaikan (sebelum|pembayaran|transaksi)\b"#)
        {
            return .buang
        }
        if teks.memuat(#"\bbayar sekarang\b|\bdiperpanjang\b|\bsudah terbit\b"#), !mantap { return .buang }
        // Kata ini sering menyertai pembayaran yang sudah beres ("pesanan sedang diproses").
        if teks.memuat(#"\b(menunggu|jatuh tempo|due|pending)\b"#), !tegas, !mantap { return .buang }
        if teks.memuat(#"\b(diproses|processing|berhadiah)\b"#), !tegas, !mantap { kabur = true }
        // Permintaan uang, tagihan masuk, dan ajakan patungan belum memindahkan uang.
        if teks.memuat(
            #"\b(menerima|terima) (tagihan|permintaan)\b|\bpermintaan (uang|dana|pembayaran|bayar|transfer)\b|\b(me)?minta\b|\btagihan (baru|dari)\b|\brequest(ed|s)?\b"#),
            !teks.memuat(#"\b(berhasil|sukses|successful|dibayar)\b"#), !teks.memuat(dibayarKeKamu)
        {
            return .buang
        }
        if teks.memuat(#"\b(patungan|split bill)\b"#), !mantap, !teks.memuat(dibayarKeKamu) { return .buang }
        // Belanja memakai kredit dan pencairan pinjaman di luar lingkup. Membayar tagihannya tetap dicatat.
        if !membayar, teks.memuat(#"\b(pinjaman (online|tunai)|pencairan pinjaman)\b"#) { return .buang }
        if teks.memuat(polaKredit), !teks.memuat(bayarTagihan), teks.memuat(pakaiKredit) || !mantap { return .buang }
        // Promo. Yang kuat selalu ditolak, yang lemah kalah oleh tanda transaksi sudah jalan.
        if teks.memuat(
            #"\b(bisa (hemat|dapat|menerima|terima)|cek sekarang|pakai sekarang|ajak teman|menang(kan)?|mulai dari|mulai (?=rp)|per orang|tiap hari|terima koin|undian|klaim|claim|flash sale|sekarang dapat)\b|\bsekarang!|\bcuma (rp|idr)"#), !mantap
        {
            kabur = true
        }
        if teks.memuat(
            #"\b(promo|diskon|cashback|voucher|kupon|gratis|dapatkan|dapetin|hadiah|buruan|penawaran|hingga|s/d|min\.|minimal|investasi|discount|reward|free|win|offer|off|yuk|ayo|lho|loh|nganggur|bisa jadi)\b"#),
            !kalimat.memuat(sudahJalan), !mantap
        {
            kabur = true
        }
        // Info, bukan transaksi.
        if teks.memuat(#"\b(bulan ini|dari target|konfirmasi untuk)\b|\blimit\b[^\n]*\b(diubah|menjadi)\b"#), !mantap, !bukti { return .buang }
        // Kabar pengiriman barang dari Shopee atau Gojek juga memakai kata "dikirim" dan "diterima".
        if !mantap && teks.memuat(#"\b(pesanan|paket|kurir|resi|kiriman kamu)\b"#)
            && !teks.memuat(
                #"\b(pembayaran|bayar|dibayar|dibayarkan|pembelian|dibeli|transfer|berkurang|autodebet|paid)\b|"# + polaRefund)
        {
            return .buang
        }
        return !kabur ? .lolos : lunak == .buang && hadiahDiterima(teks) ? .ragu : lunak
    }

    /// Hadiah atau cashback yang dinyatakan sudah diterima, tanpa ajakan atau syarat: pemilik yang memutuskan.
    private static func hadiahDiterima(_ teks: String) -> Bool {
        teks.memuat(#"\b(hadiah|cashback)\b"#) && teks.memuat(#"\b(menerima|diterima|dikreditkan|masuk)\b"#)
            && !teks.memuat(
                #"\b(dapatkan|dapetin|klaim|claim|hingga|s/d|bisa|akan|jika|kalau|apabila|agar|supaya|setelah|undian|menang(kan)?|voucher|kupon|koin|min|minimal|mulai|yuk|ayo|ajak|sekarang|menanti|nikmati|buruan|gratis|promo)\b"#)
            && angka(teks).nominal != nil
    }

    // MARK: Arah dan nama

    private static let kataMasuk =
        #"\b(menerima|terima|diterima|masuk|dikreditkan|ditambahkan|kiriman|transfer dari|mengirim(kan)?|bertambah|received|credited|pemasukan|mendarat|bunga)\b"#
    private static let kataKeluar =
        #"\b(dikirim|terkirim|kirim|transfer|trf|pembayaran|bayar|dibayar|membayar|belanja|pembelian|transaksi|didebet|didebit|debit|autodebet|berkurang|terpotong|dipotong|beli|dibeli|paid|sent|payment|purchase|debited|trx|pengeluaran|menggunakan|mentransfer)\b"#

    private static let dibayarKeKamu = #"\b(bayar|membayar)\b[^.\n]{0,30}\b(ke|kepada) (kamu|anda)\b"#

    /// "Bisa langsung dipakai" bukan tanda uang sudah dipakai.
    private static let terpakai = #"(?<!bisa )(?<!langsung )\b(terpakai|kepakai|dipakai|digunakan)\b"#

    private static let tandaKirim =
        #"\b(transfer|trf|kirim\p{L}*|mengirim\p{L}*|tujuan|penerima)\b|\bdari (rek|rekening|kantong|saldo|kamu|anda)\b"#

    /// `true` masuk, `false` keluar, `nil` tidak jelas. Salah arah jauh lebih buruk daripada bertanya, jadi
    /// pasti hanya bila tandanya kuat dan tidak ada tanda lawan.
    /// Bank tujuan sesudah "di", "to your", atau "ke rekening": nama terpanjang dulu, "Bank" di depannya dilewati.
    private static let namaTujuanSendiri: String = {
        let dikenal = (AplikasiDidukung.semua + AplikasiDidukung.sebutanBank.values.flatMap { $0 })
            .sorted { $0.count > $1.count }.map(NSRegularExpression.escapedPattern).joined(separator: "|")
        return #"(?:\b(?:di|to your) |\bke rekening )(?!(?:kamu|anda|account|mu)\b)(?:(?:pt|bank) )*?("#
            + dikenal + #"|(?!(?:pt|bank)\b)\p{L}+)\b"#
    }()

    private static let keRekening =
        #"\bke (rekening|rek\.?)( ?mu|( \p{L}+)? (kamu|anda))\b|\bto your( \p{L}+)? account\b"#

    /// Penerima lain sesudah "ke": "masuk" atau "rekening Anda" di belakangnya bisa bagian dari namanya.
    private static func adaPenerimaLain(_ teks: String) -> Bool {
        teks.memuat(
            #"\b(ke|kepada|to) (?!¤|rekening|rek\b|your\b|kamu|anda|saldo|akun|kantong|kantung|pocket|saku)\p{L}"#)
    }

    /// Pengirim bernama app ini atau Pocket yang tersambung kepadanya adalah pemilik sendiri.
    private static func dariPemilik(_ teks: String, app: String, sendiri: [String]) -> Bool {
        // Kata umum di nama app ("D-Bank PRO", "BCA mobile") bukan sebutannya.
        let kataApp = Set(NamaTeks.kata(app)).subtracting(["bank", "mobile", "pro", "me", "by", "d"])
        let nama = AplikasiDidukung.cocokkan(app) ?? app
        // GoPay dibuka juga dari Gojek, ShopeePay dari Shopee.
        let induk = ["Gojek": ["GoPay"], "Shopee": ["ShopeePay"]][nama] ?? []
        let milik = ([nama] + (AplikasiDidukung.sebutanBank[nama] ?? []) + induk + sendiri)
            .map(AplikasiDidukung.inti).filter { !$0.isEmpty }
        let sesudahDari = teks.semua(#"\b(?:dari|from) ([^\n]{1,60})"#).contains { cocok in
            let kata = AplikasiDidukung.inti(cocok.grup[0] ?? "")
            return kata.first.map(kataApp.contains) == true || milik.contains { kata.starts(with: $0) }
        }
        // "Jago mengirim …": di awal kalimat namanya harus persis, supaya "Dana masuk, transfer …" tidak ikut.
        return sesudahDari
            || teks.semua(
                #"(?:^|\n|[.!?] )((?:[\p{L}'-]+ ){1,4}?)(?:telah |sudah |udah )?(?:mengirim\p{L}*|mentransfer|kirim|transfer)\b"#
            ).contains { cocok in
                let kata = AplikasiDidukung.inti(cocok.grup[0] ?? "")
                return milik.contains(kata) || kata.count == 1 && kataApp.contains(kata[0])
            }
    }

    private static func arah(_ teks: String, app: String, sendiri: [String], isiSaldo: Bool, refund: Bool) -> Bool? {
        // Dari pemilik sendiri ke rekeningnya: arahnya ditentukan `Pencatat`, bukan "mengirim ke kamu".
        if !isiSaldo, !refund, teks.memuat(keRekening), !adaPenerimaLain(teks), dariPemilik(teks, app: app, sendiri: sendiri) {
            return nil
        }
        // "Berhasil kirim … ke rekening kamu" tanpa pengirim: bisa pemilik sendiri yang mengirim, jadi ditanya.
        if teks.memuat(#"\bke (rekening|rek\.?)( \p{L}+){0,2} ?(kamu|anda|mu)\b"#),
            teks.memuat(#"(?:^|\n|[.!?] )(?:(?:berhasil|sukses|telah|sudah) )*(kirim(kan)?|mengirim(kan)?|mentransfer|ngirim|nransfer)\b"#),
            !teks.memuat(#"\b(dari|from|menerima|terima|diterima|masuk)\b"#)
        {
            return nil
        }
        // "Kamu mengirim … bayar kos Anda": pelakunya pemilik, jadi bukan kiriman untuknya.
        let pemilikMengirim = teks.memuat(
            #"\b(kamu|anda) (baru saja |telah |sudah |udah |berhasil )?(mengirim(kan)?|mentransfer|nransfer|ngirim|kirim(kan)?)\b"#)
        if !pemilikMengirim,
            teks.memuat(#"\b(mengirim(kan)?|mentransfer|nransfer|ngirim|kirim(kan)?)\b[^\n]{0,60}\b(ke|kepada|untuk)\b[^\n]{0,30}\b(kamu|anda)\b|\bsent you\b|"# + dibayarKeKamu)
        {
            return true
        }
        // "Sudah kami terima" diucapkan penerima uang, bukan pemilik.
        if teks.memuat(#"\b(sudah|telah|udah) kami terima\b|\bkami (sudah |telah |udah )?terima\b"#) { return false }
        if teks.memuat(#"\b(kamu|anda) (dapat|dapet|nerima) ¤[^.\n]{0,20}\bdari\b|\bsaldo\b[^.\n]{0,30}\bterisi\b"#) { return true }
        // Tanda + atau − yang menempel di nominal sudah tegas.
        if teks.memuat(#"(?<![^\s(:])\+ ?¤"#) { return true }
        if teks.memuat(#"(?<![^\s(:])[-−]¤"#) { return false }
        // Uang kembali: hanya jelas bila tertulis refund atau dikembalikan, dan bukan kita yang mengembalikan.
        if refund {
            return teks.memuat(#"\b(ke|kepada) (pembeli|pelanggan|customer)\b|\b(kamu|anda) (telah |sudah |udah )?(me(ng)?)?(refund|kembalikan)"#)
                ? nil : true
        }
        if teks.memuat(#"\b(kembali|batal|pembatalan|dibatalkan|koreksi|void|reversal)\b"#) { return nil }
        let tandaMasuk = #"\b(menerima|terima|diterima|masuk|received|credited|dikredit(kan)?|cair|dicairkan|pemasukan|mendarat|incoming|bunga|nambah|bertambah|ditambahkan|kiriman|sampai|nyampe|nyampai)\b"#
        let dariRekening = #"\b(dari (rek\.?|rekening)|from( account| acc\.?)?) ?¤"#
        // Sumbernya rekening pemilik: uang keluar, ke mana pun tujuannya.
        if teks.memuat(#"\bdari (rekening|rek\.?)( ?mu|( \p{L}+)? (kamu|anda))\b|\bfrom your( \p{L}+)? account\b"#),
            !teks.memuat(tandaMasuk)
        {
            return false
        }
        let penerimaLain = adaPenerimaLain(teks)
        // Tujuannya rekening pemilik: ada pengirim lain berarti uang masuk, tanpa pengirim tidak pernah pasti keluar.
        if !isiSaldo, teks.memuat(keRekening),
            !teks.memuat(#"\b(kamu|anda|you) (\p{Ll}+ )?(mentransfer|transfer|mengirim\p{L}*|kirim|transferred|sent)\b"#),
            !teks.memuat(#"\b(pembayaran|bayar|dibayar|membayar|belanja|pembelian|qris|autodebet|didebet|didebit|debited|charged|terpotong|dipotong|berkurang|paid|payment|purchase|tarik|penarikan)\b"#)
        {
            if penerimaLain || dariPemilik(teks, app: app, sendiri: sendiri) { return nil }
            let nama = #"(?-i:\p{Lu})[\p{L}'.]*"#
            let bukanNama = #"(?!(?:rekening|rek|saldo|kantong|kantung|pocket|saku|kamu|anda|mu|you|your|berhasil|sukses|telah|sudah|udah|transfer|kami|we)\b)"#
            if teks.memuat(dariRekening)
                || teks.memuat(#"\b(dari|from) "# + bukanNama + nama)
                || teks.memuat(
                    #"(?:^|\n|[.!?] )"# + bukanNama + nama + "(?: " + nama + ")*"
                        + #" (?:telah |sudah |udah |has |just )?(mentransfer|mengirim\p{L}*|transferred|sent)\b"#)
            {
                return true
            }
            if !teks.memuat(tandaMasuk) { return nil }
        }
        // "Transfer dari rek. **** berhasil" saja: bisa dikirim, bisa diterima.
        let selesai = #"(berhasil|sukses|successful)"#
        let sela = #"(?:[ -]¤| sebesar| senilai| telah| sudah)*"#
        // Tujuan, pembayaran, atau tanda masuk adalah petunjuk lain.
        let petunjuk =
            #"\b(ke|kepada|to|pembayaran|bayar|dibayar|membayar|belanja|pembelian|membeli|beli|qris|didebet|didebit|debit|autodebet|berkurang|terpotong|dipotong|kirim|dikirim|terkirim|keluar|menerima|terima|diterima|masuk|received|credited|debited|paid|sent)\b"#
        if teks.memuat(#"\b(transfer|trf|transaksi)\b"#), !teks.memuat(petunjuk),
            teks.memuat(dariRekening + sela + " " + selesai + #"\b"#)
                || teks.memuat(#"\b"# + selesai + sela + " " + dariRekening + #"(?:[ -]¤)*\s*(?:\.|\n|$)"#)
        {
            return nil
        }
        // Bank menyebut rekening pemilik yang disamarkan, tanpa "kamu". Hanya susunan persis ini, dari app bank, tanpa
        // tanda uang keluar; "masuk ke rekening" orang lain sesudah transfer tetap ditanya.
        if teks.memuat(#"\bmasuk ke (rekening|rek\.?) ¤"#) {
            let jelas = teks.memuat(#"(^|\n|[.!?] )dana (sebesar )?¤ masuk ke (rekening|rek\.?) ¤"#)
            return jelas && AplikasiDidukung.bank(app) && !teks.memuat(tandaKirim) ? true : nil
        }
        if teks.memuat(#"\bmasuk ke (rekening|rek|saldo|akun|"# + bank + #")(\s+\p{L}+)?\s*(kamu|anda|mu)\b"#) { return true }
        if teks.memuat(#"\b(kamu|anda) (baru saja |telah |sudah |udah )?(mengirim(kan)?|mentransfer|transfer|kirim|membayar|bayar|membeli|beli)\b"#) {
            return false
        }
        if teks.memuat(#"\b(didebet|didebit|debited)\b"#), !teks.memuat(#"\b(menerima|diterima|masuk|dikredit(kan)?)\b"#) {
            return false
        }
        // "Pembayaran diterima" tetap uang keluar.
        // Dana yang cair selalu menuju pemilik.
        if teks.memuat(#"\b(cair|dicairkan)\b"#), !teks.memuat(#"\b(bayar|dibayar|pembayaran|didebet|didebit)\b"#) {
            return true
        }
        // Tanpa keterangan siapa yang membayar, bisa juga uang masuk ke penjual.
        let diterima = #"\b(pembayaran|bayar(an)?)\b[^.!?\n]{0,30}\bditerima\b"#
        if teks.memuat(diterima),
            !teks.memuat(#"\b(ke|kepada|tagihan|kamu|anda)\b|\bpembayaranmu\b"#) || teks.memuat(#"\bditerima dari\b"#)
        {
            return nil
        }
        let teks = teks.ganti(diterima, "pembayaran")
        if isiSaldo {
            if teks.memuat(#"\bjadi saldo\b"#) { return true }
            let masuk = teks.memuat(#"\bdari\b(?! (rekening|saldo|kantong))|\b(ditambahkan|bertambah|nambah|masuk|diterima)\b"#)
            let keluar = teks.memuat(
                #"\b(didebet|didebit|berkurang|terpotong|dipotong)\b|\bdari (rekening|saldo|kantong)\b|\btop ?up( saldo)? (gopay|ovo|dana|shopeepay|linkaja|astrapay|e[- ]?wallet|dompet (digital|elektronik))\b"#)
            return masuk == keluar ? nil : masuk
        }
        let adaTujuan = teks.memuat(#"\b(ke|kepada|to)\b"#)
        // Sumbernya kantong pemilik dan tanpa tujuan: "transfer … dari" itu uang keluar. Rekening tersamar bisa
        // milik pengirim, jadi tidak pernah dihitung.
        let dariSendiri = !adaTujuan && teks.memuat(#"\bdari (kantong|kantung|pocket|saku)\b"#)
        let masuk =
            teks.memuat(#"\b(menerima|terima|received|credited|dikredit(kan)?|masuk|pemasukan|mendarat|bunga|incoming|nambah|bertambah|ditambahkan|kiriman)\b|\bditerima dari\b|\b(sudah|udah) (sampai|nyampe|nyampai)\b|\bmengirim(kan)?\b"#)
            || (teks.memuat(#"\b(transfer|uang|dana)\b[^.!?\n]{0,24}\bdari\b"#) && !adaTujuan && !dariSendiri)
        // Tanda keluar yang kuat: uang jelas meninggalkan pemilik.
        let pastiKeluar = teks.memuat(
            #"\b(pembayaran|bayar|dibayar|membayar|belanja|pembelian|membeli|qris|didebet|didebit|debit|autodebet|berkurang|terpotong|dipotong|beli|dibeli|paid|payment|purchase|debited|charged|pengeluaran|penarikan|terdebet|kedebet|kepotong|biaya (admin|administrasi))\b|"# + terpakai + #"|\bditransfer (ke|kepada)\b(?! (rekening |saldo )?(kamu|anda))|\bdari (kantong|rekening|saldo)\b"#)
        let keluar = pastiKeluar || dariSendiri && !masuk || teks.memuat(
            #"\b(dikirim|terkirim|sent|menggunakan|keluar)\b|\b(kirim|transfer|trf|mentransfer)\b[^\n]{0,80}\b(ke|to)\b|¤[^.!?\n]{0,16}\b(ke|to)\b"#)
        // Kantong hanya milik pemilik.
        if masuk, !pastiKeluar, !penerimaLain, teks.memuat(#"\bmasuk ke (kantong|kantung|pocket|saku)\b"#) { return true }
        // "Transfer ke rekening Anda" tidak membantah tanda masuk yang tegas.
        if masuk, !pastiKeluar, teks.memuat(#"\b(menerima|kamu terima|received|credited|dikredit(kan)?|incoming|pemasukan|(dana|uang|transfer|udah|sudah) masuk|mendarat|diterima dari)\b"#) {
            return true
        }
        // Tujuannya pemilik sendiri, tetapi tidak ada tanda masuk yang tegas.
        if keluar, !masuk, teks.memuat(#"\bke (rekening|rek|saldo|akun)( \p{L}+)? (kamu|anda)\b"#) { return nil }
        return masuk == keluar ? nil : masuk
    }

    /// Nama atau singkatan bulan yang utuh, supaya "Desa" bukan Desember. Dipakai juga oleh PembacaGambar.
    static let namaBulan =
        #"(jan(uar[iy])?|feb(ruar[iy])?|pebruari|mar(et|ch)?|apr(il)?|mei|may|jun[ie]?|jul[iy]?|agu(stus)?|agt|aug(ust)?|sep(t|tember)?|okt(ober)?|oct(ober)?|nov(ember)?|nopember|des(ember)?|dec(ember)?)"#

    private static let kataWaktu =
        #"(?<!\p{L})(tanggal|tgl|hari|bulan|periode|tahun|minggu|jam|pukul|pkl|senin|selasa|rabu|kamis|jum'?at|sabtu|ahad|monday|tuesday|wednesday|thursday|friday|saturday|sunday|ini|lalu|kemarin|besok|am|pm|wib|wita|wit|"#
        + namaBulan + #")(?!\p{L})"#

    /// Seluruhnya keterangan waktu: sesudah kata waktunya dibuang tidak ada huruf tersisa (QA No 230).
    /// `orang`: sesudah kata penunjuk orang, satu nama bulan tanpa angka adalah nama ("ke Mei").
    static func hanyaWaktu(_ teks: String, orang: Bool = false) -> Bool {
        if orang, teks.memuat(#"^\W*"# + namaBulan + #"\W*$"#) { return false }
        return !teks.ganti(kataWaktu, "").memuat(#"\p{L}"#)
    }

    private static let akhirNama =
        #"(?=\s*(?:¤|\n|$|[,!?(;]|(?<!\b\p{L})\.(?:\s|$)|:|\s-\s)|\s+\d{1,2}(?:[/-]\d{1,2}|\s+"# + namaBulan + #")\b|\s+(?:sebesar|senilai|sejumlah|seharga|pada|tgl|tanggal|jam|pukul|berhasil|sukses|telah|sudah|udah|mengirim(?:kan)?|mentransfer|nransfer|ngirim|disetujui|kirim|bayar|membayar|mendarat|masuk|sent|on|at|using|from|to|successful|via|dengan|menggunakan|pakai|melalui|lewat|dari|ke|di|untuk|yang|no|ref|was|is|has|a/n|a\.n\.?|an\.)\b)"#

    private static func nama(_ teks: String, masuk: Bool, isiSaldo: Bool) -> String? {
        // "ke BCA - NAMA" dan "ke BCA 0000123456 NAMA": banknya dibuang bersama awalan nama di `bersihkan`.
        // Nomor rekening sudah jadi "¤".
        let teks = teks.ganti(#"\b("# + bank + #")(?:\s+-|\s*¤)+\s+(?=\p{L})"#, "$1 ")
        let depan =
            isiSaldo && !masuk
            ? [#"\btop ?up(?: saldo)?\s+"#, #"\bisi saldo\s+"#, #"\bisi\s+(?=(?:gopay|ovo|dana|shopeepay|linkaja|astrapay)\b)"#, #"\bke\s+"#]
            : masuk
                ? [#"\ba\.?/?n\.?\s+"#, #"\bpengirim\s*:\s*"#, #"\bdari\s+"#, #"\bfrom\s+"#, #"¤\s*[·•|]\s*"#]
                : [#"\bqris\s*\n"#, #"\bpenerima\s*:\s*"#, #"\btujuan\s*:\s*"#, #"¤\s*[·•|]\s*"#, #"\ba\.?/?n\.?\s+"#, #"\b(?:ke|kepada|to)\s+(?:¤\s*)?"#, #"\bdi\s+(?!luar (?:biaya|ongkir|ongkos|pajak|admin)\b)"#, #"\bat\s+"#, #"\bpada\s+"#, #"\bbuat\s+"#, #"\b(?:berhasil|sukses)\s*:\s*"#, #"\b(?:pembayaran|bayar|pembelian|untuk)\s+"#]
        // "Andi udah kirim Rp…": pengirim adalah subjek kalimat.
        let subjek = #"^(?=[^\n]{0,40}\b(?:(?:udah|sudah|telah) kirim(?:kan)?|mengirim(?:kan)?|mentransfer|nransfer|ngirim|sent you|(?:bayar|membayar)\b[^.\n]{0,30}\bke (?:kamu|anda))\b)"#
        // Refund menyebut tokonya langsung: "Refund Toko X".
        let pola =
            isiSaldo ? depan
            : masuk ? depan + [subjek, #"\b(?:refund|pengembalian dana)\s+(?:dari\s+)?"#] : depan + [subjek]
        // "Toko X - Rp…" dan "Rp… (Nama)".
        let utuh = [#"(?:^|\n)((?:toko|warung|kedai|resto|cafe|kafe|depot|apotek|salon|laundry|bakery)\b[^\n¤]{0,50}?)\s*[-–]\s*¤"#, #"¤\s*\(([^)¤\n]{2,60})\)"#]
        for awal in utuh {
            for cocok in teks.semua(awal) {
                if let nama = bersihkan(cocok.grup[0]!, simpanBank: isiSaldo) { return nama }
            }
        }
        for awal in pola {
            for cocok in teks.semua(awal + #"([^\s¤].{0,60}?)"# + akhirNama) {
                let orang = awal == subjek || String(teks[cocok.range]).memuat(#"^(ke|kepada|to|dari|from|a\.?/?n|penerima|pengirim|tujuan)\b"#)
                if let nama = bersihkan(cocok.grup[0]!, simpanBank: isiSaldo, orang: orang) { return nama }
            }
        }
        return nil
    }

    static let bank =
        #"bank central asia|bank syariah indonesia|bank dki|bank mega|bank jateng|bank jatim|bank bjb|bank jago|bank mandiri|bank bri|bank bni|bank bca|bca digital|bca|bri|bni|bsi|btn|mandiri|jago|seabank|cimb niaga|cimb|permatabank|permata|danamon|blu|jenius|smbc|btpn|bank neo|neobank|allo bank|superbank|krom|gopay|ovo|dana|shopeepay|linkaja|astrapay"#

    /// Membuang nama bank di depan nama orang, dan menolak kata umum seperti "rekening kamu".
    private static func bersihkan(_ mentah: String, simpanBank: Bool, orang: Bool = false) -> String? {
        var nama = mentah.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        nama = nama.ganti(#"^(rekening|rek|akun|saldo|merchant|toko merchant)\b\.?\s*"#, "")
            .ganti(#"\s+(kamu|anda)$"#, "")
        // "Dana Karangan Store" nama usaha, bukan orang di DANA.
        let usaha = nama.memuat(#"\b(store|shop|salon|toko|warung|cafe|kafe|resto|studio|laundry|mart)$"#)
        if !simpanBank, !usaha {
            let tanpaBank = nama.ganti(#"^(?:"# + bank + #")\b[\s-]*"#, "")
            if !tanpaBank.isEmpty { nama = tanpaBank }
        }
        nama = nama.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        if hanyaWaktu(nama, orang: orang) { return nil }
        if nama.count < 2
            || !usaha && nama.memuat(
                #"^(paket|pulsa|tagihan|cicilan|pesanan|order|you|your|kamu|anda|mu|nya|(teman|total)( (kamu|anda|mu|tagihan|pembayaran|belanja|transaksi))?$|ini|itu|sini|dana|uang|transfer|berhasil|sukses|telah|sudah|udah|sebesar|senilai|sejumlah|seharga|sebanyak|senominal|qris|tunai|aplikasi|app|transaksi|pembayaran|diterima|dibayar|diproses|nominal|tujuan|penerima|pengirim|dompet|kartu|e[- ]?wallet)\b"#)
            // Alamat web bukan nama toko.
            || nama.memuat(#"^https?\b|^www\.|\.(com|co\.id|net|org)(/|$)"#)
        {
            // "DANA" juga nama e-wallet, jadi hanya boleh saat Top up.
            if !(simpanBank && nama.lowercased() == "dana") { return nil }
        }
        guard nama == nama.uppercased(), nama.contains(where: \.isLetter) else { return nama }
        let tetap: Set = ["PT", "CV", "UD", "TBK", "ATM", "SPBU", "PDAM", "OVO", "DANA", "BCA", "BRI", "BNI", "BSI", "BTN", "PLN"]
        return nama.split(separator: " ").map { tetap.contains(String($0)) ? String($0) : $0.capitalized }
            .joined(separator: " ")
    }

    // MARK: Kategori

    private static let petunjuk: [(kategori: String, pola: String)] = [
        ("Admin", #"\bbiaya (admin|layanan)\b"#),
        ("Listrik", #"\b(pln|listrik)\b"#),
        ("Ngopi", #"\b(kopi|coffee|kafe|cafe|kedai|espresso)\b"#),
        ("Makan", #"\b(warung|resto|restoran|rumah makan|bakso|soto|nasi|ayam|sate|mie?|geprek|padang|seafood|dapur|gofood|grabfood|shopeefood|bakery|roti|martabak|catering)\b"#),
        ("Transport", #"\b(goride|gocar|grab|ojek|taksi|taxi|parkir|tol|kereta|kai|krl|mrt|lrt|transjakarta|spbu|bensin|pertamina|bengkel|tiket)\b"#),
        ("Kesehatan", #"\b(apotek|apotik|klinik|rumah sakit|dokter|farma)\b"#),
        ("Hiburan", #"\b(bioskop|cinema|film|musik|game|konser|karaoke|streaming)\b"#),
        ("Belanja", #"\b(toko|store|shop|swalayan|minimarket|supermarket|\w*mart|market|mall|butik)\b"#),
    ]

    static func tebakKategori(_ nama: String?, _ teks: String, _ jenis: JenisTransaksi) -> String? {
        if jenis == .pemasukan { return teks.memuat(#"\b(gaji|salary|payroll)\b"#) ? "Gaji" : nil }
        guard jenis == .pengeluaran else { return nil }
        for sumber in [nama, teks].compactMap({ $0 }) {
            if let cocok = petunjuk.first(where: { sumber.memuat($0.pola) }) { return cocok.kategori }
        }
        return nil
    }

    static func rapikan(_ teks: String) -> String {
        let rapi = teks.ganti(#"[\x{00A0}\x{202F}\x{2009}\t ]+"#, " ")
        // Karakter kontrol dan format tidak terlihat, tetapi bisa membalik tampilan nama.
        return String(String.UnicodeScalarView(rapi.unicodeScalars.filter {
            $0 == "\n" || ($0.properties.generalCategory != .control && $0.properties.generalCategory != .format)
        }))
    }
}

// MARK: Regex

struct Cocok {
    let range: Range<String.Index>
    let grup: [String?]
}

extension String {
    private static func regex(_ pola: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pola, options: [.caseInsensitive, .anchorsMatchLines])
    }

    func memuat(_ pola: String) -> Bool {
        Self.regex(pola).firstMatch(in: self, range: NSRange(startIndex..., in: self)) != nil
    }

    func ganti(_ pola: String, _ pengganti: String) -> String {
        Self.regex(pola).stringByReplacingMatches(
            in: self, range: NSRange(startIndex..., in: self), withTemplate: pengganti)
    }

    func semua(_ pola: String) -> [Cocok] {
        Self.regex(pola).matches(in: self, range: NSRange(startIndex..., in: self)).map { m in
            Cocok(
                range: Range(m.range, in: self)!,
                grup: (1..<max(1, m.numberOfRanges)).map { Range(m.range(at: $0), in: self).map { String(self[$0]) } })
        }
    }
}
