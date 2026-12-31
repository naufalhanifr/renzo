import Foundation
import SwiftData

public enum GalatBills: Error, Equatable {
    case namaKosong, nominalKosong, pocketKosong, kategoriKosong, setiapTidakSah
    /// `jumlahBayarTidakSah`: di bawah yang sudah dibayar. `sudahDibayarTidakSah`: saat membuat, harus lebih kecil.
    case jumlahBayarTidakSah, sudahDibayarTidakSah
}

/// Isian form Bills dan Subs.
public struct IsianBills {
    public var jenis: JenisBills
    public var nama: String
    public var nominal: Int
    public var jatuhTempoPertama: Date
    public var ulang: Ulang
    public var setiap: Int
    public var pocket: Pocket?
    public var kategori: Kategori?
    public var pengingat: Bool
    /// Tidak dipakai layar. Kosong: Bills baru `false`, Bills lama tidak berubah.
    public var otomatis: Bool?
    /// `nil`: "Ga Ada".
    public var berakhirSetelah: Int?
    public var sudahDibayarAwal: Int

    public static let setiapMaksimum = 365
    public static let kaliMaksimum = 10_000

    /// `pengingat` kosong berarti bawaan: menyala, kecuali Bills harian.
    public init(
        jenis: JenisBills, nama: String, nominal: Int, jatuhTempoPertama: Date, ulang: Ulang = .bulanan,
        setiap: Int = 1, pocket: Pocket?, kategori: Kategori?, pengingat: Bool? = nil, otomatis: Bool? = nil,
        berakhirSetelah: Int? = nil, sudahDibayarAwal: Int = 0
    ) {
        self.otomatis = otomatis
        self.berakhirSetelah = berakhirSetelah
        self.sudahDibayarAwal = sudahDibayarAwal
        self.jenis = jenis
        self.nama = nama
        self.nominal = nominal
        self.jatuhTempoPertama = jatuhTempoPertama
        self.ulang = ulang
        self.setiap = setiap
        self.pocket = pocket
        self.kategori = kategori
        self.pengingat = pengingat ?? (ulang != .harian)
    }
}

public enum KelolaBills {
    /// `bills` kosong berarti membuat baru. `tempoDiedit` = jatuh tempo yang dibuka di form edit; saat itu
    /// `isian.jatuhTempoPertama` adalah tanggal yang tampil di form.
    @discardableResult
    public static func simpan(
        _ isian: IsianBills, ke bills: Bills? = nil, tempoDiedit: Date? = nil, _ context: ModelContext
    ) throws -> Bills {
        let nama = JudulOtomatis.ketikan(NamaTeks.rapikan(isian.nama), lama: bills?.nama)
        guard !nama.isEmpty else { throw GalatBills.namaKosong }
        guard (1...Rupiah.maksimum).contains(isian.nominal) else { throw GalatBills.nominalKosong }
        guard isian.pocket != nil else { throw GalatBills.pocketKosong }
        // Kategori mengikuti arahnya, dan jadwal yang sudah ada tidak bisa berbalik arah.
        let pemasukan = isian.jenis == .pemasukan
        guard let golongan = isian.kategori?.jenis, !pemasukan || golongan == .pemasukan,
            bills.map({ $0.pemasukan == pemasukan }) != false
        else { throw GalatBills.kategoriKosong }
        guard (1...IsianBills.setiapMaksimum).contains(isian.setiap) else { throw GalatBills.setiapTidakSah }
        let terhubung = bills?.pembayaran.count ?? 0
        guard (0...IsianBills.kaliMaksimum).contains(isian.sudahDibayarAwal) else { throw GalatBills.sudahDibayarTidakSah }
        if let kali = isian.berakhirSetelah {
            guard (1...IsianBills.kaliMaksimum).contains(kali) else { throw GalatBills.jumlahBayarTidakSah }
            if bills == nil, isian.sudahDibayarAwal >= kali { throw GalatBills.sudahDibayarTidakSah }
            if isian.sudahDibayarAwal + terhubung > kali { throw GalatBills.jumlahBayarTidakSah }
        }
        // Jadwal berulang yang sudah punya catatan tidak bisa menjadi "Sekali".
        if let bills, isian.berakhirSetelah == 1, bills.berakhirSetelah != 1, isian.sudahDibayarAwal + terhubung > 0 {
            throw GalatBills.jumlahBayarTidakSah
        }
        let pertama = pertama(isian, bills, tempoDiedit)
        let dariPerTanggal = bills?.ulang.perTanggal == true
        let hasil = bills ?? Bills(
            jenis: isian.jenis, nama: nama, nominal: isian.nominal, jatuhTempoPertama: isian.jatuhTempoPertama,
            pocket: nil, kategori: nil)
        if bills == nil { context.insert(hasil) }
        hasil.jenis = isian.jenis
        hasil.nama = nama
        hasil.nominal = isian.nominal
        hasil.jatuhTempoPertama = Calendar.renzo.siang(pertama)
        hasil.ulang = isian.ulang
        hasil.setiap = isian.setiap
        hasil.pocket = isian.pocket
        hasil.kategori = isian.kategori
        hasil.pengingat = isian.pengingat
        hasil.otomatis = isian.otomatis ?? (bills == nil ? false : hasil.otomatis)
        hasil.berakhirSetelah = isian.berakhirSetelah
        hasil.sudahDibayarAwal = isian.sudahDibayarAwal
        if dariPerTanggal && !isian.ulang.perTanggal {
            // Jadwal baru dicocokkan per bulan: satu bayaran harian tidak boleh melunasi tempo di tanggal lain.
            // Pembayarannya tetap tercatat dan terhubung.
            for t in hasil.pembayaran {
                guard let dibayar = t.jatuhTempoDibayar else { continue }
                let tempo = Hitung.jatuhTempo(hasil, sepadan: dibayar)
                if tempo.map({ Calendar.renzo.isDate($0, inSameDayAs: dibayar) }) != true { t.jatuhTempoDibayar = nil }
            }
        }
        try context.simpanAtauBatal()
        return hasil
    }

    /// Ganti hari di bulan yang sama hanya mengganti hari jatuh tempo pertama, supaya tagihan Periode lalu tidak
    /// hilang. Pindah bulan atau ganti Ulang memakai tanggal baru; harian dan mingguan selalu memakai tanggal baru.
    private static func pertama(_ isian: IsianBills, _ bills: Bills?, _ tempoDiedit: Date?) -> Date {
        let baru = isian.jatuhTempoPertama
        let kalender = Calendar.renzo
        guard let bills, let tempoDiedit, isian.ulang == bills.ulang,
            isian.setiap == bills.setiap,
            kalender.isDate(baru, equalTo: tempoDiedit, toGranularity: .month)
        else { return baru }
        // Menjadi "Sekali": satu-satunya tempo adalah tanggal yang tampil di form.
        if isian.berakhirSetelah == 1, bills.berakhirSetelah != 1 { return baru }
        if kalender.isDate(baru, inSameDayAs: tempoDiedit) { return bills.jatuhTempoPertama }
        if bills.ulang.perTanggal { return baru }
        let pertama = bills.jatuhTempoPertama
        if bills.ulang == .tahunan, kalender.component(.month, from: pertama) != kalender.component(.month, from: baru) {
            return baru
        }
        let hari = kalender.component(.day, from: baru)
        var bulan = kalender.dateInterval(of: .month, for: pertama)!.start
        // Bulan asal tidak punya tanggal itu (31, atau 29 Februari): maju ke yang punya. Paling jauh bulan `baru`,
        // yang pasti punya, jadi tempo yang sedang diedit tetap ada.
        // shortcut: tagihan bulan asal yang belum dibayar tidak dibawa; menyimpannya butuh kolom hari terpisah.
        while kalender.range(of: .day, in: .month, for: bulan)!.count < hari {
            bulan = kalender.date(byAdding: .month, value: bills.setiap * (bills.ulang == .tahunan ? 12 : 1), to: bulan)!
        }
        return kalender.tanggal(hari, diBulan: bulan)
    }

    /// Pembayaran yang sudah tercatat tetap ada sebagai Pengeluaran biasa.
    public static func hapus(_ bills: Bills, _ context: ModelContext) throws {
        let urungan = Urungan.bills(bills)
        context.delete(bills)
        try context.simpanAtauBatal()
        Urungan.terakhir = urungan
    }

    /// Pengeluaran yang mungkin sudah membayar jatuh tempo itu: belum terhubung ke Bills, paling jauh 7 hari, dan
    /// nominalnya sama, namanya sama, atau Kategorinya sama dengan selisih paling banyak 10% (tagihan yang berubah
    /// tiap bulan). Pocket mana saja, karena pemilik yang memilih. Paling banyak 5: nominal terdekat, lalu tanggal.
    public static func calonPembayaran(_ bills: Bills, jatuhTempo: Date, _ context: ModelContext) throws -> [Transaksi] {
        guard Hitung.statusBills(bills, jatuhTempo: jatuhTempo, hariIni: .now) != .lunas else { return [] }
        let kalender = Calendar.renzo
        let hari = kalender.startOfDay(for: jatuhTempo)
        let awal = kalender.date(byAdding: .day, value: -selangCalon, to: hari)!
        // Sampai hari ini: yang dibayar terlambat tetap ditawarkan.
        let akhir = max(
            kalender.date(byAdding: .day, value: selangCalon + 1, to: hari)!,
            kalender.date(byAdding: .day, value: 1, to: kalender.startOfDay(for: .now))!)
        func cocok(_ t: Transaksi) -> Bool {
            if t.nominal == bills.nominal || kiraKira(bills, t.nominal, dari: bills.nominal) { return true }
            if [t.namaTerbaca ?? "", t.judul].contains(where: {
                namaCocok(bills, $0) || NamaTeks.sama($0, "Bayar " + bills.nama)
            }) { return true }
            return t.kategori != nil && t.kategori === bills.kategori
                && abs(t.nominal - bills.nominal) * 10 <= bills.nominal
        }
        func jarak(_ t: Transaksi) -> (Int, TimeInterval) {
            (abs(t.nominal - bills.nominal), abs(t.tanggal.timeIntervalSince(jatuhTempo)))
        }
        // Nominal persis selalu pertama (No 258), lalu yang boleh dipindah dari tanggal lain.
        func pindahan(_ t: Transaksi) -> Bool { bisaDipindah(t, ke: bills, jatuhTempo: jatuhTempo) }
        func persis(_ t: Transaksi) -> Bool { t.nominal == bills.nominal }
        let calon = try context.fetch(
            FetchDescriptor<Transaksi>(predicate: #Predicate { $0.tanggal >= awal && $0.tanggal < akhir })
        )
        .filter { $0.jenis == bills.jenisTransaksi && ($0.bills == nil && cocok($0) || pindahan($0)) }
        .sorted { a, b in
            persis(a) != persis(b) ? persis(a) : pindahan(a) != pindahan(b) ? pindahan(a) : jarak(a) < jarak(b)
        }
        return Array(calon.prefix(5))
    }

    /// Pemasukan harian dan mingguan: uang yang terlambat tercatat di tanggal terdekat, jadi catatan dari
    /// notifikasi itu boleh dipindah ke tanggal lama yang ditanya.
    private static func bisaDipindah(_ t: Transaksi, ke bills: Bills, jatuhTempo: Date) -> Bool {
        guard bills.pemasukan, bills.ulang.perTanggal, t.bills === bills, t.sumber == .notifikasi,
            let dibayar = t.jatuhTempoDibayar
        else { return false }
        let kalender = Calendar.renzo
        let hari = kalender.startOfDay(for: jatuhTempo)
        return kalender.startOfDay(for: dibayar) > hari && t.tanggal >= hari
            && t.tanggal < kalender.date(byAdding: .day, value: selangCalon + 1, to: hari)!
    }

    /// "Pakai yang ini": menghubungkan Pengeluaran yang sudah ada. Tidak ada Transaksi baru, nominal tidak berubah.
    /// `false` bila jatuh tempo itu sudah lunas atau Transaksinya tidak bisa dipakai.
    @discardableResult
    public static func hubungkanPembayaran(
        _ transaksi: Transaksi, ke bills: Bills, jatuhTempo: Date, _ context: ModelContext
    ) throws -> Bool {
        guard transaksi.jenis == bills.jenisTransaksi,
            transaksi.bills == nil || bisaDipindah(transaksi, ke: bills, jatuhTempo: jatuhTempo),
            Hitung.statusBills(bills, jatuhTempo: jatuhTempo, hariIni: .now) != .lunas
        else { return false }
        transaksi.bills = bills
        transaksi.jatuhTempoDibayar = Calendar.renzo.siang(jatuhTempo)
        ingat(transaksi.namaTerbaca, bills)
        Kabar.sudahDibayar(bills, context)
        try context.simpanAtauBatal()
        return true
    }

    /// Hari, untuk calon pembayaran dan notifikasi yang menyusul "Tandai lunas".
    static let selangCalon = 7

    static let polaAutodebet = #"\b(auto[- ]?deb(et|it|ed)(ed)?|(debet|debit|pendebetan|bayar|pembayaran) otomatis)\b"#
    /// Kata kerja yang menyatakan uangnya sudah berpindah.
    private static let polaDipotong = #"(?<!belum |tidak )\b"# + kataDipotong + #"\b"#

    private static func memuat(_ teks: String, _ pola: String) -> Bool {
        teks.range(of: pola, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static let kataDipotong = "(dibayar(kan)?|terbayar|didebet|didebit|dipotong|terpotong)"
    /// Kata kerja "di-" yang bukan pembayaran: "dibuat", "dihentikan", "diubah".
    private static let polaBukanBayar = #"\bdi-?(?!bayar|debet|debit|potong|lakukan|proses|gital|gunakan|pakai|unduh|lihat|cek|akses)[a-z]{3,}"#

    /// Kata selesai di dalam janji, permintaan, atau tawaran tidak dihitung.
    static func tanpaJanji(_ teks: String) -> String {
        teks.replacingOccurrences(
            of: #"\b(nanti|silakan|silahkan|agar|supaya|biar|akan|jika|bila|setelah|kalau|apabila|bisa|dapatkan|hingga|tinggal|harus|nunggu|menunggu)\b(?:[^.!?\n]|\.(?=\d))*"#,
            with: "", options: [.regularExpression, .caseInsensitive])
    }

    /// Lawan `buktiBayar`, untuk kartu: autodebet yang menyatakan belum atau bukan pembayaran.
    /// "berhasil" saja bukan keduanya.
    static func bukanPembayaran(_ teks: String) -> Bool {
        memuat(teks, polaAutodebet) && !buktiBayar(tanpaJanji(teks))
            && memuat(
                teks,
                polaBukanBayar + #"|\b(dijadwalkan|penjadwalan)\b|\b(belum|tidak|akan)\b[^.!?\n]*\b"# + kataDipotong)
    }

    /// Pertahanan utama terhadap pesan pendaftaran dan sejenisnya, apa pun katanya: "berhasil" saja bukan bukti bayar.
    static func buktiBayar(_ teks: String) -> Bool {
        !memuat(teks, #"\b(dijadwalkan|penjadwalan)\b"#)
            && memuat(
                teks,
                polaDipotong + #"|\bpembayaran\b(?:[^.!?\n]|\.(?=\d))*\b(berhasil|sukses)\b"#
                    // "berhasil dibuat", "dihentikan", dan sejenisnya bukan pembayaran.
                    + #"(?!(?:[^.!?\n]|\.(?=\d))*"# + polaBukanBayar + ")")
    }

    /// Lapis kedua: pendaftaran atau aktivasi, yang juga tidak menghubungkan kartu yang dikonfirmasi.
    /// "terdaftar" kalah oleh kata kerja bayar, dan "rekening (yang sudah) terdaftar" bukan tandanya.
    static func pendaftaran(_ teks: String) -> Bool {
        guard memuat(teks, polaAutodebet + #"|\btagihan\b"#) else { return false }
        let daftar =
            #"\b(registrasi|pendaftaran|daftar(kan)?|mendaftar(kan)?|didaftarkan|aktivasi|mengaktifkan|diaktifkan"#
            + #"|pengaturan|disetel|diatur|pemasangan|dipasang|(berhasil|sudah|telah) aktif)\b"#
        return memuat(teks, daftar)
            || !memuat(teks, polaDipotong)
                && memuat(teks, #"(?<!(rekening|nomor|yang|yang sudah|yang telah) )\bterdaftar\b"#)
    }

    /// Autodebet sering memakai nama lain: hanya teks yang menyebut tagihan atau debet. Dinilai saat teksnya masih
    /// ada, karena pasangan Transfer dicari sesudahnya.
    static func autodebet(_ teks: String, namaTerbaca: String?) -> Bool {
        guard !pendaftaran(teks), !bukanPembayaran(teks) else { return false }
        func menyebut(_ pola: String) -> Bool {
            teks.range(of: #"\b("# + pola + #")\b"#, options: [.regularExpression, .caseInsensitive]) != nil
        }
        // "didebet" saja terlalu umum: hanya tanpa nama terbaca, dan bukan top up, transfer, QRIS, atau tarik tunai.
        return memuat(teks, polaAutodebet) || menyebut("tagihan")
            || namaTerbaca == nil && menyebut("didebet|didebit")
                && !menyebut("top[- ]?up|transfer|trf|qris|tarik tunai|penarikan tunai")
    }

    /// Satu-satunya Bills belum lunas dengan nominal dan Pocket ini yang jatuh temponya paling jauh 3 hari.
    static func calonAutodebet(_ nominal: Int, _ pocket: Pocket, _ tanggal: Date, _ context: ModelContext) throws
        -> (Bills, Date)?
    {
        let kalender = Calendar.renzo
        let hari = kalender.startOfDay(for: tanggal)
        let sejak = kalender.date(byAdding: .day, value: -3, to: hari)!
        let sampai = kalender.date(byAdding: .day, value: 4, to: hari)!
        let calon: [(Bills, Date)] = try context.fetch(FetchDescriptor<Bills>()).compactMap { b in
            guard !b.pemasukan, b.nominal == nominal, b.pocket === pocket,
                let tempo = Hitung.belumDibayar(b, sejak: sejak, kalender).first(where: { _ in true }), tempo < sampai
            else { return nil }
            return (b, tempo)
        }
        return calon.count == 1 ? calon[0] : nil
    }

    /// "Tandai lunas". `nil` bila jatuh tempo itu sudah lunas. `termasukDiSaldo`: Saldo sudah disesuaikan sesudah
    /// uangnya keluar, jadi ada Penyesuaian penyeimbang dalam simpan yang sama dan Saldo tidak berubah.
    @discardableResult
    public static func tandaiLunas(
        _ bills: Bills, jatuhTempo: Date, tanggal: Date = .now, termasukDiSaldo: Bool = false, _ context: ModelContext
    ) throws -> Transaksi? {
        let tanggal = Pencatat.tanggalSah(tanggal)
        guard Hitung.statusBills(bills, jatuhTempo: jatuhTempo, hariIni: tanggal) != .lunas else { return nil }
        guard let pocket = bills.pocket, !pocket.dihapus else { throw GalatBills.pocketKosong }
        guard let kategori = bills.kategori else { throw GalatBills.kategoriKosong }
        let transaksi = Transaksi(
            jenis: bills.jenisTransaksi, nominal: bills.nominal, judul: judul(bills), tanggal: tanggal, pocket: pocket,
            kategori: kategori, bills: bills, jatuhTempoDibayar: Calendar.renzo.siang(jatuhTempo))
        context.insert(transaksi)
        transaksi.jejakOtomatis = Pencatat.tandaLunas
        if termasukDiSaldo {
            let penyeimbang = Transaksi(
                jenis: .penyesuaian, nominal: nominalPenyeimbang(transaksi), judul: "Sesuaikan Saldo", tanggal: tanggal, pocket: pocket)
            context.insert(penyeimbang)
            transaksi.kompensasi = penyeimbang.id
        }
        Kabar.sudahDibayar(bills, context)
        try context.simpanAtauBatal()
        return transaksi
    }

    /// Mulai 50% dari perkiraan Pemasukan, tanpa batas atas (Gaji bisa datang bersama THR). Hanya untuk bertanya "Mirip", tidak untuk menghubungkan sendiri.
    static func kiraKira(_ bills: Bills, _ nominal: Int, dari perkiraan: Int) -> Bool {
        bills.pemasukan && nominal * 2 >= perkiraan
    }

    static func judul(_ bills: Bills) -> String { bills.pemasukan ? bills.nama : "Bayar " + bills.nama }

    /// Penyeimbang membatalkan pengaruh pembayarannya ke Saldo, jadi berlawanan arah.
    static func nominalPenyeimbang(_ t: Transaksi) -> Int { t.jenis == .pemasukan ? -t.nominal : t.nominal }

    /// Pocket-nya disesuaikan pada atau sesudah hari jatuh tempo: tanyakan "sudah termasuk di Saldo?" dulu.
    public static func perluTanyaSaldo(_ bills: Bills, jatuhTempo: Date, _ context: ModelContext) throws -> Bool {
        guard let pocket = bills.pocket else { return false }
        let hari = Calendar.renzo.startOfDay(for: jatuhTempo)
        let penyeimbang = Set(
            try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.kompensasi != nil }))
                .compactMap(\.kompensasi))
        return try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.tanggal >= hari }))
            .contains { $0.jenis == .penyesuaian && $0.pocket === pocket && !penyeimbang.contains($0.id) }
    }

    /// Pembayaran pemilik penyeimbang ini; `nil` untuk Penyesuaian biasa.
    public static func pembayaran(penyeimbang: Transaksi, _ context: ModelContext) -> Transaksi? {
        let id = penyeimbang.id
        let query = FetchDescriptor<Transaksi>(predicate: #Predicate { $0.kompensasi == id })
        return (try? context.fetch(query))?.first
    }

    static func penyeimbang(_ pembayaran: Transaksi) -> Transaksi? {
        guard let id = pembayaran.kompensasi else { return nil }
        let query = FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })
        return (try? pembayaran.modelContext?.fetch(query))?.first { $0.jenis == .penyesuaian }
    }

    // MARK: Pencocokan

    /// Popup: tempo paling jauh 3 hari di depan dan 7 hari di belakang tanggal bayar, atau lebih lama selama
    /// masih tampil Terlewat (`belumDibayarCocok`).
    static let sebelumTempo = 3
    static let sesudahTempo = 7
    /// Uang masuk juga dikenali sampai 7 hari lebih awal.
    static func sebelum(_ bills: Bills) -> Int { bills.pemasukan ? 7 : sebelumTempo }

    /// Satu-satunya Bills dengan Pocket ini yang tempo belum lunasnya dekat, dan nominalnya persis atau namanya
    /// cocok dengan beda paling banyak 20%. Dua atau lebih: tidak ditebak. Gojek dan Shopee (`chat`) hanya nama Bills
    /// sendiri DAN nominal persis.
    static func cocok(
        _ nominal: Int, _ pocket: Pocket, _ tanggal: Date, nama: String?, chat: Bool, jenis: JenisTransaksi,
        _ context: ModelContext
    ) throws -> (Bills, Date)? {
        let calon = try belumDibayarCocok(nominal, pocket, tanggal, nama: nama, chat: chat, jenis: jenis, context)
        return calon.count == 1 ? calon[0] : nil
    }

    /// Semua jatuh tempo belum dibayar yang cocok dengan uang itu. Tanpa nama: hanya yang nominalnya persis.
    static func belumDibayarCocok(
        _ nominal: Int, _ pocket: Pocket, _ tanggal: Date, nama: String?, chat: Bool, jenis: JenisTransaksi,
        _ context: ModelContext
    ) throws -> [(Bills, Date)] {
        let kalender = Calendar.renzo
        let hari = kalender.startOfDay(for: tanggal)
        let sejak = kalender.date(byAdding: .day, value: -sesudahTempo, to: hari)!
        // Terlewat atau Terlambat tetap dikenali selama masih tampil: paling jauh awal Periode sebelumnya (No 246, 254).
        let mulai = try context.fetch(FetchDescriptor<Pengaturan>()).first?.tanggalMulaiPeriode ?? 1
        let ini = Periode(tanggalMulai: mulai, memuat: hari, kalender: kalender)
        let sejakMasuk = min(sejak, Periode(tanggalMulai: mulai, memuat: ini.mulai - 1, kalender: kalender).mulai)
        return try context.fetch(FetchDescriptor<Bills>()).compactMap { b in
            guard b.jenisTransaksi == jenis, b.pocket === pocket, cocokIsi(b, nominal, nama: nama, chat: chat),
                // "Sekali" tetap tampil sampai tercatat, jadi juga dikenali selama itu (No 249, 254).
                let tempo = tempoCocok(
                    b, hari: hari,
                    sejak: b.berakhirSetelah == 1
                        ? min(sejakMasuk, kalender.startOfDay(for: b.jatuhTempoPertama)) : sejakMasuk,
                    kalender),
                tempo < kalender.date(byAdding: .day, value: sebelum(b) + 1, to: hari)!
            else { return nil }
            return (b, tempo)
        }
    }

    /// Mingguan dan harian: hanya tanggal jadwal yang paling dekat, tidak pernah tanggal lain.
    private static func tempoCocok(_ b: Bills, hari: Date, sejak: Date, _ kalender: Calendar) -> Date? {
        guard b.ulang.perTanggal else {
            return Hitung.belumDibayar(b, sejak: sejak, kalender).first { _ in true }
        }
        guard let dekat = Hitung.terdekat(b, hari, kalender) else { return nil }
        return Hitung.belumDibayar(b, sejak: dekat, kalender).first { _ in true } == dekat ? dekat : nil
    }

    /// Tidak berlaku bila Kategori Bills tidak bisa dipilih di popup.
    static func bedaKategori(_ kategori: Kategori?, _ bills: Bills) -> Bool {
        guard let kategori, let milik = bills.kategori, milik.bisaDipilih else { return false }
        return kategori !== milik
    }

    static func cocokIsi(_ b: Bills, _ nominal: Int, nama: String?, chat: Bool) -> Bool {
        if chat { return b.nominal == nominal && nama.map { NamaTeks.sama($0, b.nama) } == true }
        if let nama, namaCocok(b, nama) { return abs(nominal - b.nominal) * 5 <= b.nominal }
        // Nama lain yang terbaca tidak pernah mengisi dari Bills; autodebet lewat `calonAutodebet` (No 256).
        return b.nominal == nominal && (nama == nil || b.pemasukan)
    }

    /// Nama Bills atau yang pernah diingat.
    static func namaCocok(_ bills: Bills, _ nama: String) -> Bool {
        ([bills.nama] + diingat(bills)).contains { NamaTeks.sama($0, nama) }
    }

    static func diingat(_ bills: Bills) -> [String] {
        bills.namaDiingat?.split(separator: "\n").map(String.init) ?? []
    }

    static let batasDiingat = 5

    /// Nama yang layak diingat: satu baris, tanpa deretan 5 angka atau lebih (bisa nomor rekening).
    static func bisaDiingat(_ nama: String) -> Bool {
        !nama.isEmpty && !nama.contains(where: \.isNewline) && nama.count <= NamaTeks.panjangMaksimum
            && nama.range(of: #"\d{5}"#, options: .regularExpression) == nil
    }

    static func ingat(_ nama: String?, _ bills: Bills) {
        guard let nama, bisaDiingat(nama), !namaCocok(bills, nama) else { return }
        bills.namaDiingat = (diingat(bills) + [nama]).suffix(batasDiingat).joined(separator: "\n")
    }

    /// Menghubungkan Pengeluaran yang baru dikonfirmasi lewat popup. Nominal asli jadi nominal Bills.
    static func hubungkan(
        _ transaksi: Transaksi, chat: Bool = false, autodebet: Bool = false, _ context: ModelContext
    ) throws {
        guard transaksi.bills == nil, let pocket = transaksi.pocket,
            let (bills, tempo) = try cocok(
                transaksi.nominal, pocket, transaksi.tanggal, nama: transaksi.namaTerbaca, chat: chat,
                jenis: transaksi.jenis, context)
                ?? (autodebet && transaksi.jenis == .pengeluaran
                    ? calonAutodebet(transaksi.nominal, pocket, transaksi.tanggal, context) : nil),
            !bedaKategori(transaksi.kategori, bills)
        else { return }
        transaksi.bills = bills
        transaksi.jatuhTempoDibayar = Calendar.renzo.siang(tempo)
        // Perkiraan Pemasukan tidak berubah.
        if !bills.pemasukan, bills.nominal != transaksi.nominal {
            transaksi.nominalBillsSebelum = bills.nominal
            bills.nominal = transaksi.nominal
        }
        if !chat { ingat(transaksi.namaTerbaca, bills) }
        Kabar.sudahDibayar(bills, context)
    }

    /// "Lepas dari Bills": Transaksinya tetap, Bills kembali belum lunas.
    public static func lepas(_ transaksi: Transaksi, _ context: ModelContext) throws {
        guard transaksi.bills != nil else { return }
        lepasTanpaSimpan(transaksi)
        try context.simpanAtauBatal()
    }

    static func lepasTanpaSimpan(_ transaksi: Transaksi) {
        guard let bills = transaksi.bills else { return }
        if let sebelum = transaksi.nominalBillsSebelum, bills.nominal == transaksi.nominal { bills.nominal = sebelum }
        if let nama = transaksi.namaTerbaca,
            !bills.pembayaran.contains(where: { t in
                t !== transaksi && t.namaTerbaca.map { NamaTeks.sama($0, nama) } == true
            })
        {
            let sisa = diingat(bills).filter { !NamaTeks.sama($0, nama) }
            bills.namaDiingat = sisa.isEmpty ? nil : sisa.joined(separator: "\n")
        }
        transaksi.bills = nil
        transaksi.jatuhTempoDibayar = nil
        transaksi.nominalBillsSebelum = nil
    }
}

public enum KelolaBudget {
    /// Nominal 0 menghapus Budget. Hanya Kategori Pengeluaran yang punya Budget.
    public static func atur(_ kategori: Kategori, nominal: Int, _ context: ModelContext) throws {
        guard kategori.jenis == .pengeluaran, (0...Rupiah.maksimum).contains(nominal) else { return }
        var urungan: Urungan?
        if nominal == 0 {
            if let budget = kategori.budget {
                urungan = .budget(kategori, nominal: budget.nominal)
                context.delete(budget)
            }
        } else if let budget = kategori.budget {
            budget.nominal = nominal
        } else {
            context.insert(Budget(kategori: kategori, nominal: nominal))
        }
        try context.simpanAtauBatal()
        if let urungan { Urungan.terakhir = urungan }
    }
}
