import CryptoKit
import Foundation
import SwiftData
import Synchronization

public enum GalatCatat: Error, Equatable {
    case jenisBelumPasti, nominalKosong, pocketKosong, pocketTujuanKosong, kategoriKosong, pengeluaranAsalKosong
    /// Catatan pasangan Transfer sudah berubah: periksa dulu, Konfirmasi sekali lagi tetap menyimpan.
    case pasanganBerubah
    /// Catatan pasangan punya Refund atau Bills: ubah Jenisnya jadi Pemasukan atau Pengeluaran.
    case pasanganTerikat
    /// Sudah dicatat lewat "Sudah"/"Tandai lunas" selagi popup menunggu: tampilkan lagi sebagai "Mirip".
    case miripBills
    /// Penyeimbang "udah termasuk di Saldo" hanya mengikuti pembayarannya.
    case penyeimbang
    /// `sisa`: yang masih bisa di-Refund dari Pengeluaran asal.
    case refundMelebihi(sisa: Int)
    /// Pengeluaran yang punya Refund tidak boleh di bawah `minimal` (total Refund-nya), atau ganti Jenis.
    case dibawahRefund(minimal: Int)
}

/// Mengubah hasil baca menjadi Perlu dicek, lalu menjadi Transaksi setelah dikonfirmasi pemilik.
public enum Pencatat {
    /// Selang waktu untuk Mirip transaksi dan notifikasi pasangan Transfer.
    static let selangMirip: TimeInterval = 5 * 60

    // MARK: Menyimpan hasil baca

    /// `nil` bila nama app kosong, atau notifikasi ini pasangan Transfer yang sudah tercatat.
    /// App yang belum tersambung ke Pocket disimpan dengan Pocket kosong.
    @discardableResult
    public static func simpanKePerluDicek(
        _ hasil: HasilBaca, app: String, sumber: Sumber = .notifikasi, pocketCadangan: Pocket? = nil,
        _ context: ModelContext
    ) throws -> PerluDicek? {
        try simpanBaca(hasil, app: app, sumber: sumber, pocketCadangan: pocketCadangan, context).utama
    }

    /// `biaya`: hasil baca terpisah untuk biaya admin yang disebut di notifikasi yang sama.
    private static func simpanBaca(
        _ hasil: HasilBaca, app: String, sumber: Sumber, pocketCadangan: Pocket? = nil, sidikSumber: String? = nil,
        _ context: ModelContext
    ) throws -> (utama: PerluDicek?, biaya: PerluDicek?, dipasangkan: Bool, dariIngatan: Bool, pocketPasti: Bool) {
        var barisBiaya: PerluDicek?
        // Dua Pocket atau lebih: pemilik yang memilih di kartu.
        let tersambung = try sambungan(app, context)
        let tiapKali = tersambung.count > 1
        // Pocket belum dipilih, jadi jenisnya dari nama app; app di luar daftar, dari semua Pocket-nya.
        let appEwallet =
            tiapKali
            && (AplikasiDidukung.daftar(.ewallet).contains(tersambung[0].app)
                || tersambung.allSatisfy { $0.pocket?.jenis == .ewallet })
        var pocket = try pocket(app: app, context) ?? (tiapKali ? nil : pocketCadangan)
        // Ingatan dari pilihan pemilik mendahului sambungan app. Cocok ke dua Pocket: ditanya lagi.
        var ditanya = false
        var dariIngatan = false
        if sumber == .notifikasi, let pengenal = hasil.pengenal {
            let cocok = try PengenalPocket.cocok(pengenal, app: app, context)
                .filter { p in !tiapKali || tersambung.contains { $0.pocket === p } }
            if cocok.count == 1 { (pocket, dariIngatan) = (cocok[0], true) }
            if cocok.count > 1 { (pocket, ditanya) = (nil, true) }
        }
        // Screenshot dan struk diminta pemilik sendiri, jadi selalu disimpan walau app-nya tidak dikenali.
        if pocket == nil, sumber == .notifikasi, app.isEmpty { return (nil, nil, false, false, false) }

        let tanggal = tanggalSah(hasil.tanggal)
        var jenis = hasil.jenis
        var masuk = hasil.masuk
        var nama = hasil.namaTerbaca
        var lawan: Pocket?
        var lawanRagu = false
        // "Top Up OVO Cash" di app OVO menyebut dirinya sendiri, bukan lawan transfer.
        if jenis == .transfer, let pocket, let n = nama, !NamaTeks.kata(pocket.nama).isEmpty,
            NamaTeks.kata(n).starts(with: NamaTeks.kata(pocket.nama))
        {
            nama = nil
        }
        if jenis == .transfer, appEwallet, let n = nama, let sendiri = tersambung.first?.app,
            try menyebutDiri(n, sendiri, context)
        {
            nama = nil
        }
        if jenis != .refund, pocket != nil || tiapKali, let n = nama {
            let lain = try pocketAktif(context).filter { $0 !== pocket }
            // Tarik dan setor tunai mencari Pocket berjenis tunai, apa pun namanya.
            if jenis == .transfer, n == "Tunai" {
                lawan = lain.first { $0.jenis == .tunai }
            } else if jenis == .transfer {
                let calon = try calonLawan(n, lain, context)
                (lawan, lawanRagu) = (!calon.ragu && calon.calon.count == 1 ? calon.calon[0] : nil, calon.ragu)
            } else {
                // Di luar transfer, namanya bisa nama toko: hanya nama Pocket persis.
                lawan = lain.first { NamaTeks.sama($0.nama, n) }
            }
        }
        // Tujuan yang disebut hanya lewat kantong atau 4 angka: sah bila teksnya juga menyebut app atau bank Pocket
        // itu, atau Pocket itu dipakai app yang sama. Hasilnya selalu popup, dan sisi penerima tidak disimpan.
        if lawan == nil, !masuk, sumber == .notifikasi, jenis != .refund, let tujuan = hasil.pengenalLawan {
            let calon = try PengenalPocket.cocokLawan(tujuan, app: app, disebut: hasil.appDisebut, context)
                .filter { $0 !== pocket }
            if calon.count == 1 { (lawan, dariIngatan) = (calon[0], true) }
        }
        // Top up tanpa asal yang dikirim e-wallet berarti uangnya masuk ke e-wallet itu.
        if jenis == .transfer, nama == nil, pocket?.jenis == .ewallet || appEwallet { masuk = true }
        if lawan != nil {
            jenis = .transfer
        } else if jenis == .transfer, nama != nil, !lawanRagu {
            // Bila lebih dari satu Pocket cocok, tetap Transfer: pemilik yang memilih.
            // Top up dari atau ke tempat yang bukan Pocket terdaftar.
            jenis = masuk ? .pemasukan : .pengeluaran
        }

        // Transfer antar rekening sendiri: uang keluar dari satu Pocket, masuk ke Pocket lain.
        var gantikan: UUID?
        var dipasangkan = false
        if sumber == .notifikasi, lawan == nil, let nominal = hasil.nominal, hasil.pasti,
            jenis == .pengeluaran || jenis == .pemasukan, hasil.judul != Pembaca.judulBiaya, bolehPasang(sidikSumber),
            try pocket.flatMap({ try transferMenunggu(nominal, $0, masuk: jenis == .pemasukan, tanggal, context) }) == nil,
            // Autodebet yang cocok dengan Bills belum lunas adalah pembayarannya, bukan pindahan.
            try sidikSumber?.hasPrefix(tandaAutodebet) != true
                || pocket.flatMap({ try KelolaBills.calonAutodebet(nominal, $0, tanggal, context) }) == nil,
            let pasangan = try pasanganAntarRekening(
                nominal, nama, pocket, app: app, arah: jenis == .pemasukan ? .pengeluaran : .pemasukan, tanggal, context)
        {
            masuk = jenis == .pemasukan
            jenis = .transfer
            lawan = pasangan.pocket
            gantikan = pasangan.id
            dipasangkan = true
        }

        if let biaya = hasil.biaya, jenis == .pengeluaran || jenis == .transfer {
            let admin = try kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Admin", context)
            let baris = PerluDicek(
                sumber: sumber, nominal: biaya, jenis: .pengeluaran, judul: Pembaca.judulBiaya,
                tanggal: tanggal, pocket: pocket, kategori: admin)
            simpan(baris, app: app, pocket, context)
            if tiapKali || ditanya, pocket == nil { baris.pengirim = dipilihKeluar }
            barisBiaya = baris
        }
        // Notifikasi app lain untuk Transfer yang sama sering tidak menyebut nama apa pun.
        // Biaya admin juga tanpa nama, tetapi bukan kabar lain dari Transfer itu.
        let tanpaNama = sumber == .notifikasi && nama == nil && hasil.judul != Pembaca.judulBiaya && (jenis == .pengeluaran || jenis == .pemasukan)
        if let nominal = hasil.nominal, let pocket,
            try buangPasanganTransfer(
                nominal, pocket, masuk: masuk, lawan: lawan,
                tanpaNama: nama == nil && hasil.jenis == .transfer, belanjaTanpaNama: tanpaNama, tanggal, context)
        {
            try context.simpanAtauBatal()
            return (nil, barisBiaya, false, false, false)
        }

        let asal = jenis == .refund ? try pengeluaranAsal(hasil, context) : nil
        let kategori: Kategori? =
            switch jenis {
            case .refund: asal?.kategori
            case .transfer, .penyesuaian: nil
            case .pengeluaran, .pemasukan:
                try kategoriDisarankan(
                    nama: nama, jenis: jenis == .pemasukan ? .pemasukan : .pengeluaran,
                    tebakan: hasil.tebakanKategori, context)
            }
        let dari = masuk && jenis == .transfer ? lawan : pocket
        let ke = jenis == .transfer ? (masuk ? pocket : lawan) : nil
        let perluDicek = PerluDicek(
            sumber: sumber, nominal: hasil.nominal, jenis: jenis,
            judul: !hasil.pasti && jenis == .pengeluaran
                ? nama ?? "" : judul(hasil, jenis, dari: dari, ke: ke, kategori),
            tanggal: tanggal, pocket: dari,
            pocketTujuan: ke, kategori: kategori, namaTerbaca: nama, refundDari: asal)
        simpan(perluDicek, app: app, pocket, context)
        perluDicek.gantikan = gantikan
        // Sisi pengirim baru diketahui setelah Pocket dipilih di kartu.
        if tiapKali || ditanya, pocket == nil { perluDicek.pengirim = masuk ? dipilihMasuk : dipilihKeluar }
        if sumber == .notifikasi, let pengenal = hasil.pengenal {
            try PengenalPocket.tunggu(perluDicek.id, app: app, pengenal: pengenal, masuk: masuk, context)
        }
        perluDicek.belumPasti = !hasil.pasti && jenis == .pengeluaran
        perluDicek.sidik = hasil.sidik
        perluDicek.sidikGambar = sidikSumber
        var menumpang = false
        if let nominal = hasil.nominal, let pocket, sumber == .notifikasi {
            if jenis == .transfer, nama == nil, lawan == nil {
                // Lawannya tidak disebut: bila Transfer dari app lain sudah menunggu, tanpa kartu kedua. Ia dibuang
                // saat Transfer itu dikonfirmasi.
                menumpang = try transferMenunggu(nominal, pocket, masuk: masuk, tanggal, context) != nil
            } else if tanpaNama {
                // Transfernya masih menunggu: hasil baca ini tetap disimpan, tanpa kartu kedua. Ia baru dihapus
                // saat Transfer itu dikonfirmasi, jadi tidak hilang bila Transfernya dilewati.
                if let transfer = try transferMenunggu(nominal, pocket, masuk: jenis == .pemasukan, tanggal, context) {
                    transfer.gantikan = perluDicek.id
                    menumpang = true
                }
            } else if jenis == .transfer, perluDicek.gantikan == nil, let dari, let ke {
                let lain = pocket === dari ? ke : dari
                perluDicek.gantikan = try pasanganTanpaNama(
                    nominal, lain, arah: lain === dari ? .pengeluaran : .pemasukan, tanggal, context)
            }
        }
        // Induk yang menumpang akan dibuang bersama Transfer-nya, jadi biayanya berdiri sendiri.
        if !menumpang { barisBiaya?.indukBiaya = perluDicek.id }
        try context.simpanAtauBatal()
        // Pocket hasil tebakan tidak cukup untuk catat otomatis: satu sambungan, atau pengenal pilihan pemilik.
        return (menumpang ? nil : perluDicek, barisBiaya, dipasangkan, dariIngatan, dariIngatan || tersambung.count == 1)
    }

    // MARK: Catat otomatis

    public enum HasilCatat {
        /// `menggantikan`: id catatan app lain yang dilebur ke Transfer ini; notifikasinya perlu ditarik.
        case tercatat(Transaksi, menggantikan: UUID?)
        /// Pocket tidak dikenali, Mirip transaksi, app di luar daftar, atau kalimat Gojek/Shopee yang bukan bukti selesai.
        case butuhKartu(PerluDicek)
        /// Nominal kosong, arah belum pasti, atau Refund tanpa asal: tanpa kartu.
        case perluDicek(PerluDicek)
    }

    /// Jalur notifikasi: hanya Transfer yang jelas dan pembayaran Bills yang pasti langsung tercatat; selain itu popup. Hasil utama lebih dulu, lalu biaya
    /// adminnya. Kosong berarti tidak ada yang perlu dilakukan. Teksnya tidak disimpan.
    /// `izinKabar`: notifikasi Renzo diizinkan. Tanpa itu Bills tidak dilunasi diam-diam, tetapi lewat popup.
    public static func catatOtomatis(
        _ hasil: HasilBaca, judul: String, isi: String, app: String, izinKabar: Bool = false, _ context: ModelContext
    ) throws -> [HasilCatat] {
        // Notifikasi yang sama persis, termasuk waktu tibanya, hanya diproses sekali.
        let sidik = sidikNotifikasi(judul, isi, app, hasil.tanggal)
        for tanda in ["", tandaAutodebet, tandaBukanBayar].flatMap({ [$0, $0 + tandaBukanPindah] }) {
            let tersimpan = tanda + sidik
            let sudahAda =
                try context.fetchCount(
                    FetchDescriptor<Transaksi>(predicate: #Predicate { $0.sidikGambar == tersimpan }))
                + context.fetchCount(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.sidikGambar == tersimpan }))
            guard sudahAda == 0 else { return [] }
        }
        let teks = judul + "\n" + isi
        // Gojek dan Shopee punya chat: kata "tagihan" atau "autodebet" dari sana tidak menandai Bills lunas.
        // Pendaftaran autodebet dan sejenisnya menyebut nominal tagihan, tetapi bukan pembayaran.
        let bukanBayar = KelolaBills.pendaftaran(teks) || KelolaBills.bukanPembayaran(teks)
        // Keduanya tidak pernah benar bersamaan: `autodebet` menolak yang bukan pembayaran.
        let autodebet = !punyaChat(app) && KelolaBills.autodebet(teks, namaTerbaca: hasil.namaTerbaca)
        let tanda = (autodebet ? tandaAutodebet : bukanBayar ? tandaBukanBayar : "") + (bukanPindah(teks, hasil) ? tandaBukanPindah : "")
        let baca = try simpanBaca(hasil, app: app, sumber: .notifikasi, sidikSumber: tanda + sidik, context)
        let otomatis = bolehOtomatis(teks, app: app)
        if let utama = baca.utama { try isiDariBills(utama, context) }
        func putuskan(_ p: PerluDicek) throws -> HasilCatat {
            guard hasil.pasti, p.nominal != nil, p.jenis != .refund || p.refundDari != nil else { return .perluDicek(p) }
            // Gojek dan Shopee punya chat: menghapus Transaksi yang sudah tercatat harus lewat kartu.
            // Kartu yang belum dikonfirmasi tidak pernah digabung otomatis.
            let diganti = try akanDiganti(p, context)
            // Menghapus yang pernah dikonfirmasi atau diedit pemilik selalu lewat kartu.
            // Pasangan dari dua notifikasi tidak pernah digabung diam-diam: pemilik yang memutuskan.
            // Tanpa popup hanya Transfer yang kedua Pocket-nya disebut jelas oleh satu notifikasi bank.
            if p.jenis == .pengeluaran {
                // E-wallet meneruskan teks buatan orang lain (nama, pesan), jadi Bills dari sana selalu lewat popup.
                // Tanpa nama penerima hanya satu susunan debit bank; bernama, bukti bayar yang dikenal.
                let bukti =
                    p.namaTerbaca == nil
                    ? otomatis && debitTersamar(judul, isi)
                    : otomatis && sudahDibayar(teks) || transferJago(judul, isi, app)
                guard p === baca.utama, baca.pocketPasti, izinKabar, AplikasiDidukung.bank(app), bukti,
                    try billsPasti(p, context)
                else { return .butuhKartu(p) }
            } else {
                guard p.jenis == .transfer, !baca.dariIngatan, !punyaChat(app),
                    otomatis, !(baca.dipasangkan && p === baca.utama), try mirip(p, context) == nil,
                    try miripMenunggu(p, context) == nil,
                    diganti?.jejakOtomatis?.hasPrefix(tandaKartu) != true, diganti.map(dilindungi) != true,
                    try !menunggu(p.gantikan, context)
                else { return .butuhKartu(p) }
            }
            do {
                let (transaksi, diganti) = try konfirmasiGabung(p, ingatPengenal: false, context)
                transaksi.jejakOtomatis = jejak(transaksi)
                try context.simpanAtauBatal()
                return .tercatat(transaksi, menggantikan: diganti)
            } catch GalatCatat.pocketKosong, GalatCatat.pocketTujuanKosong {
                return .butuhKartu(p)
            } catch is GalatCatat {
                return .perluDicek(p)
            }
        }
        let idBiaya = baca.biaya?.id
        let menempel = baca.biaya?.indukBiaya != nil
        var daftar = try baca.utama.map { [try putuskan($0)] } ?? []
        guard let biaya = baca.biaya, let idBiaya else { return daftar }
        if case .tercatat = daftar.first,
            let t = try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == idBiaya })).first
        {
            // Disebut di notifikasi Transfer-nya (`biayaTercatat`), jadi tidak dikabarkan sendiri.
            t.jejakOtomatis = jejak(t)
            try context.simpanAtauBatal()
        } else if case .tercatat = daftar.first {
            daftar.append(try putuskan(biaya))
        } else if !menempel {
            daftar.append(try putuskan(biaya))
        }
        return daftar
    }

    /// Pembayaran yang pasti milik satu Bills, jadi boleh tercatat tanpa popup. Ragu sedikit pun: `false`.
    private static func billsPasti(_ p: PerluDicek, _ context: ModelContext) throws -> Bool {
        guard let bills = try billsCocok(p, context), let nominal = p.nominal, let pocket = p.pocket,
            bills.nominal == nominal, p.namaTerbaca.map({ KelolaBills.namaCocok(bills, $0) }) != false,
            bills.kategori?.bisaDipilih == true, p.kategori === bills.kategori, !PengenalPocket.tanyaDulu(bills.id),
            let (_, tempo) = try KelolaBills.cocok(
                nominal, pocket, p.tanggal, nama: p.namaTerbaca, chat: false, context),
            try mirip(p, context) == nil, try miripMenunggu(p, context) == nil
        else { return false }
        if let nama = p.namaTerbaca {
            // Pembayaran terakhir dengan nama ini bukan milik Bills-nya (misalnya sudah "Lepas dari Bills"): tanya lagi.
            let bernama = try context.fetch(
                FetchDescriptor<Transaksi>(
                    predicate: #Predicate { $0.namaTerbaca != nil },
                    sortBy: [SortDescriptor(\.tanggal, order: .reverse)]))
            if let terakhir = bernama.first(where: { NamaTeks.sama($0.namaTerbaca!, nama) }), terakhir.bills !== bills {
                return false
            }
        } else {
            // Tanpa nama hanya nominal yang bicara: jendelanya lebih sempit, 1 hari sebelum sampai 3 hari sesudah.
            let kalender = Calendar.renzo
            let jarak = kalender.dateComponents(
                [.day], from: kalender.startOfDay(for: tempo), to: kalender.startOfDay(for: p.tanggal)
            ).day!
            guard (-1...3).contains(jarak) else { return false }
        }
        // Baru saja dibayar (tempo harian atau mingguan), atau sudah diketik sendiri tanpa dihubungkan.
        let selang = TimeInterval(KelolaBills.sebelumTempo * 86_400)
        guard !bills.pembayaran.contains(where: { abs($0.tanggal.timeIntervalSince(p.tanggal)) < selang }),
            try !KelolaBills.calonPembayaran(bills, jatuhTempo: tempo, context).contains(where: { t in
                t.nominal == nominal
                    || [t.namaTerbaca ?? "", t.judul].contains {
                        KelolaBills.namaCocok(bills, $0) || NamaTeks.sama($0, "Bayar " + bills.nama)
                    }
            })
        else { return false }
        // Kartu lama senominal yang belum dijawab, atau uang senominal yang baru masuk ke Pocket lain.
        let kartu = try context.fetch(FetchDescriptor<PerluDicek>()).contains { lain in
            guard lain !== p, lain.nominal == nominal, lain.judul != Pembaca.judulBiaya else { return false }
            if lain.jenis == .pengeluaran { return lain.pocket == nil || lain.pocket === pocket }
            return lain.jenis == .pemasukan && abs(lain.tanggal.timeIntervalSince(p.tanggal)) <= selangMirip
        }
        let masuk = try transaksi(nominal, dekat: p.tanggal, context).contains { $0.jenis == .pemasukan }
        return !kartu && !masuk
    }

    /// Dilunasi Renzo sendiri dari notifikasi, tanpa popup: kabarnya "<Bills> Lunas".
    public static func lunasOtomatis(_ t: Transaksi) -> Bool { t.bills != nil && t.jejakOtomatis == jejak(t) }

    /// Bills jadi Lunas tanpa popup hanya untuk bentuk kalimat bukti bayar yang dikenal; selain itu popup. Bukti harus
    /// di kalimat bernominal yang dibuka kata transaksi, dan seluruh teks bebas sangkalan, jadwal, promo, dan "?".
    private static func sudahDibayar(_ teks: String) -> Bool {
        let utuh = Pembaca.rapikan(teks)
        let kalimat = utuh.components(separatedBy: CharacterSet(charactersIn: "!\n"))
            .flatMap { $0.components(separatedBy: ". ") }
        let bukti = kalimat.contains {
            $0.memuat(#"(rp|idr) ?[\d.,]*\d"#)
                && $0.memuat(#"^\W*(info )?(pembayaran|payment|transaksi|transfer|rekening|saldo|kamu|anda)\b"#)
                && ($0.memuat(#"\b(berhasil|sukses|successful|terbayar)( dilakukan| diproses)?\W*$"#)
                    || $0.memuat(#"\b(telah|sudah|berhasil) (di)?(bayar|debet|debit|potong)\b"#))
                // Janji atau syarat: "bisa", "akan", "jika", dan sejenisnya.
                && KelolaBills.tanpaJanji($0) == $0
        }
        return bukti && !utuh.memuat(
            #"\?|\b(siap|segera|perlu|wajib|mohon|harap|menunggu|jatuh tempo|sebelum|jangan lupa|gagal|failed|declined|cancell?ed|not|belum|blm|tidak|tak|gak|ga|nggak|kurang|pending|berkala|rutin|favorit|terakhir|jadwal|scheduled|pengingat|reminder|permintaan|minta|pesan|pihak lain|promo|cashback|kupon|tiap|setiap|refund|reversal|oleh|sebagian|otp|kode|contoh|simulasi|cara|jangan|waspada|kemarin|besok|lusa|(bulan|minggu) (lalu|depan|ini)|failure|unable|couldn't|will|if|please|upcoming|due|remind|request|hampir|selesaikan|uji coba|teman|ditalangi|anulir|dianulir)\b|dijadwal|penjadwal|terjadwal|kembali|batal|tolak"#)
    }

    /// Debit bank tanpa nama penerima, persis susunan ini; ekor "Login ke Livin'" boleh ada.
    private static func debitTersamar(_ judul: String, _ isi: String) -> Bool {
        Pembaca.rapikan(isi).range(
            of: #"^dana (sebesar )?(rp|idr)\.? ?[\d.]+(,\d{2})? (didebit|didebet) dari (rek\.?|rekening) [*x•]+ ?\d{3,4}\.( login ke livin['’] by mandiri untuk cek mutasi transaksi\.)?\s*$"#,
            options: [.regularExpression, .caseInsensitive]) != nil
            // Judul seperti "Pengingat" atau "Pesan baru" tetap popup.
            && !Pembaca.rapikan(judul).memuat(#"\?|\b(pengingat|reminder|pesan|permintaan|promo|jadwal)\b|batal|gagal"#)
    }

    /// Kalimat Inggris Jago untuk uang keluar, persis susunan ini. Nama penerimanya tetap harus sama dengan Bills.
    private static func transferJago(_ judul: String, _ isi: String, _ app: String) -> Bool {
        AplikasiDidukung.cocokkan(app) == "Jago" && ["", "jago"].contains(judul.lowercased())
            && Pembaca.rapikan(isi).range(
                of: #"^you['’]ve transferred rp ?[\d.,]*\d to [^.?!\n]+\.( need help\? contact tanya jago at [\d ]+\.)?\s*$"#,
                options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: Biaya admin

    /// Biaya yang menempel ke hasil baca ini: nominalnya tampil di popup yang sama dan tercatat bersamanya.
    public static func biaya(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> PerluDicek? {
        let id: UUID? = perluDicek.id
        return try context.fetch(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.indukBiaya == id })).first
    }

    /// Biaya admin yang tercatat bersama Transaksi ini, untuk disebut di notifikasi hasilnya.
    public static func biayaTercatat(_ t: Transaksi, _ context: ModelContext) throws -> Transaksi? {
        let tanda: String? = tandaBiaya + t.id.uuidString
        return try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.sidikGambar == tanda })).first
    }

    /// Isi notifikasi "Pencatatan … Berhasil": biaya admin yang ikut tercatat disebut, yang ditahan juga.
    public static func ringkasanHasil(_ t: Transaksi, _ context: ModelContext) throws -> String {
        var bagian = [lunasOtomatis(t) ? "\(Rupiah.teks(t.nominal)) · \(t.pocket?.nama ?? "")" : ringkasan(t)]
        if let biaya = try biayaTercatat(t, context) { bagian.append("Biaya admin \(Rupiah.teks(biaya.nominal))") }
        let id: UUID? = t.id
        let ditahan = try context.fetchCount(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.indukBiaya == id }))
        if ditahan > 0 { bagian.append("Biaya admin perlu dicek") }
        return bagian.joined(separator: " · ")
    }

    /// Isi daftar Perlu dicek: pasangan Transfer yang masih sah tampil satu baris (Transfer-nya), dan biaya yang
    /// induknya masih menunggu tidak tampil sendiri.
    public static func tampil(_ daftar: [PerluDicek]) -> [PerluDicek] {
        let perId = Dictionary(daftar.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func cocok(_ sisi: Pocket?, _ lain: Pocket?) -> Bool { sisi == nil || lain == nil || sisi === lain }
        var digabung = Set(
            daftar.compactMap { t -> UUID? in
                guard t.jenis == .transfer, let p = t.gantikan.flatMap({ perId[$0] }), p.nominal == t.nominal,
                    p.jenis == .pengeluaran && cocok(t.pocket, p.pocket)
                        || p.jenis == .pemasukan && cocok(t.pocketTujuan, p.pocket)
                else { return nil }
                return p.id
            })
        // Dua kartu Transfer dari dua app dengan Dari, Ke, dan nominal sama: satu baris, bila saling satu-satunya.
        func app(_ p: PerluDicek) -> String? { p.namaApp.map { AplikasiDidukung.cocokkan($0) ?? $0 } }
        let transfer = daftar.filter {
            $0.jenis == .transfer && $0.sumber == .notifikasi && $0.pocket != nil && $0.pocketTujuan != nil
                && !digabung.contains($0.id)
        }
        func kembar(_ a: PerluDicek) -> [PerluDicek] {
            transfer.filter { b in
                b !== a && b.nominal == a.nominal && b.pocket === a.pocket && b.pocketTujuan === a.pocketTujuan
                    && app(b) != app(a) && abs(b.tanggal.timeIntervalSince(a.tanggal)) <= selangMirip
            }
        }
        for a in transfer where !digabung.contains(a.id) {
            let calon = kembar(a)
            if calon.count == 1, kembar(calon[0]).count == 1 { digabung.insert(calon[0].id) }
        }
        let tersisa = daftar.filter { !digabung.contains($0.id) }
        let ada = Set(tersisa.map(\.id))
        return tersisa.filter { $0.indukBiaya.map(ada.contains) != true }
    }

    private static func menunggu(_ id: UUID?, _ context: ModelContext) throws -> Bool {
        guard let id else { return false }
        return try context.fetchCount(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.id == id })) > 0
    }

    private static func punyaChat(_ app: String) -> Bool {
        ["Gojek", "Shopee"].contains(AplikasiDidukung.cocokkan(app))
    }

    /// Transaksi tercatat yang akan dihapus bila `perluDicek` dikonfirmasi dengan Jenis dan Pocket sekarang.
    /// `konfirmasiGabung` memakai fungsi ini, jadi hasilnya selalu sama. Kartu yang menunggu tidak dihitung.
    public static func akanDiganti(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Transaksi? {
        let id = perluDicek.id
        guard perluDicek.jenis == .transfer, let nominal = perluDicek.nominal, let dari = perluDicek.pocket,
            let ke = perluDicek.pocketTujuan, dari !== ke,
            try context.fetchCount(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })) == 0
        else { return nil }
        let tanggal = tanggalSah(perluDicek.tanggal)
        if let lama = perluDicek.gantikan, try masihPasangan(lama, nominal, dari, ke, context) {
            return try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == lama })).first
        }
        // Bila masih ada kartu pasangannya, kartu itu yang dibersihkan, bukan catatan.
        guard perluDicek.sumber == .notifikasi,
            try pasanganDiPerluDicek(
                nominal, tanggal, pengirim: pengirim(perluDicek), dari, ke, kecuali: perluDicek, context) == nil
        else { return nil }
        return try sepihak(nominal, tanggal, dari, ke, pengirim: pengirim(perluDicek), context)
    }

    /// App di luar daftar selalu lewat kartu. App di daftar otomatis hanya bila kalimatnya menyatakan uang sudah
    /// berpindah. Gojek dan Shopee punya chat: kata selesainya lebih sedikit dan gaya obrolan juga lewat kartu.
    static func bolehOtomatis(_ teks: String, app: String) -> Bool {
        // Sepanjang yang dibaca `Pembaca`; lebih dari itu lewat kartu.
        guard teks.unicodeScalars.count <= 1_000, let nama = AplikasiDidukung.cocokkan(app) else { return false }
        let utuh = Pembaca.rapikan(teks)
        // Ringkasan, pinjaman, dan ajakan membuka tautan tidak pernah otomatis.
        let tahan =
            #"\b(ringkasan|rekap|laporan|pinjaman|limit|plafon|pengajuan|persetujuan|approval|blokir|diblokir|percobaan)\b|\buntuk membayar\b|\btotal (pengeluaran|pemasukan)\b|\b(minggu|bulan|tahun) (ini|lalu)\b|\bpengeluaran (kamu|mu|anda)\b|\bbunga cicilan\b"#
            // Tawaran: belum terjadi.
            + #"|\b(siap|bisa|dapat|segera) (di|untuk |langsung )?(cair(kan)?|masuk|diterima|terima|disetujui)\b"#
            + #"|https?://|www\.|\b[a-z0-9-]+\.(com|id|co|ly|me|link|net|io|app|xyz|shop)\b|\b[a-z0-9-]+\.[a-z]{2,}/|\b(klik|click|tautan|klaim)\b|\btap (di sini|here|link)\b"#
        guard !utuh.memuat(tahan), !KelolaBills.pendaftaran(utuh) else { return false }
        let teks = KelolaBills.tanpaJanji(utuh)
        if utuh.memuat(KelolaBills.polaAutodebet), !KelolaBills.buktiBayar(teks) { return false }
        // Gojek dan Shopee: "dibayar", "diterima", atau "terkirim" saja belum berarti selesai.
        let selesai =
            #"\b(berhasil|sukses|successful)\b|\b(udah|sudah|telah) (kami |kamu )?(di|ter|me)?(bayar|kirim|terima|masuk|transfer|potong|debet|kembali)"#
        guard punyaChat(app) else {
            // Kata yang juga dipakai iklan hanya sah sekalimat dengan kata transaksi.
            let transaksi = #"\b(pembayaran|transfer|transaksi|dana|refund)\b"#
            let lemah = #"\b(disetujui|dipakai|kembali|terima(?! kasih)|cair)\b"#
            let sekalimat = #"(?:[^.!?\n]|\.(?=\d))*"#
            return teks.memuat(
                selesai + "|" + Pembaca.sudahJalan + #"|\b(diterima|terkirim)\b|\b(kamu|anda) terima (rp|idr) ?[\d.,]+ dari\b"#
                    + #"|\b(telah|sudah|udah|didebet|didebit|dikredit|dipotong|terpotong|received|sent|paid|debited|credited|succeeded)\b"#
                    + #"|\b(masuk|keluar|berkurang|bertambah|nambah|terisi|terpakai|mendarat|lunas|menerima|mengirim|dikirimi|nransfer|kembalikan)\b"#
                    + #"|\bincoming transfer\b|\bbaru (saja|aja) (bayar|membayar|transfer|mentransfer|kirim|mengirim|terima|menerima|beli|membeli|belanja|tarik|setor|isi)\b"#
                    + #"|\bkamu (belanja(?= rp)|bayar|jadi beli|(dapat|dapet) (bunga|rp ?[\d.,]+ dari))\b|\banda melakukan (pembelian|pembayaran)\b"#
                    + #"|\b(transaksi|pembayaran|transfer) (debit|kredit)\b|(^|[.!?\n] *)(debit|kredit) (sebesar )?(rp|idr) ?\d|(^|\s)[+-] ?rp ?\d"#
                    + "|" + transaksi + sekalimat + lemah + "|" + lemah + sekalimat + transaksi)
        }
        // "pak" dan "bu" hanya di awal kalimat: nama warung sering memuatnya.
        let chat =
            #"(^|[.!?] )(halo|hallo|hai|hi|dear|min|pak|bu)\b|\b(kak+|kakak|gan|sis|bang|mas|mbak|bro|om|tolong|aja|saya|sy|sdh|aku|chat|boss?|gue|gw|makasih|mohon|minta|blm)\b|\b(ya+|dong|kok)\b *([^\p{L}\p{N} ]|$)|\?|🙏"#
        return teks.memuat(selesai) && !teks.memuat(chat)
    }

    private static func sidikNotifikasi(_ judul: String, _ isi: String, _ app: String, _ tanggal: Date) -> String {
        let teks = [app, judul, isi, String(Int(tanggal.timeIntervalSince1970))].joined(separator: "\n")
        return SHA256.hash(data: Data(teks.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Isi notifikasi "Pencatatan … Berhasil": "−Rp 45.000 · Mandiri · Makan", atau "Rp 500.000 · Mandiri ke GoPay".
    public static func ringkasan(_ t: Transaksi) -> String {
        let pocket = t.pocket?.nama ?? ""
        if t.jenis == .transfer { return "\(Rupiah.teks(t.nominal)) · \(pocket) ke \(t.pocketTujuan?.nama ?? "")" }
        let tanda = t.jenis == .pengeluaran ? "−" : "+"
        return [tanda + Rupiah.teks(t.nominal), pocket, t.kategori?.namaTampil].compactMap { $0 }.joined(separator: " · ")
    }

    /// 1 Januari 2000. Daftar Periode berjalan bulan demi bulan, jadi tanggal yang terlalu jauh membuatnya macet.
    public static let tanggalAwal = Calendar.renzo.date(from: DateComponents(year: 2000, month: 1, day: 1))!

    /// Tanggal Transaksi: sejak `tanggalAwal` sampai sekarang. Dipakai juga oleh isian manual dan edit.
    public static func tanggalSah(_ tanggal: Date) -> Date { max(min(tanggal, .now), tanggalAwal) }

    /// Hasil baca screenshot atau struk. Screenshot: Pocket dari nama bank atau e-wallet di teks, kosong bila
    /// tidak ketemu atau lebih dari satu. Struk: Pocket terakhir dipakai. `nil` bila sudah tercatat.
    /// Gambar yang sama mengembalikan entri yang masih menunggu.
    @discardableResult
    public static func simpanDariGambar(
        _ hasil: HasilBaca, baris: [String], sumber: Sumber, _ context: ModelContext
    ) throws -> PerluDicek? {
        let sidik = sidikGambar(baris)
        if let menunggu = try context.fetch(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.sidikGambar == sidik }))
            .first
        {
            return menunggu
        }
        guard try context.fetchCount(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.sidikGambar == sidik })) == 0
        else { return nil }

        var pocket: Pocket?
        if sumber == .struk {
            let terakhir = try RenzoStore.pengaturan(context).pocketTerakhir
            pocket = try pocketAktif(context).first { $0.id == terakhir }
        } else {
            pocket = try pocketDiTeks(baris, context)
        }
        let baru = try simpanKePerluDicek(hasil, app: "", sumber: sumber, pocketCadangan: pocket, context)
        baru?.sidikGambar = sidik
        if let baru { try isiDariBills(baru, context) }
        try context.simpanAtauBatal()
        return baru
    }

    /// Sidik teks di gambar, tanpa jam di bilah status. Teksnya sendiri tidak disimpan.
    private static func sidikGambar(_ baris: [String]) -> String {
        let jamStatus = baris.first?.memuat(#"^\W*\d{1,2}[.:]\d{2}\b"#) == true
        let isi = baris.dropFirst(jamStatus ? 1 : 0).joined(separator: "\n")
        return SHA256.hash(data: Data(isi.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Baris tujuan tidak ikut dicari, karena menyebut bank penerima.
    private static func pocketDiTeks(_ baris: [String], _ context: ModelContext) throws -> Pocket? {
        let teks = baris.filter { !$0.memuat(#"^\W*(bank )?(tujuan|penerima|ke|nama penerima|merchant)\b"#) }
            .map { " " + NamaTeks.kata($0).joined(separator: " ") + " " }
        func disebut(_ nama: String) -> Bool {
            let kata = NamaTeks.kata(nama).joined(separator: " ")
            return !kata.isEmpty && teks.contains { $0.contains(" " + kata + " ") }
        }
        let aktif = try pocketAktif(context)
        // Nama app yang dicentang lebih pasti daripada nama Pocket.
        let lewatApp = try context.fetch(FetchDescriptor<AplikasiNotifikasi>()).filter { disebut($0.app) }
            .compactMap(\.pocket)
        let calon = lewatApp.isEmpty ? aktif.filter { $0.jenis != .tunai && disebut($0.nama) } : lewatApp
        return Set(calon.map(\.id)).count == 1 ? calon.first : nil
    }

    /// Untuk parameter `ingat` di `Pembaca.baca`.
    public static func ingatan(_ sidik: String, _ context: ModelContext) -> JenisTransaksi? {
        let cocok = FetchDescriptor<IngatanJenis>(predicate: #Predicate { $0.sidik == sidik })
        return (try? context.fetch(cocok))?.first?.jenis
    }

    /// `nil` bila judulnya bergantung pada Kategori (Pengeluaran tanpa nama).
    private static func judulPilihan(_ jenis: JenisTransaksi, _ nama: String?) -> String? {
        switch jenis {
        case .pengeluaran: nama.map { "Bayar " + JudulOtomatis.rapikan($0) }
        case .pemasukan: nama.map { "Transfer dari " + JudulOtomatis.rapikan($0) } ?? "Pemasukan"
        case .refund: nama.map { "Refund " + JudulOtomatis.rapikan($0) } ?? "Refund"
        case .transfer, .penyesuaian: "Transfer"
        }
    }

    private static func simpan(_ perluDicek: PerluDicek, app: String, _ pengirim: Pocket?, _ context: ModelContext) {
        context.insert(perluDicek)
        perluDicek.pengirim = pengirim?.id
        perluDicek.namaApp = String(app.prefix(NamaTeks.panjangMaksimum))
    }

    /// Shortcuts kadang gagal mengambil isi notifikasi. Satu kabar per app per 5 menit, hanya untuk app tercentang.
    public static func tandaiTidakTerbaca(app: String, tanggal: Date, _ context: ModelContext) throws {
        guard try !sambungan(app, context).isEmpty else { return }
        let isi = "Notifikasi \(app) tidak terbaca. Cek app-nya, lalu catat manual bila perlu."
        let sejak = tanggal - selangMirip
        let ada = try context.fetch(
            FetchDescriptor<Pemberitahuan>(predicate: #Predicate { $0.isi == isi && $0.tanggal > sejak }))
        guard ada.isEmpty else { return }
        context.insert(
            Pemberitahuan(jenis: .tidakTerbaca, judul: "Notifikasi Tidak Terbaca", isi: isi, tanggal: tanggal))
        try context.simpanAtauBatal()
    }

    /// shortcut: dikenali dari bentuknya, jadi judul ketikan yang persis "<Pocket> ke <Pocket>" ikut dianggap otomatis;
    /// perlu kolom penanda bila itu mengganggu.
    /// "Bayar <Kategori>" buatan Renzo. "Bayar Admin" milik biaya admin, tidak ikut Kategorinya.
    private static func judulKategori(_ judul: String, _ context: ModelContext) throws -> Bool {
        if judul == "Bayar Lainnya" { return true }
        guard judul != Pembaca.judulBiaya else { return false }
        return try context.fetch(FetchDescriptor<Kategori>())
            .contains { $0.jenis == .pengeluaran && judul == "Bayar \($0.namaTampil)" }
    }

    private static func judulPasanganPocket(_ judul: String, _ context: ModelContext) throws -> Bool {
        let nama = try context.fetch(FetchDescriptor<Pocket>()).map(\.nama)
        return nama.contains { dari in nama.contains { judul == "\(dari) ke \($0)" } }
    }

    /// Kategori yang ditinggalkan saat Jenis berpindah golongan. Cukup selama app hidup; tanpa kolom baru.
    private static let transferDitinggal = Mutex<[UUID: (UUID?, UUID?)]>([:])
    private static let kategoriDitinggal = Mutex<[UUID: [JenisKategori: UUID]]>([:])

    /// Jenis dipilih atau dibetulkan pemilik. Isian yang tidak berlaku untuk jenis baru dikosongkan.
    /// Pocket yang sudah ada jadi sisi asal; untuk Transfer yang uangnya masuk, tukar lewat baris Dari dan Ke.
    /// Kategori yang dipilih di popup. Kategori dengan satu sub langsung terisi sub-nya, dan Judul buatan Renzo ikut.
    public static func pilihKategori(_ kategori: Kategori, untuk perluDicek: PerluDicek, _ context: ModelContext) throws {
        let dipilih = kategori.subAktif.count == 1 ? kategori.subAktif[0] : kategori
        if perluDicek.jenis == .pengeluaran, perluDicek.namaTerbaca == nil,
            try judulKategori(perluDicek.judul, context)
        {
            perluDicek.judul = "Bayar " + dipilih.namaTampil
        }
        perluDicek.kategori = dipilih
        if let bills = try billsCocok(perluDicek, context) {
            perluDicek.judul = "Bayar " + bills.nama
        } else {
            try lepasJudulBills(perluDicek, context)
        }
        try context.simpanAtauBatal()
    }

    public static func ubahJenis(_ perluDicek: PerluDicek, menjadi jenis: JenisTransaksi, _ context: ModelContext) throws {
        // Judul yang sudah diubah pemilik tidak ditimpa.
        let nama = perluDicek.namaTerbaca
        var otomatis = ["", nama, judulPilihan(perluDicek.jenis, nama)].contains(perluDicek.judul)
        if !otomatis { otomatis = try judulPasanganPocket(perluDicek.judul, context) }
        // Tanpa nama, "Bayar <Kategori>" buatan Renzo; Kategorinya bisa sudah diganti sesudah judul dibuat.
        if !otomatis, nama == nil { otomatis = try judulKategori(perluDicek.judul, context) }
        if perluDicek.belumPasti || jenis != perluDicek.jenis { perluDicek.jenisDipilih = true }
        perluDicek.belumPasti = false
        defer {
            if otomatis {
                perluDicek.judul = judulPilihan(jenis, nama)
                    ?? "Bayar \(perluDicek.kategori?.namaTampil ?? "Lainnya")"
                try? context.save()
            }
        }
        guard jenis != perluDicek.jenis else { return try context.simpanAtauBatal() }
        // Transfer yang uangnya masuk menyimpan Pocket pengirim notifikasi di tujuan.
        // App dengan beberapa Pocket: hanya pilihan sisi app yang dibawa, ke sisi app pada Jenis barunya.
        let masuk =
            perluDicek.pengirim == dipilihMasuk
            || perluDicek.jenis == .transfer && perluDicek.pengirim != nil
                && perluDicek.pengirim == perluDicek.pocketTujuan?.id
        let milik =
            masuk || perluDicek.pengirim == dipilihKeluar
            ? (masuk && perluDicek.jenis == .transfer ? perluDicek.pocketTujuan : perluDicek.pocket)
            : perluDicek.pocket ?? perluDicek.pocketTujuan
        let id = perluDicek.id
        if perluDicek.jenis == .transfer, jenis != .transfer {
            let sisi = (perluDicek.pocket?.id, perluDicek.pocketTujuan?.id)
            transferDitinggal.withLock { $0[id] = sisi }
        }
        let asli = jenis == .transfer ? transferDitinggal.withLock { $0[id] } : nil
        perluDicek.jenis = jenis
        perluDicek.pocket = masuk && jenis == .transfer ? nil : milik
        perluDicek.pocketTujuan = masuk && jenis == .transfer ? milik : nil
        // Kembali ke Transfer memulihkan kedua sisinya, selama sisi app-nya belum diganti.
        if let asli, milik?.id == asli.0 || milik?.id == asli.1 {
            let semua = try context.fetch(FetchDescriptor<Pocket>())
            perluDicek.pocket = semua.first { $0.id == asli.0 }
            perluDicek.pocketTujuan = semua.first { $0.id == asli.1 }
        }
        perluDicek.refundDari = nil
        // Transfer dan Refund tidak memakai Kategori: dibiarkan, supaya masih ada bila Jenisnya dikembalikan.
        if jenis == .pengeluaran || jenis == .pemasukan {
            let golongan: JenisKategori = jenis == .pemasukan ? .pemasukan : .pengeluaran
            let lama = perluDicek.kategori
            if lama?.jenis != golongan {
                let dulu = kategoriDitinggal.withLock { isi in
                    if let lama { isi[id, default: [:]][lama.jenis] = lama.id }
                    return isi[id]?[golongan]
                }
                perluDicek.kategori = try dulu.flatMap { d in
                    try context.fetch(FetchDescriptor<Kategori>(predicate: #Predicate { $0.id == d && !$0.dihapus })).first
                } ?? kategoriDisarankan(nama: nama, jenis: golongan, tebakan: nil, context)
            }
        }
        try context.simpanAtauBatal()
    }

    /// Kategori dari Transaksi terakhir dengan nama terbaca yang sama, lalu tebakan dari teks. Tidak tertebak berarti
    /// kosong; Kategori dengan lebih dari satu sub dibiarkan tanpa sub, untuk dipilih pemilik.
    public static func kategoriDisarankan(
        nama: String?, jenis: JenisKategori, tebakan: String?, _ context: ModelContext
    ) throws -> Kategori? {
        func isi(_ k: Kategori?) -> Kategori? {
            guard let k, k.subAktif.count == 1 else { return k }
            return k.subAktif[0]
        }
        if let nama {
            let terbaru = try context.fetch(
                FetchDescriptor<Transaksi>(
                    predicate: #Predicate { $0.namaTerbaca != nil }, sortBy: [SortDescriptor(\.tanggal, order: .reverse)]))
            if let kategori = terbaru.lazy.filter({ NamaTeks.sama($0.namaTerbaca!, nama) }).compactMap(\.kategori)
                .first(where: { $0.jenis == jenis && !$0.dihapus })
            {
                return isi(kategori)
            }
        }
        let semua = try context.fetch(FetchDescriptor<Kategori>()).filter { $0.jenis == jenis }
        // Biaya admin mengikuti tanda, walau sub-nya diganti nama atau dipindah.
        if tebakan == "Admin", jenis == .pengeluaran {
            let admin = semua.filter { $0.tanda == "admin" }
            if !admin.isEmpty {
                return try admin.first { !$0.dihapus } ?? KelolaKategori.penampung(jenis, context)
            }
        }
        let cocok = semua.filter { k in !k.dihapus && tebakan.map { NamaTeks.sama(k.nama, $0) } == true }
        let tertebak = cocok.first { $0.induk != nil } ?? cocok.first
        if tertebak == nil, tebakan == "Admin" { return try KelolaKategori.penampung(jenis, context) }
        return isi(tertebak)
    }

    /// Popup terisi dari Bills yang cocok: Kategori dan Judul. Dipanggil saat hasil baca dibuat dan sesudah Pocket-nya
    /// dipilih.
    public static func isiDariBills(_ p: PerluDicek, _ context: ModelContext) throws {
        if let bills = try billsMirip(p, context) {
            if bills.kategori?.bisaDipilih == true { p.kategori = bills.kategori }
            p.judul = "Bayar " + bills.nama
        } else {
            try lepasJudulBills(p, context)
        }
        try context.simpanAtauBatal()
    }

    // MARK: Konfirmasi

    /// Transaksi lain dengan nominal dan Pocket sama dalam selang 5 menit.
    public static func mirip(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Transaksi? {
        if let lunas = try miripBills(perluDicek, context) {
            sudahDiperingatkan.withLock { _ = $0.insert(perluDicek.id) }
            return lunas
        }
        if let berubah = try pasanganBerubah(perluDicek, context) {
            sudahDiperingatkan.withLock { _ = $0.insert(perluDicek.id) }
            return berubah
        }
        guard let nominal = perluDicek.nominal else { return nil }
        let pocket = [perluDicek.pocket, perluDicek.pocketTujuan].compactMap { $0?.id }
        // Transaksi yang berasal dari hasil baca ini sendiri bukan Mirip.
        let sendiri = perluDicek.id
        let diganti = try akanDiganti(perluDicek, context)?.id
        let dekat = try transaksi(nominal, dekat: perluDicek.tanggal, context).first { t in
            t.id != sendiri && t.id != diganti && t.jenis != .penyesuaian && [t.pocket, t.pocketTujuan].contains { $0.map { pocket.contains($0.id) } == true }
        }
        return dekat
    }

    /// Catatan "Sudah"/"Tandai lunas" yang notifikasinya baru datang: Pocket sama, lalu nominal persis dalam 7 hari,
    /// atau cocok seperti aturan popup. Tanpa ini pembayarannya tercatat dua kali.
    static func miripBills(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Transaksi? {
        guard perluDicek.jenis == .pengeluaran, let nominal = perluDicek.nominal, let pocket = perluDicek.pocket
        else { return nil }
        let chat = perluDicek.namaApp.map(punyaChat) == true
        let kalender = Calendar.renzo
        let tanggal = perluDicek.tanggal
        let hari = kalender.startOfDay(for: tanggal)
        // Sudah "Tandai lunas": notifikasinya bisa datang berhari-hari kemudian.
        let selang = TimeInterval(KelolaBills.selangCalon * 86_400)
        let id = perluDicek.id
        return try context.fetch(
            FetchDescriptor<Transaksi>(
                predicate: #Predicate { $0.jatuhTempoDibayar != nil }, sortBy: [SortDescriptor(\.tanggal)])
        ).first { t in
            guard t.id != id, lunasBelumDicocokkan(t), t.pocket === pocket, let bills = t.bills,
                let tempo = t.jatuhTempoDibayar
            else { return false }
            if t.nominal == nominal, [t.tanggal, tempo].contains(where: { abs($0.timeIntervalSince(tanggal)) <= selang }) {
                return true
            }
            let jarak = kalender.dateComponents([.day], from: kalender.startOfDay(for: tempo), to: hari).day!
            return !chat && (-KelolaBills.sebelumTempo...KelolaBills.sesudahTempo).contains(jarak)
                && KelolaBills.cocokIsi(bills, nominal, nama: perluDicek.namaTerbaca, chat: false)
        }
    }

    /// Bills yang akan dilunasi bila kartu ini dikonfirmasi. Kategori yang diganti pemilik jadi beda dengan milik
    /// Bills berarti bukan pembayaran Bills itu.
    public static func billsCocok(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Bills? {
        try billsMirip(perluDicek, context).flatMap { KelolaBills.bedaKategori(perluDicek.kategori, $0) ? nil : $0 }
    }

    /// Sama, sebelum Kategorinya diperhitungkan: yang mengisi popup.
    private static func billsMirip(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Bills? {
        guard perluDicek.jenis == .pengeluaran, let nominal = perluDicek.nominal, let pocket = perluDicek.pocket,
            perluDicek.sidikGambar?.hasPrefix(tandaBukanBayar) != true, try miripBills(perluDicek, context) == nil
        else { return nil }
        return try KelolaBills.cocok(
            nominal, pocket, perluDicek.tanggal, nama: perluDicek.namaTerbaca,
            chat: perluDicek.namaApp.map(punyaChat) == true, context)?.0
    }

    /// Judul "Bayar <Bills>" tidak tinggal pada kartu yang bukan pembayaran Bills itu lagi: kembali ke hasil baca.
    private static func lepasJudulBills(_ p: PerluDicek, _ context: ModelContext) throws {
        guard p.jenis == .pengeluaran,
            try context.fetch(FetchDescriptor<Bills>()).contains(where: { p.judul == "Bayar " + $0.nama })
        else { return }
        p.judul = judulPilihan(.pengeluaran, p.namaTerbaca) ?? "Bayar " + (p.kategori?.namaTampil ?? "Lainnya")
    }

    /// Catatan "Sudah"/"Tandai lunas" yang nominalnya bisa diganti ke nominal notifikasi ini. Ada isinya: popup
    /// "Mirip" bertombol utama "Sama, ganti" (`gantiNominal`) dan "Beda, simpan" (`konfirmasi`).
    public static func nominalDiganti(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Transaksi? {
        guard perluDicek.namaApp.map(punyaChat) != true, let t = try miripBills(perluDicek, context),
            t.jejakOtomatis == tandaLunas, let nominal = perluDicek.nominal, t.nominal != nominal,
            (totalRefund(t)...Rupiah.maksimum).contains(nominal), nominal > 0
        else { return nil }
        return t
    }

    /// "Sama, ganti": catatan, penyeimbangnya, dan nominal Bills mengikuti notifikasi; hasil bacanya dibuang.
    /// `nil` bila keadaannya sudah berubah; tidak ada yang diubah.
    @discardableResult
    public static func gantiNominal(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Transaksi? {
        guard let t = try nominalDiganti(perluDicek, context), let bills = t.bills, let nominal = perluDicek.nominal
        else { return nil }
        if bills.nominal != nominal { (t.nominalBillsSebelum, bills.nominal) = (bills.nominal, nominal) }
        t.nominal = nominal
        KelolaBills.penyeimbang(t)?.nominal = nominal
        t.namaTerbaca = t.namaTerbaca ?? perluDicek.namaTerbaca
        KelolaBills.ingat(perluDicek.namaTerbaca, bills)
        t.jejakOtomatis = dicocokkan
        let id = perluDicek.id
        context.delete(perluDicek)
        try context.simpanAtauBatal()
        PengenalPocket.selesai(id)
        return t
    }

    /// Hasil baca serupa yang lebih dulu menunggu (nominal dan Pocket sama, selang 5 menit): yang datang belakangan
    /// tampil sebagai Mirip, tidak tercatat otomatis dan tidak dibuang.
    public static func miripMenunggu(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> PerluDicek? {
        guard let nominal = perluDicek.nominal else { return nil }
        let pocket = Set([perluDicek.pocket, perluDicek.pocketTujuan].compactMap { $0?.id })
        return try context.fetch(FetchDescriptor<PerluDicek>(sortBy: [SortDescriptor(\.dibuat)])).first { p in
            p !== perluDicek && p.dibuat < perluDicek.dibuat && p.id != perluDicek.gantikan && p.gantikan != perluDicek.id
                && p.indukBiaya == nil && perluDicek.indukBiaya != p.id && p.judul != Pembaca.judulBiaya
                && p.nominal == nominal && p.jenis == perluDicek.jenis
                && abs(p.tanggal.timeIntervalSince(perluDicek.tanggal)) <= selangMirip
                // Salah satunya belum ber-Pocket (app dengan beberapa Pocket): app yang sama sudah cukup.
                && (pocket.isEmpty || p.pocket == nil && p.pocketTujuan == nil
                    ? p.namaApp == perluDicek.namaApp
                    : [p.pocket, p.pocketTujuan].contains { $0.map { pocket.contains($0.id) } == true })
        }
    }

    /// Catatan pasangan Transfer yang sudah diubah pemiliknya sehingga tidak bisa digantikan.
    private static func pasanganBerubah(_ p: PerluDicek, _ context: ModelContext) throws -> Transaksi? {
        guard p.jenis == .transfer, let lama = p.gantikan, let nominal = p.nominal, let dari = p.pocket,
            let ke = p.pocketTujuan, try !masihPasangan(lama, nominal, dari, ke, context)
        else { return nil }
        return try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == lama })).first
    }

    /// Kartu yang sudah menampilkan peringatan pasangan berubah. Cukup di memori: diperingatkan lagi bila hilang.
    private static let sudahDiperingatkan = Mutex<Set<UUID>>([])

    /// Penanda di `jejakOtomatis`: catatan "Tandai lunas" sudah dipasangkan dengan notifikasinya.
    private static let dicocokkan = "dicocokkan"

    /// Penanda di `jejakOtomatis`: catatan buatan "Sudah"/"Tandai lunas", yang nominalnya boleh diganti "Sama".
    static let tandaLunas = "lunas"

    /// Pengeluaran buatan "Tandai lunas" (atau ketikan sendiri yang dipakai melunasi) yang notifikasinya belum ada.
    private static func lunasBelumDicocokkan(_ t: Transaksi) -> Bool {
        t.jenis == .pengeluaran && t.sumber == .manual && t.bills != nil && t.jatuhTempoDibayar != nil
            && (t.jejakOtomatis == nil || t.jejakOtomatis == tandaLunas)
    }

    /// Mencatat Transaksi dan menghapus barisnya dari Perlu dicek. Transaksi memakai id yang sama.
    @discardableResult
    public static func konfirmasi(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Transaksi {
        try konfirmasiGabung(perluDicek, context).transaksi
    }

    /// `menggantikan`: id catatan yang dilebur ke Transfer ini; notifikasi "Pencatatan … Berhasil"-nya perlu ditarik.
    /// `ingatPengenal`: `false` bila tidak dikonfirmasi pemilik, supaya tebakan tidak jadi ingatan.
    public static func konfirmasiGabung(_ perluDicek: PerluDicek, ingatPengenal: Bool = true, _ context: ModelContext)
        throws -> (transaksi: Transaksi, menggantikan: UUID?)
    {
        // Kartu yang sama bisa tampil di dua tempat; konfirmasi kedua tidak mencatat lagi.
        let id = perluDicek.id
        if let ada = try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })).first {
            return (ada, nil)
        }
        guard !perluDicek.belumPasti else { throw GalatCatat.jenisBelumPasti }
        guard let nominal = perluDicek.nominal, nominal > 0, nominal <= Rupiah.maksimum else { throw GalatCatat.nominalKosong }
        guard let pocket = perluDicek.pocket else { throw GalatCatat.pocketKosong }
        let jenis = perluDicek.jenis
        let tujuan = jenis == .transfer ? perluDicek.pocketTujuan : nil
        if jenis == .transfer, tujuan == nil || tujuan === pocket { throw GalatCatat.pocketTujuanKosong }
        let asal = jenis == .refund && perluDicek.refundDari?.jenis == .pengeluaran ? perluDicek.refundDari : nil
        if jenis == .refund, asal == nil { throw GalatCatat.pengeluaranAsalKosong }
        if let asal, nominal > asal.nominal - totalRefund(asal) {
            throw GalatCatat.refundMelebihi(sisa: max(asal.nominal - totalRefund(asal), 0))
        }
        let kategori = jenis == .refund ? asal?.kategori : jenis == .transfer ? nil : perluDicek.kategori
        if jenis == .pengeluaran || jenis == .pemasukan, kategori?.bisaDipilih != true { throw GalatCatat.kategoriKosong }

        // Judul "Dari ke Ke" dibuat saat kartu dibuat; Pocketnya bisa sudah diganti.
        // Kategori bisa diganti tanpa lewat `pilihKategori`: Judul Bills tetap tidak ikut tercatat.
        if try billsCocok(perluDicek, context) == nil, try billsMirip(perluDicek, context) != nil {
            try lepasJudulBills(perluDicek, context)
        }
        var judul = perluDicek.judul
        if jenis == .pengeluaran, perluDicek.namaTerbaca == nil, let kategori, try judulKategori(judul, context) {
            judul = "Bayar " + kategori.namaTampil
        }
        if jenis == .transfer, try judul == "Transfer" || judulPasanganPocket(judul, context) {
            judul = tujuan.map { "\(pocket.nama) ke \($0.nama)" } ?? "Transfer"
        }
        // Tidak disimpan diam-diam: peringatkan dulu (QA 141). Yang punya Refund atau Bills tidak bisa digantikan,
        // jadi Transfer akan menghitung uangnya dua kali (QA 142).
        if let berubah = try pasanganBerubah(perluDicek, context) {
            if !berubah.refund.isEmpty || berubah.bills != nil { throw GalatCatat.pasanganTerikat }
            if sudahDiperingatkan.withLock({ $0.insert(perluDicek.id).inserted }) { throw GalatCatat.pasanganBerubah }
        }
        // "Sudah" bisa ditekan selagi popup menunggu: diperingatkan dulu, tidak dicatat dua kali.
        let lunas = try miripBills(perluDicek, context)
        if lunas != nil, sudahDiperingatkan.withLock({ $0.insert(perluDicek.id).inserted }) {
            throw GalatCatat.miripBills
        }
        let lama = try akanDiganti(perluDicek, context)
        // Biaya admin ikut dalam simpan yang sama, dari Pocket yang dipilih. Yang Mirip tetap menunggu sendiri.
        if jenis == .pengeluaran || jenis == .transfer, let anak = try biaya(perluDicek, context),
            let n = anak.nominal, n > 0, n <= Rupiah.maksimum
        {
            anak.pocket = pocket
            if try !biayaSudahTercatat(n, pocket, anak.tanggal, context) { try catatBiaya(anak, n, pocket, context) }
        }
        let transaksi = Transaksi(
            jenis: jenis, nominal: nominal,
            judul: judul, tanggal: tanggalSah(perluDicek.tanggal), pocket: pocket,
            pocketTujuan: tujuan, kategori: kategori, namaTerbaca: perluDicek.namaTerbaca, refundDari: asal,
            sumber: perluDicek.sumber)
        transaksi.id = perluDicek.id
        transaksi.sidikGambar = perluDicek.sidikGambar
        context.insert(transaksi)
        transaksi.pengirim = pengirim(perluDicek)
        if perluDicek.pengirim == nil, perluDicek.sumber == .notifikasi, let app = perluDicek.namaApp, !app.isEmpty,
            try self.sambungan(app, context).isEmpty
        {
            // Pada Transfer belum tentu sisi "Dari": diingat hanya Pocket yang namanya cocok dengan app.
            let kata = Set(NamaTeks.kata(app))
            let milik =
                jenis != .transfer
                ? pocket : [pocket, tujuan].compactMap { $0 }.first { !kata.isDisjoint(with: NamaTeks.kata($0.nama)) }
            if let milik, milik.jenis != .tunai {
                context.insert(AplikasiNotifikasi(namaApp: AplikasiDidukung.cocokkan(app) ?? app, pocket: milik))
            }
        }
        if perluDicek.jenisDipilih, let sidik = perluDicek.sidik {
            // Pilihan terbaru menimpa yang lama (sidik unik).
            context.insert(IngatanJenis(sidik: sidik, jenis: jenis))
        }
        // Di atas catatan lunas yang mirip, ini "Beda, simpan": Pengeluaran biasa, tanpa kaitan ke Bills.
        if lunas == nil, perluDicek.sidikGambar?.hasPrefix(tandaBukanBayar) != true {
            try KelolaBills.hubungkan(transaksi, chat: perluDicek.namaApp.map(punyaChat) == true, context)
        }
        var digantikan: UUID?
        if jenis == .transfer, let diganti = perluDicek.gantikan, let tujuan,
            try masihPasangan(diganti, nominal, pocket, tujuan, context)
        {
            try hapus(diganti, context)
            transaksi.notifikasiDibuang = true
            digantikan = diganti
        }
        context.delete(perluDicek)
        let billsDikonfirmasi = transaksi.bills?.id
        if jenis == .transfer, !transaksi.notifikasiDibuang, let tujuan,
            let kartu = try pasanganDiPerluDicek(
                nominal, transaksi.tanggal, pengirim: transaksi.pengirim, pocket, tujuan, kecuali: perluDicek, context)
        {
            context.delete(kartu)
            transaksi.notifikasiDibuang = true
        }
        // Termasuk kartu yang Jenisnya diubah pemilik jadi Transfer: kartu biasa di sisi lain ikut dibersihkan.
        if jenis == .transfer, !transaksi.notifikasiDibuang, let tujuan,
            let kartu = try kartuSisiLain(perluDicek, transaksi, pocket, tujuan, context)
        {
            context.delete(kartu)
            transaksi.notifikasiDibuang = true
        }
        if let lama, lama.id != digantikan {
            digantikan = lama.id
            context.delete(lama)
            transaksi.notifikasiDibuang = true
        }
        // Tercatat lewat kartu: ditandai juga, supaya editan pemilik sesudahnya dikenali.
        transaksi.jejakOtomatis = tandaKartu + jejak(transaksi)
        try context.simpanAtauBatal()
        // Pemilik sudah mengonfirmasi pembayaran Bills ini lagi.
        if let billsDikonfirmasi { PengenalPocket.tanyaDulu(billsDikonfirmasi, false) }
        if let tunggu = PengenalPocket.selesai(id), ingatPengenal,
            let milik = tunggu.masuk && jenis == .transfer ? tujuan : pocket
        {
            PengenalPocket.ingat(tunggu.pengenal, app: tunggu.app, milik)
        }
        return (transaksi, digantikan)
    }

    /// Biaya yang disebut bersama transaksinya pasti nyata. Ditahan hanya bila di dekatnya ada catatan biaya
    /// senominal yang berdiri sendiri (sub bertanda admin, atau notifikasi biaya terpisah); Pengeluaran biasa yang
    /// kebetulan senominal tidak menahan, begitu juga biaya milik transaksi lain.
    private static func biayaSudahTercatat(_ nominal: Int, _ pocket: Pocket, _ tanggal: Date, _ context: ModelContext)
        throws -> Bool
    {
        try transaksi(nominal, dekat: tanggal, context).contains {
            $0.jenis == .pengeluaran && $0.pocket === pocket && $0.sidikGambar?.hasPrefix(tandaBiaya) != true
                && ($0.kategori?.tanda == "admin" || $0.judul == Pembaca.judulBiaya)
        }
    }

    private static func catatBiaya(_ anak: PerluDicek, _ nominal: Int, _ pocket: Pocket, _ context: ModelContext) throws {
        let kategori = try anak.kategori ?? KelolaKategori.penampung(.pengeluaran, context)
        let t = Transaksi(
            jenis: .pengeluaran, nominal: nominal, judul: anak.judul, tanggal: tanggalSah(anak.tanggal),
            pocket: pocket, kategori: kategori, sumber: anak.sumber)
        t.id = anak.id
        t.sidikGambar = tandaBiaya + (anak.indukBiaya?.uuidString ?? "")
        context.insert(t)
        t.jejakOtomatis = tandaKartu + jejak(t)
        context.delete(anak)
    }

    // MARK: Refund

    /// Dipanggil sesudah Transaksi diubah, sebelum disimpan: penyeimbang mengikuti nominal dan Pocket-nya.
    public static func samakanPenyeimbang(_ t: Transaksi) {
        guard let penyeimbang = KelolaBills.penyeimbang(t) else { return }
        penyeimbang.nominal = t.nominal
        penyeimbang.pocket = t.pocket
    }

    public static func totalRefund(_ pengeluaran: Transaksi) -> Int { pengeluaran.refund.reduce(0) { $0 + $1.nominal } }

    /// Dipanggil sebelum mengubah Transaksi yang sudah tercatat.
    public static func periksaUbah(_ t: Transaksi, jenis: JenisTransaksi, nominal: Int) throws {
        if t.kompensasi != nil && jenis != .pengeluaran
            || t.modelContext.map({ KelolaBills.pembayaran(penyeimbang: t, $0) != nil }) == true
        {
            throw GalatCatat.penyeimbang
        }
        let minimal = totalRefund(t)
        if minimal > 0, jenis != .pengeluaran || nominal < minimal { throw GalatCatat.dibawahRefund(minimal: minimal) }
        // Bukan Pengeluaran lagi: Refund yang masih menunggu dilepas, ikut tersimpan bersama editnya.
        if jenis != .pengeluaran { for menunggu in t.perluDicekRefund { menunggu.refundDari = nil } }
    }

    /// Menghapus Transaksi beserta Refund-nya dalam satu simpan. Hasilnya id yang terhapus, untuk menarik
    /// notifikasinya.
    public static func hapusTransaksi(_ t: Transaksi, _ context: ModelContext) throws -> [UUID] {
        if KelolaBills.pembayaran(penyeimbang: t, context) != nil { throw GalatCatat.penyeimbang }
        let semua = t.refund + [t] + [KelolaBills.penyeimbang(t)].compactMap { $0 }
        let id = semua.map(\.id)
        let urungan = Urungan.transaksi(semua)
        // Pembayaran Bills dihapus: berikutnya bertanya dulu. Tidak bergantung jejak, yang hilang bila diedit atau
        // dipulihkan dari cadangan. Undo tidak mencabutnya, karena tandanya bisa berasal dari koreksi lain.
        let keliru = t.bills?.id
        semua.forEach(context.delete)
        try context.simpanAtauBatal()
        if let keliru { PengenalPocket.tanyaDulu(keliru, true) }
        Urungan.terakhir = urungan
        return id
    }

    /// "Sama, lewati" di kartu Mirip transaksi, atau hapus dari Perlu dicek.
    public static func lewati(_ perluDicek: PerluDicek, _ context: ModelContext) throws {
        // "Sama, lewati" pada catatan "Tandai lunas": sudah dicocokkan, notifikasi berikutnya tidak ditahan lagi.
        let mirip = try mirip(perluDicek, context)
        // Dihapus pemilik: biayanya ikut. Pada "Sama, lewati" biayanya dibiarkan, karena belum tentu sudah tercatat.
        let anak = mirip == nil ? try biaya(perluDicek, context) : nil
        let id = perluDicek.id
        let tunggu = PengenalPocket.selesai(id)
        let urungan = Urungan.hasilBaca([perluDicek] + [anak].compactMap { $0 }, mirip: mirip, tunggu: tunggu)
        if let mirip, lunasBelumDicocokkan(mirip) { mirip.jejakOtomatis = dicocokkan }
        if let anak { context.delete(anak) }
        context.delete(perluDicek)
        try context.simpanAtauBatal()
        Urungan.terakhir = urungan
    }

    // MARK: Pasangan Transfer

    /// Catatan tanpa nama yang tercatat otomatis, belum diedit, di salah satu sisi Transfer selain sisi pengirimnya:
    /// uang yang sama, dikabarkan app lain. Lebih dari satu calon di satu Pocket berarti tidak digabung.
    private static func sepihak(
        _ nominal: Int, _ tanggal: Date, _ dari: Pocket, _ ke: Pocket, pengirim: UUID?, _ context: ModelContext
    ) throws -> Transaksi? {
        let dekat = try transaksi(nominal, dekat: tanggal, context)
        for (sisi, arah) in [(dari, JenisTransaksi.pengeluaran), (ke, .pemasukan)] where sisi.id != pengirim {
            let calon = dekat.filter { t in
                t.jenis == arah && t.pocket === sisi && t.sumber == .notifikasi && t.namaTerbaca == nil
                    && t.judul != Pembaca.judulBiaya && t.bills == nil && t.refund.isEmpty
                    // Yang dikonfirmasi lewat kartu juga boleh, tetapi penggantinya selalu lewat kartu.
                    && (t.jejakOtomatis == jejak(t) || t.jejakOtomatis == tandaKartu + jejak(t))
            }
            if calon.count == 1 { return calon[0] }
        }
        return nil
    }

    /// Punya Refund, atau tercatat dari hasil baca lalu diubah pemiliknya: tidak boleh dihapus oleh notifikasi lain.
    private static func dilindungi(_ t: Transaksi) -> Bool {
        !t.refund.isEmpty || t.kompensasi != nil || t.jejakOtomatis.map { $0 != jejak(t) && $0 != tandaKartu + jejak(t) } == true
    }

    /// Awalan jejak Transaksi yang dikonfirmasi pemilik: tidak pernah dihapus tanpa kartu.
    private static let tandaKartu = "kartu\n"
    /// Di `sidikGambar` biaya admin yang tercatat bersama induknya.
    private static let tandaBiaya = "biaya\n"
    /// Di depan `sidikGambar`: teks notifikasinya menyebut autodebet atau tagihan.
    private static let tandaAutodebet = "autodebet\n"
    /// Di depan `sidikGambar`: teksnya bukan bukti pembayaran, jadi tidak melunasi Bills.
    private static let tandaBukanBayar = "bukanbayar\n"
    /// Di depan `sidikGambar`: belanja, tagihan, atau uang masuk yang bukan pindahan; tidak dipasangkan jadi Transfer.
    private static let tandaBukanPindah = "belanja\n"

    /// Cadangan tidak membawa jejak, jadi catatan hasil baca yang dipulihkan bisa saja pernah diedit:
    /// hanya boleh digantikan lewat kartu.
    static func tandaiDipulihkan(_ t: Transaksi) { t.jejakOtomatis = tandaKartu + jejak(t) }

    private static func jejak(_ t: Transaksi) -> String {
        [
            t.jenis.rawValue, String(t.nominal), t.judul, t.pocket?.id.uuidString ?? "",
            t.kategori?.id.uuidString ?? "", String(t.tanggal.timeIntervalSince1970),
        ].joined(separator: "\n")
    }

    /// Satu Transfer membuang paling banyak satu notifikasi, mulai dari Transfer paling lama. Nominal dan waktu
    /// saja tidak cukup: arah uang, Pocket, dan lawannya harus cocok, dan pengirimnya Pocket yang lain.
    /// Bila ragu, hasil bacanya disimpan dan tampil sebagai Mirip transaksi.
    private static func buangPasanganTransfer(
        _ nominal: Int, _ pocket: Pocket, masuk: Bool, lawan: Pocket?, tanpaNama: Bool,
        belanjaTanpaNama: Bool, _ tanggal: Date,
        _ context: ModelContext
    ) throws -> Bool {
        let cocok = try transaksi(nominal, dekat: tanggal, context).first { t in
            guard t.jenis == .transfer, !t.notifikasiDibuang, t.pengirim != pocket.id,
                (masuk ? t.pocketTujuan : t.pocket)?.id == pocket.id
            else { return false }
            // Belanja atau pemasukan tanpa nama tidak dibuang oleh Transfer yang diketik sendiri.
            guard let lawan else { return tanpaNama || (belanjaTanpaNama && t.sumber != .manual) }
            return (masuk ? t.pocket : t.pocketTujuan)?.id == lawan.id
        }
        guard let cocok else { return false }
        cocok.notifikasiDibuang = true
        return true
    }

    /// Kedua app biasanya mengirim notifikasi hampir bersamaan, jadi pasangannya bisa sudah menunggu di Perlu dicek.
    private static func pasanganDiPerluDicek(
        _ nominal: Int, _ tanggal: Date, pengirim asal: UUID?, _ dari: Pocket, _ ke: Pocket, kecuali sendiri: PerluDicek,
        _ context: ModelContext
    ) throws -> PerluDicek? {
        try context.fetch(FetchDescriptor<PerluDicek>(sortBy: [SortDescriptor(\.tanggal)])).first { p in
            guard p !== sendiri, p.sumber == .notifikasi, p.nominal == nominal, p.jenis == .transfer,
                abs(p.tanggal.timeIntervalSince(tanggal)) <= selangMirip,
                p.pengirim != nil
            else { return false }
            let masuk = p.pengirim == dipilihMasuk || p.pengirim == p.pocketTujuan?.id
            // Kartu app dengan beberapa Pocket belum tentu sudah punya Pocket sisinya: cukup bila sisi lawannya cocok.
            let belumDipilih = self.pengirim(p) == nil
            let sisi = self.pengirim(p) ?? (masuk ? ke : dari).id
            guard sisi != asal, sisi == (masuk ? ke : dari).id else { return false }
            let lawan = masuk ? p.pocket : p.pocketTujuan
            return lawan == nil ? !belumDipilih && p.namaTerbaca == nil : lawan?.id == (masuk ? dari : ke).id
        }
    }

    /// Kartu uang keluar atau masuk di sisi lain Transfer yang baru dikonfirmasi, hanya bila calonnya tepat satu.
    private static func kartuSisiLain(
        _ sendiri: PerluDicek, _ t: Transaksi, _ dari: Pocket, _ ke: Pocket, _ context: ModelContext
    ) throws -> PerluDicek? {
        guard sendiri.sumber == .notifikasi, let app = sendiri.namaApp else { return nil }
        let semua = try context.fetch(FetchDescriptor<PerluDicek>())
        let terpakai = Set(semua.filter { $0 !== sendiri && $0.jenis == .transfer }.compactMap(\.gantikan))
        let calon = try semua.filter { p in
            guard p !== sendiri, p.sumber == .notifikasi, p.nominal == t.nominal,
                abs(p.tanggal.timeIntervalSince(t.tanggal)) <= selangMirip, let lain = p.namaApp,
                try !samaApp(app, lain, context)
            else { return false }
            // Kembarannya: sudah Transfer juga, Dari dan Ke sama.
            if p.jenis == .transfer { return p.pocket === dari && p.pocketTujuan === ke }
            // Kartu biasa hanya bila Transfernya pilihan pemilik, dan di sisi yang berlawanan dengan app-nya.
            guard sendiri.jenisDipilih, t.pengirim == dari.id || t.pengirim == ke.id else { return false }
            let (arah, sisi) = t.pengirim == dari.id ? (JenisTransaksi.pemasukan, ke) : (.pengeluaran, dari)
            guard p.jenis == arah, !p.belumPasti, p.judul != Pembaca.judulBiaya, bolehPasang(p.sidikGambar),
                !terpakai.contains(p.id), try billsCocok(p, context) == nil
            else { return false }
            if let pocket = p.pocket { return pocket === sisi }
            return try sambungan(lain, context).contains { $0.pocket === sisi }
        }
        return calon.count == 1 ? calon[0] : nil
    }

    /// Transfer dari app lain yang masih menunggu, kedua Pocket-nya jelas, dan belum menggabungkan apa pun.
    private static func transferMenunggu(
        _ nominal: Int, _ pocket: Pocket, masuk: Bool, _ tanggal: Date, _ context: ModelContext
    ) throws -> PerluDicek? {
        try context.fetch(FetchDescriptor<PerluDicek>(sortBy: [SortDescriptor(\.tanggal)])).first { p in
            p.jenis == .transfer && p.sumber == .notifikasi && p.gantikan == nil && p.nominal == nominal
                && abs(p.tanggal.timeIntervalSince(tanggal)) <= selangMirip && p.pengirim != pocket.id
                && p.pocket != nil && p.pocketTujuan != nil && (masuk ? p.pocketTujuan : p.pocket) === pocket
        }
    }

    /// Hasil baca tanpa nama di sisi lain Transfer: masih menunggu, atau sudah dikonfirmasi.
    private static func pasanganTanpaNama(
        _ nominal: Int, _ pocket: Pocket, arah: JenisTransaksi, _ tanggal: Date, _ context: ModelContext
    ) throws -> UUID? {
        let menunggu = try context.fetch(FetchDescriptor<PerluDicek>(sortBy: [SortDescriptor(\.tanggal)]))
        let terpakai = Set(menunggu.filter { $0.jenis == .transfer }.compactMap(\.gantikan))
        if let p = menunggu.first(where: { p in
            p.jenis == arah && p.sumber == .notifikasi && p.namaTerbaca == nil && p.judul != Pembaca.judulBiaya && p.nominal == nominal
                && abs(p.tanggal.timeIntervalSince(tanggal)) <= selangMirip && p.pocket === pocket
                && !terpakai.contains(p.id)
        }) {
            return p.id
        }
        return try transaksi(nominal, dekat: tanggal, context).first { t in
            t.jenis == arah && t.sumber == .notifikasi && t.namaTerbaca == nil && t.judul != Pembaca.judulBiaya && t.bills == nil && t.refund.isEmpty
                && t.pocket === pocket && !terpakai.contains(t.id)
        }?.id
    }

    /// Pemilik bisa mengubah salah satunya sesudah dipasangkan; yang tidak lagi cocok, ber-Refund, atau ber-Bills tidak
    /// dihapus.
    private static func masihPasangan(
        _ id: UUID, _ nominalTransfer: Int, _ dari: Pocket, _ ke: Pocket, _ context: ModelContext
    ) throws -> Bool {
        func cocok(_ jenis: JenisTransaksi, _ nominal: Int?, _ pocket: Pocket?) -> Bool {
            let sisi = jenis == .pengeluaran ? dari : ke
            return (jenis == .pengeluaran || jenis == .pemasukan) && nominal == nominalTransfer && pocket === sisi
        }
        if let p = try context.fetch(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.id == id })).first {
            if let pocket = p.pocket { return cocok(p.jenis, p.nominal, pocket) }
            let sisi = p.jenis == .pengeluaran ? dari : ke
            return try cocok(p.jenis, p.nominal, sisi)
                && sambungan(p.namaApp ?? "", context).contains { $0.pocket === sisi }
        }
        let t = try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })).first
        // Yang diedit tetap digantikan: kalau tidak, uang yang sama tercatat dua kali.
        return t.map { $0.refund.isEmpty && $0.bills == nil && cocok($0.jenis, $0.nominal, $0.pocket) } ?? false
    }

    // MARK: Transfer antar rekening sendiri

    /// Sisi keluar yang belanja atau tagihan, dan sisi masuk yang bukan pindahan uang sendiri.
    private static func bukanPindah(_ teks: String, _ hasil: HasilBaca) -> Bool {
        let pola =
            hasil.masuk
            ? #"\b(cashback|bunga|gaji|payroll|salary|interest|refund|pengembalian|dikembalikan)\b"#
            : #"\b(qris|merchant|belanja|pembelian|beli|dibeli|pembayaran|bayar|dibayar|membayar|tagihan|paid|payment|purchase)\b|"#
                + KelolaBills.polaAutodebet
        return teks.range(of: pola, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func bolehPasang(_ sidik: String?) -> Bool {
        sidik?.contains(tandaBukanPindah) != true
    }

    /// Catatan atau kartu notifikasi berlawanan arah di Pocket lain dengan nominal sama dalam 5 menit, hanya bila
    /// calonnya tepat satu.
    private static func pasanganAntarRekening(
        _ nominal: Int, _ nama: String?, _ pocket: Pocket?, app: String, arah: JenisTransaksi, _ tanggal: Date,
        _ context: ModelContext
    ) throws -> (id: UUID, pocket: Pocket?)? {
        // Sisi yang Pocket-nya belum diketahui boleh Pocket mana saja milik app itu.
        func boleh(_ p: Pocket?, _ app: String) throws -> Set<UUID> {
            if let p { return [p.id] }
            return Set(try sambungan(app, context).compactMap { $0.pocket?.id })
        }
        let sendiri = try boleh(pocket, app)
        let menunggu = try context.fetch(FetchDescriptor<PerluDicek>(sortBy: [SortDescriptor(\.tanggal)]))
        let terpakai = Set(menunggu.filter { $0.jenis == .transfer }.compactMap(\.gantikan))
        var calon: [(id: UUID, pocket: Pocket?, nama: String?)] = []
        for p in menunggu
        where p.sumber == .notifikasi && p.jenis == arah && !p.belumPasti && p.nominal == nominal
            && abs(p.tanggal.timeIntervalSince(tanggal)) <= selangMirip && p.judul != Pembaca.judulBiaya
            && bolehPasang(p.sidikGambar) && !terpakai.contains(p.id)
        {
            let lain = p.pocket
            if let lain, let pocket {
                if lain !== pocket { calon.append((p.id, lain, p.namaTerbaca)) }
                continue
            }
            let appLain = p.namaApp ?? ""
            let pilihan = try boleh(lain, appLain)
            if try !samaApp(app, appLain, context), !sendiri.isEmpty, !pilihan.isEmpty,
                sendiri.union(pilihan).count > 1
            {
                calon.append((p.id, lain, p.namaTerbaca))
            }
        }
        for t in try transaksi(nominal, dekat: tanggal, context)
        where t.sumber == .notifikasi && t.jenis == arah && t.bills == nil && t.refund.isEmpty
            && t.judul != Pembaca.judulBiaya && bolehPasang(t.sidikGambar) && !terpakai.contains(t.id)
        {
            // Catatan tidak menyimpan app-nya: bila sisi ini belum diketahui, Pocket milik app ini dianggap app sama.
            if let lain = t.pocket, pocket.map({ lain !== $0 }) ?? (!sendiri.isEmpty && !sendiri.contains(lain.id)) {
                calon.append((t.id, lain, t.namaTerbaca))
            }
        }
        guard calon.count == 1, let satu = calon.first else { return nil }
        // Uang keluar dengan nama Bills adalah pembayaran, bukan pindahan.
        if let keluar = arah == .pemasukan ? nama : satu.nama,
            try context.fetch(FetchDescriptor<Bills>()).contains(where: { NamaTeks.sama($0.nama, keluar) })
        {
            return nil
        }
        return (satu.id, satu.pocket)
    }

    private static func hapus(_ id: UUID, _ context: ModelContext) throws {
        for p in try context.fetch(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.id == id })) {
            context.delete(p)
        }
        for t in try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })) {
            context.delete(t)
        }
    }

    // MARK: Pencarian

    /// Pocket yang dimaksud nama bank atau e-wallet: nama persis, lalu awal kata nama Pocket, lalu nama app yang
    /// tersambung. Tingkat pertama yang ada isinya dipakai; lebih dari satu berarti tidak ditebak. Untuk merek app,
    /// awal nama hanya sah bila Pocket-nya tersambung ke app itu: "DANA" bukan "Dana Darurat". Dua Pocket berawalan
    /// sama tetap dipilih pemilik. `ragu`: tetap Transfer.
    private static func calonLawan(_ nama: String, _ lain: [Pocket], _ context: ModelContext) throws
        -> (calon: [Pocket], ragu: Bool)
    {
        let persis = lain.filter { NamaTeks.sama($0.nama, nama) }
        let kata = NamaTeks.kata(nama)
        if !persis.isEmpty || kata.isEmpty { return (persis, persis.count > 1) }
        let dicari = " " + kata.joined(separator: " ") + " "
        func memuat(_ app: String) -> Bool { (" " + NamaTeks.kata(app).joined(separator: " ") + " ").contains(dicari) }
        let apps = try context.fetch(FetchDescriptor<AplikasiNotifikasi>())
        var tersambung = Set(apps.filter { memuat($0.app) }.compactMap { $0.pocket?.id })
        // Dompet GoPay sering hanya tersambung ke app Gojek, ShopeePay ke app Shopee.
        if tersambung.isEmpty, let induk = ["gopay": "Gojek", "shopeepay": "Shopee"][kata.joined()] {
            tersambung = Set(
                apps.filter { NamaTeks.sama($0.app, induk) && $0.pocket?.jenis == .ewallet }.compactMap { $0.pocket?.id })
        }
        let awalan = lain.filter { NamaTeks.kata($0.nama).starts(with: kata) }
        let merek = AplikasiDidukung.semua.contains(where: memuat)
        var calon = merek ? awalan.filter { tersambung.contains($0.id) } : awalan
        if calon.isEmpty { calon = lain.filter { tersambung.contains($0.id) } }
        return (calon, awalan.count > 1 || calon.count > 1 || calon.isEmpty && !awalan.isEmpty)
    }

    /// Refund dipasangkan otomatis hanya bila nama dan nominal sama persis dan calonnya tepat satu.
    private static func pengeluaranAsal(_ hasil: HasilBaca, _ context: ModelContext) throws -> Transaksi? {
        guard let nominal = hasil.nominal, let nama = hasil.namaTerbaca else { return nil }
        let calon = try context.fetch(
            FetchDescriptor<Transaksi>(predicate: #Predicate { $0.nominal == nominal })
        ).filter { t in
            t.jenis == .pengeluaran && t.tanggal <= hasil.tanggal && t.namaTerbaca.map { NamaTeks.sama($0, nama) } == true
                && t.refund.reduce(0) { $0 + $1.nominal } == 0
        }
        return calon.count == 1 ? calon[0] : nil
    }

    /// Dari yang paling lama.
    private static func transaksi(_ nominal: Int, dekat tanggal: Date, _ context: ModelContext) throws -> [Transaksi] {
        let (awal, akhir) = (tanggal - selangMirip, tanggal + selangMirip)
        return try context.fetch(
            FetchDescriptor<Transaksi>(
                predicate: #Predicate { $0.nominal == nominal && $0.tanggal >= awal && $0.tanggal <= akhir },
                sortBy: [SortDescriptor(\.tanggal)]))
    }

    private static func pocketAktif(_ context: ModelContext) throws -> [Pocket] {
        try context.fetch(FetchDescriptor<Pocket>(sortBy: [SortDescriptor(\.urutan)])).filter { !$0.disembunyikan }
    }

    /// "GoPay" atau "OVO Cash" di app-nya sendiri (juga GoPay di Gojek) bukan lawan transfer, kecuali ada
    /// Pocket lain yang namanya persis begitu.
    private static func menyebutDiri(_ nama: String, _ app: String, _ context: ModelContext) throws -> Bool {
        let diri = [app] + (["Gojek": "GoPay", "Shopee": "ShopeePay"][app].map { [$0] } ?? [])
        guard diri.contains(where: { NamaTeks.kata(nama).starts(with: NamaTeks.kata($0)) }) else { return false }
        return try diri.contains { NamaTeks.sama($0, nama) }
            || !pocketAktif(context).contains { NamaTeks.sama($0.nama, nama) }
    }

    private static func sambungan(_ app: String, _ context: ModelContext) throws -> [AplikasiNotifikasi] {
        let tercentang = try context.fetch(FetchDescriptor<AplikasiNotifikasi>())
        let nama = AplikasiDidukung.cocokkan(app, tambahan: tercentang.map(\.app))
        return tercentang.filter { $0.app == nama }
    }

    private static func samaApp(_ a: String, _ b: String, _ context: ModelContext) throws -> Bool {
        let tercentang = try context.fetch(FetchDescriptor<AplikasiNotifikasi>()).map(\.app)
        func baku(_ app: String) -> String { AplikasiDidukung.cocokkan(app, tambahan: tercentang) ?? app }
        return NamaTeks.sama(baku(a), baku(b))
    }

    /// `nil` bila app-nya tidak tersambung atau tersambung ke lebih dari satu Pocket.
    private static func pocket(app: String, _ context: ModelContext) throws -> Pocket? {
        let baris = try sambungan(app, context)
        return baris.count == 1 ? baris[0].pocket : nil
    }

    /// Pilihan Pocket untuk satu sisi kartu; `nil` berarti semua Pocket. Hanya sisi app yang tersambung ke
    /// beberapa Pocket yang dibatasi. `tujuan` untuk baris "Ke".
    public static func pocketBoleh(untuk perluDicek: PerluDicek, tujuan: Bool, _ context: ModelContext) throws
        -> [Pocket]?
    {
        let masuk = perluDicek.pengirim == dipilihMasuk
        // Sisi milik app pasangannya (kartunya masih menunggu tanpa Pocket) dibatasi ke Pocket app itu.
        if perluDicek.jenis == .transfer, let id = perluDicek.gantikan,
            let lain = try context.fetch(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.id == id })).first,
            lain.pocket == nil, tujuan == (lain.jenis == .pemasukan), let app = lain.namaApp
        {
            let boleh = try sambungan(app, context).compactMap(\.pocket).sorted { $0.urutan < $1.urutan }
            if !boleh.isEmpty { return boleh }
        }
        guard masuk || perluDicek.pengirim == dipilihKeluar, let app = perluDicek.namaApp,
            tujuan == (masuk && perluDicek.jenis == .transfer)
        else { return nil }
        let boleh = try sambungan(app, context).compactMap(\.pocket).sorted { $0.urutan < $1.urutan }
        return boleh.isEmpty ? nil : boleh
    }

    /// Penanda `pengirim` untuk app dengan beberapa Pocket: sisi yang dipilih pemilik, uang keluar atau masuk.
    private static let dipilihKeluar = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))
    private static let dipilihMasuk = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2))

    private static func pengirim(_ p: PerluDicek) -> UUID? {
        switch p.pengirim {
        case dipilihKeluar: p.pocket?.id
        case dipilihMasuk: (p.jenis == .transfer ? p.pocketTujuan : p.pocket)?.id
        default: p.pengirim
        }
    }

    private static func judul(
        _ hasil: HasilBaca, _ jenis: JenisTransaksi, dari: Pocket?, ke: Pocket?, _ kategori: Kategori?
    ) -> String {
        if jenis == .transfer { return if let dari, let ke { "\(dari.nama) ke \(ke.nama)" } else { "Transfer" } }
        if let judul = hasil.judul { return judul }
        switch jenis {
        case .refund: return "Refund"
        case .pemasukan: return "Pemasukan"
        default: return "Bayar " + (kategori?.namaTampil ?? "Lainnya")
        }
    }
}
