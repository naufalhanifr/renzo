import CryptoKit
import Foundation
import SwiftData

/// Nama toko dari layar: notifikasi bank tidak menyebutnya, halaman hasil transaksinya menyebut.
/// Dari gambar hanya nama yang dipakai; gambar dan teksnya tidak disimpan dan tidak ditulis ke log.
extension Pembaca {
    /// 200 baris, masing-masing 200 skalar: satu `Character` bisa memuat ratusan tanda.
    static func potong(_ baris: [String]) -> [String] {
        baris.prefix(200).map { String(String.UnicodeScalarView($0.unicodeScalars.prefix(200))) }
    }

    /// Label isian lain, tombol, dan judul daftar yang bisa berada di bawah "Penerima" atau "Merchant".
    static let labelNamaLayar =
        #"^\W*(nama penerima|penerima|nama merchant|merchant name|merchant|nama toko|nama usaha|bayar ke|dibayar ke|pembayaran ke|paid to|recipient)\b\s*:?\s*"#
    /// Baris kedua yang berupa label, nama bank, atau kota QRIS ("BEKASI, ID") bukan lanjutan nama.
    static let bukanSambungan = bukanNama + #"|"# + labelNamaLayar + #"|^\W*("# + bank + #")\b|,\s*id$"#

    private static let bukanNama =
        #"^(bank|rekening|no|nomor|tanggal|waktu|jam|sumber|metode|status|nominal|jumlah|total|biaya|keterangan|catatan|detail|pilih|masukkan|cari|lihat)\b|^(baru|terakhir|terdekat|populer|favorit|teman|lanjut|paket|dana|terminal|criteria)$"#

    /// Chat, pesanan, dan formulir juga bisa memuat nominal dan "Penerima": hanya halaman hasil yang namanya dipakai.
    /// `bukti`: baris yang boleh membuktikan selesainya. Baris di balik banner hanya boleh menolak.
    static func halamanHasil(_ baris: [String], bukti: [String]? = nil) -> Bool {
        (bukti ?? baris).contains {
            $0.memuat(#"\b(berhasil|sukses|success|successful|selesai|completed)\b"#) && !$0.memuat(#"\d"#)
                // "Pesanan selesai" dan "Paket berhasil dikirim" bukan bukti bayar.
                && (!$0.memuat(#"\b(pesanan|orderan|paket|kiriman|pengiriman)\b"#)
                    || $0.memuat(#"\b(pembayaran|bayar|transaksi|transfer|payment)\b"#))
        }
            // Pesanan, pengiriman, checkout, dan keranjang. Kata tunggal seperti "pesanan", "alamat", atau "resi"
            // juga ada di halaman hasil ("ID Pesanan", "Lihat Resi"), jadi yang dicari frasanya.
            && !baris.contains {
                $0.memuat(#"\b((rincian|detail) pesanan|pesanan saya|pesanan (sedang )?(diproses|dikemas|dikirim|diantar|dibuat|disiapkan)|lacak (pesanan|paket|kiriman)|(alamat|opsi|jasa) pengiriman|kurir|checkout|keranjang saya|buat pesanan|subtotal produk|format (order|pemesanan)|(ketik|tulis) (pesan|balasan)|type a message)\b|^\W*(alamat( lengkap| kirim)?|pesanan|orderan)\s*:"#)
            }
    }

    /// Halaman hasil yang jelas menyebut uang keluar: pembayaran atau transfer berhasil, tanpa tanda uang masuk.
    /// `baris`: di luar daerah banner.
    static func uangKeluarDiLayar(_ baris: [String]) -> Bool {
        let baris = potong(baris).map(rapikan)
        let teks = baris.joined(separator: "\n")
        return !teks.memuat(
            #"\b((dana|uang|saldo|transfer) masuk|diterima|menerima|received|incoming|refund|cashback|top ?up|isi saldo)\b"#)
            && baris.contains {
                $0.memuat(
                    #"\b(pembayaran|bayar|transfer|kirim uang|payment|purchase)\b.{0,20}\b(berhasil|sukses|success|successful)\b|\b(berhasil|sukses) (dibayar|membayar|ditransfer|mentransfer|dikirim|mengirim)\b"#)
            }
    }

    /// `nil` bila ragu. Banner notifikasi dan popup Renzo yang ikut terfoto menyebut nominal yang sama, jadi
    /// nominalnya harus berdiri sendiri atau berlabel, dan namanya harus berlabel.
    // shortcut: banner notifikasi yang terpotong sehingga nominalnya di baris sendiri bisa meloloskan nama dari
    // halaman lain di belakangnya; perketat sesudah ada bukti dari iPhone.
    // shortcut: halaman hasil yang menulis nama tokonya tanpa label tidak terbaca; tambah polanya setelah ada bukti dari iPhone.
        /// `tertutup`: banyaknya baris teratas yang berada di daerah banner notifikasi.
    public static func namaDariLayar(baris semua: [String], nominal: Int, tertutup: Int = 0) -> String? {
        let bersih = { (b: [String]) in potong(b).map(rapikan).filter { !$0.isEmpty } }
        let (semua, baris) = (bersih(semua), bersih(Array(semua.dropFirst(tertutup))))
        guard
            !semua.joined(separator: "\n").memuat(
                #"\b(gagal|ditolak|failed|declined|tertunda|pending|dibatalkan|belum (ber)?hasil|tidak berhasil)\b"#),
            halamanHasil(semua, bukti: baris),
            baris.contains(where: {
                angkaBaris($0) == nominal
                    && ($0.memuat(#"^\W*((rp|idr)\.?\s?)?[\d.,]+$"#)
                        || $0.memuat(#"^\W*(nominal|jumlah|amount|total|grand total|harga)\b"#))
            })
        else { return nil }
        let label = labelNamaLayar
        let calon = baris.indices.compactMap { i -> String? in
            guard baris[i].memuat(label) else { return nil }
            let sisa = baris[i].ganti(label, "")
            let isi = sisa.isEmpty && i + 1 < baris.count ? baris[i + 1] : sisa
            // "Merchant PAN", "Merchant Location", dan nomor bukan nama.
            guard isi.count <= 40, isi.memuat(#"\p{L}{2}"#), !hanyaWaktu(isi, orang: true), angkaBaris(isi) == nil, !isi.memuat(bukanNama),
                !isi.memuat(#"^(pan|id|no|nomor|location|lokasi|city|kota|category|kategori|type|tipe)\b|\b(rp|idr|berhasil|sukses)\b|\d{6}"#)
            else { return nil }
            return isi == isi.uppercased() ? isi.capitalized : hurufI(isi)
        }
        return Set(calon.map { $0.lowercased() }).count == 1 ? calon.first : nil
    }
}

extension Pencatat {
    public enum NamaLengkap {
        /// Masih di Perlu Dicek: popupnya ditampilkan.
        case menunggu(PerluDicek)
        /// Sudah tercatat: Judulnya sekarang memakai nama toko.
        case tercatat(Transaksi)
        /// Gambar ini sudah dipakai melengkapi nama.
        case sudah
    }

    /// Hasil baca notifikasi yang layarnya perlu dipotret: satu hasil bernominal tanpa nama toko atau penerima,
    /// Pengeluaran atau yang arahnya belum jelas (§4.11 Kapan, No 260). Pemasukan dan yang sudah bernama tidak.
    public static func perluLayar(_ catatan: [HasilCatat], _ context: ModelContext) throws -> PerluDicek? {
        guard catatan.count == 1 else { return nil }
        let p: PerluDicek
        switch catatan[0] {
        case .butuhKartu(let satu), .perluDicek(let satu): p = satu
        }
        guard p.sumber == .notifikasi, p.jenis == .pengeluaran, p.nominal != nil, p.namaTerbaca == nil,
            p.gantikan == nil, try tanpaNama(p, context)
        else { return nil }
        return p
    }

    /// Sesudah layar dibaca: popup hanya untuk Pengeluaran yang arahnya pasti. Selain itu tetap di Perlu Dicek,
    /// dengan kabar "Transaksi Perlu Dicek".
    public static func kartuSesudahLayar(_ p: PerluDicek) -> Bool {
        PopupKonfirmasi.menyala && !p.belumPasti && p.nominal != nil
    }

    /// Jalur otomatis: hanya `p` yang dilengkapi. `false`: tidak diubah.
    @discardableResult
    public static func lengkapiDariLayar(
        _ p: PerluDicek, baris: [String], tertutup: Int = 0, _ context: ModelContext
    ) throws -> Bool {
        guard p.jenis == .pengeluaran, p.namaTerbaca == nil, !NamaDiketik.ada(p.id), let nominal = p.nominal,
            try tanpaNama(p, context),
            // Dua pembayaran berdekatan bernominal sama: layarnya bisa milik yang lain.
            try senilai(nominal, p.tanggal, context).count == 1,
            let nama = Pembaca.namaDariLayar(baris: baris, nominal: nominal, tertutup: tertutup), try !bukanToko(nama, context)
        else { return false }
        // Arah dari layar: hanya halaman hasil yang jelas menyebut uang keluar, di luar daerah banner.
        if p.belumPasti, Pembaca.uangKeluarDiLayar(Array(baris.dropFirst(tertutup))) { p.belumPasti = false }
        try isiNama(nama, p, keOrang: Pembaca.keOrang(baris.joined(separator: "\n")), context)
        return true
    }

    /// Screenshot yang dibagikan atau Back Tap melengkapi catatan dari notifikasi. `nil`: diproses seperti biasa.
    public static func lengkapiDariGambar(
        _ hasil: HasilBaca, baris: [String], _ context: ModelContext
    ) throws -> NamaLengkap? {
        let baris = Pembaca.potong(baris)
        let sidik = SHA256.hash(data: Data(baris.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
        var terpakai = NamaLayarTerpakai.isi
        if let id = terpakai[sidik].flatMap(UUID.init) {
            if let p = try context.fetch(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.id == id })).first {
                return .menunggu(p)
            }
            if try context.fetchCount(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })) > 0 {
                return .sudah
            }
        }
        // Juga untuk nama dari pembaca gambar, bukan hanya `namaDariLayar`.
        guard hasil.jenis == .pengeluaran, let nominal = hasil.nominal, Pembaca.halamanHasil(baris),
            // Tanpa tanggal dan jam yang pasti, gambar lama dianggap baru saja: pembayaran lain bisa tertelan.
            let terbaca = Pembaca.waktu(baris.map(Pembaca.rapikan).joined(separator: "\n"), .renzo), terbaca.pasti,
            let nama = Pembaca.namaDariLayar(baris: baris, nominal: nominal) ?? hasil.namaTerbaca, try !bukanToko(nama, context)
        else { return nil }
        // Pocket-nya disebut gambar, atau salah satu Pocket app yang disebut gambar. App dengan beberapa Pocket
        // tidak pernah menunjuk satu Pocket, dan yang belum dipilih pemilik dicocokkan lewat app-nya.
        let pocket = try pocketDiTeks(baris, context)
        let apps = try appDiTeks(baris, context)
        // Halaman hasil QRIS bisa tidak menyebut bank sama sekali: cukup satu calon di semua Pocket.
        let tanpaSebutan = try pocket == nil && apps.isEmpty && !sebutBank(baris, context)
        let waktu = terbaca.tanggal
        let calon = try senilai(nominal, waktu, context).filter { c in
            if tanpaSebutan { return true }
            if let milik = c.pocket { return milik === pocket || apps.values.contains { $0.contains(milik.id) } }
            return c.menunggu?.namaApp.map { apps[AplikasiDidukung.cocokkan($0) ?? $0] != nil } == true
        }
        let keOrang = Pembaca.keOrang(baris.joined(separator: "\n"))
        // Tepat satu calon dalam 5 menit, dan yang dilengkapi paling jauh 2 menit dari waktu di gambar.
        guard calon.count == 1, let tanggal = calon[0].tanggal, abs(tanggal.timeIntervalSince(waktu)) <= 120
        else { return nil }
        let id: UUID
        let lengkap: NamaLengkap
        if let p = calon[0].menunggu, let sudah = p.namaTerbaca ?? (NamaDiketik.ada(p.id) ? p.judul : nil) {
            // Sudah bernama: kartunya sendiri yang dibuka, isinya tidak diubah. Nama lain atau ragu: Mirip seperti biasa.
            guard namaSama(sudah, nama) else { return nil }
            (id, lengkap) = (p.id, .menunggu(p))
        } else if try !calon[0].tanpaNama || NamaDiketik.ada(calon[0].id) || !judulOtomatis(calon[0].judul, context) {
            return nil
        } else if let p = calon[0].menunggu {
            try isiNama(nama, p, keOrang: keOrang, context)
            (id, lengkap) = (p.id, .menunggu(p))
        } else if let t = calon[0].tercatat, t.bills == nil {
            let lama = jejak(t)
            (t.namaTerbaca, t.judul) = (nama, judulNama(nama, keOrang: keOrang))
            // Jejak ikut diperbarui: ini bukan editan pemilik.
            if t.jejakOtomatis == lama { t.jejakOtomatis = jejak(t) }
            if t.jejakOtomatis == tandaKartu + lama { t.jejakOtomatis = tandaKartu + jejak(t) }
            try context.simpanAtauBatal()
            (id, lengkap) = (t.id, .tercatat(t))
        } else {
            return nil
        }
        // shortcut: 20 gambar terakhir cukup untuk "dibaca dua kali".
        if terpakai.count >= 20 { terpakai = [:] }
        terpakai[sidik] = id.uuidString
        NamaLayarTerpakai.isi = terpakai
        return lengkap
    }

    /// Sama seperti bila nama itu ada di notifikasinya: Judul, kebiasaan Kategori, dan Bills. Nominal, Pocket, Jenis,
    /// dan waktunya tetap.
    private static func isiNama(_ nama: String, _ p: PerluDicek, keOrang: Bool, _ context: ModelContext) throws {
        p.namaTerbaca = nama
        // Arah yang belum jelas: Judulnya nama saja, seperti saat dibaca dari notifikasi.
        p.judul = p.belumPasti ? JudulOtomatis.rapikan(nama) : judulNama(nama, keOrang: keOrang)
        // Kategori yang sudah dipilih pemilik, dan Bills yang dilepasnya, tidak diisi ulang.
        let kosong = p.kategori == nil
        if kosong, let kategori = try kategoriDisarankan(
            nama: nama, jenis: .pengeluaran, tebakan: Pembaca.tebakKategori(nama, "", .pengeluaran), context)
        {
            p.kategori = kategori
        }
        if let app = p.namaApp, !punyaChat(app), AplikasiDidukung.cocokkan(app) != nil {
            p.sidik = Kebiasaan.tandai(p.sidik, masuk: false)
        }
        if kosong { try isiDariBills(p, context) } else { try context.simpanAtauBatal() }
    }

    /// Nama kartu, atau Judul yang diketik pemilik ("Bayar ..." atau "Transfer ke ..."), sama dengan nama di gambar.
    private static func namaSama(_ sudah: String, _ nama: String) -> Bool {
        NamaTeks.sama(sudah, nama) || [false, true].contains { NamaTeks.sama(sudah, judulNama(nama, keOrang: $0)) }
    }

    /// Pindahan ke rekening sendiri: tanpa nama, supaya tetap dipasangkan jadi Transfer.
    private static func bukanToko(_ nama: String, _ context: ModelContext) throws -> Bool {
        let kata = AplikasiDidukung.inti(nama)
        let bank = try AplikasiDidukung.semua + AplikasiDidukung.sebutanBank.values.flatMap { $0 } + Pembaca.bankDisebut
            + context.fetch(FetchDescriptor<Pocket>()).map(\.nama)
        return try Kebiasaan.mungkinSendiri(nama, context) || kata.isEmpty || bank.contains { AplikasiDidukung.inti($0) == kata }
    }

    /// Sama dengan pembaca gambar: kiriman ke orang "Transfer ke", tetap Pengeluaran.
    private static func judulNama(_ nama: String, keOrang: Bool) -> String {
        (keOrang ? "Transfer ke " : "Bayar ") + JudulOtomatis.rapikan(nama)
    }

    /// App tersambung yang disebut gambar, lewat namanya, aliasnya, atau sebutan banknya, ke Pocket-nya.
    private static func appDiTeks(_ baris: [String], _ context: ModelContext) throws -> [String: Set<UUID>] {
        let teks = barisAsal(baris)
        var hasil: [String: Set<UUID>] = [:]
        for sambungan in try context.fetch(FetchDescriptor<AplikasiNotifikasi>()) {
            let sebutan = [sambungan.app] + (AplikasiDidukung.sebutanBank[sambungan.app] ?? [])
                + ["Livin'", "wondr"].filter { AplikasiDidukung.cocokkan($0) == sambungan.app }
            let disebut = sebutan.contains { s in
                let kata = " " + NamaTeks.kata(s).joined(separator: " ") + " "
                return teks.contains { $0.contains(kata) }
            }
            if disebut, let pocket = sambungan.pocket { hasil[sambungan.app, default: []].insert(pocket.id) }
        }
        return hasil
    }

    /// Gambar menyebut bank, app, atau Pocket apa pun, juga yang belum tersambung.
    private static func sebutBank(_ baris: [String], _ context: ModelContext) throws -> Bool {
        // "Sumber Dana" di bukti bayar bukan app DANA.
        let teks = barisAsal(baris).map { $0.replacingOccurrences(of: " sumber dana ", with: " ") }
        let nama =
            AplikasiDidukung.semua + AplikasiDidukung.sebutanBank.values.flatMap { $0 } + Pembaca.bankDisebut
            + ["Livin'", "wondr"]
            + (try context.fetch(FetchDescriptor<Pocket>()).filter { $0.jenis != .tunai }.map(\.nama))
        // Bank dan sumber dana di luar daftar di atas.
        if teks.contains(where: { $0.memuat(#" (bank|btn|bjb|bpd|maybank|ocbc|panin|mega|muamalat|uob|hana|sinarmas|nobu|flip|kredivo|akulaku|atome|spaylater|paylater|kredit|credit|debit|tunai|cash|i saku|isaku|doku|paypal) "#) }) { return true }
        return nama.contains { n in
            let kata = " " + NamaTeks.kata(n).joined(separator: " ") + " "
            return kata.count > 2 && teks.contains { $0.contains(kata) }
        }
    }

    /// Judulnya belum memuat nama: "Bayar" + Kategori, atau kosong pada yang arahnya belum jelas.
    private static func tanpaNama(_ p: PerluDicek, _ context: ModelContext) throws -> Bool {
        p.belumPasti ? p.judul.isEmpty : try judulOtomatis(p.judul, context)
    }

    /// Judul buatan Renzo tanpa nama: "Bayar <Kategori>". Yang lain berarti sudah diisi sesuatu.
    private static func judulOtomatis(_ judul: String, _ context: ModelContext) throws -> Bool {
        guard judul != Pembaca.judulBiaya else { return false }
        return try judul == "Bayar Lainnya"
            || context.fetch(FetchDescriptor<Kategori>()).contains { judul == "Bayar " + $0.namaTampil }
    }

    private struct Senilai {
        var menunggu: PerluDicek?
        var tercatat: Transaksi?
        var id: UUID? { menunggu?.id ?? tercatat?.id }
        var pocket: Pocket? { menunggu?.pocket ?? tercatat?.pocket }
        var tanggal: Date? { menunggu?.tanggal ?? tercatat?.tanggal }
        var judul: String { menunggu?.judul ?? tercatat?.judul ?? "" }
        var tanpaNama: Bool { menunggu?.namaTerbaca == nil && tercatat?.namaTerbaca == nil }
    }

    /// Pengeluaran dari notifikasi dengan nominal itu dalam selang 5 menit, menunggu maupun tercatat.
    private static func senilai(_ nominal: Int, _ tanggal: Date, _ context: ModelContext) throws -> [Senilai] {
        let menunggu = try context.fetch(FetchDescriptor<PerluDicek>()).filter {
            $0.sumber == .notifikasi && $0.jenis == .pengeluaran && $0.nominal == nominal && $0.indukBiaya == nil
                && $0.judul != Pembaca.judulBiaya && abs($0.tanggal.timeIntervalSince(tanggal)) <= selangMirip
        }
        let tercatat = try transaksi(nominal, dekat: tanggal, context).filter {
            $0.sumber == .notifikasi && $0.jenis == .pengeluaran && $0.judul != Pembaca.judulBiaya
        }
        return menunggu.map { Senilai(menunggu: $0) } + tercatat.map { Senilai(tercatat: $0) }
    }
}

/// Id hasil baca (dan Transaksinya) yang namanya diketik pemilik di popup. Tanpa kolom baru di store.
enum NamaDiketik {
    private static let kunci = "namaDiketik"

    /// Diisi hanya oleh tes.
    @TaskLocal static var suite: String?
    private static var simpan: UserDefaults { suite.flatMap { UserDefaults(suiteName: $0) } ?? .standard }

    static func ada(_ id: UUID?) -> Bool {
        id.map { (simpan.stringArray(forKey: kunci) ?? []).contains($0.uuidString) } == true
    }

    // shortcut: 200 nama terakhir; hasil baca yang menunggu lebih lama dari itu bisa ditimpa lagi.
    static func tandai(_ id: UUID) {
        simpan.set(Array(((simpan.stringArray(forKey: kunci) ?? []) + [id.uuidString]).suffix(200)), forKey: kunci)
    }
}

/// Sidik gambar yang sudah melengkapi nama, ke id catatannya.
enum NamaLayarTerpakai {
    private static let kunci = "namaLayarTerpakai"

    /// Diisi hanya oleh tes.
    @TaskLocal static var suite: String?
    private static var simpan: UserDefaults { suite.flatMap { UserDefaults(suiteName: $0) } ?? .standard }

    static var isi: [String: String] {
        get { simpan.dictionary(forKey: kunci) as? [String: String] ?? [:] }
        set { simpan.set(newValue, forKey: kunci) }
    }
}
