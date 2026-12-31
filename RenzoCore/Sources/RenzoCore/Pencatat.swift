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
    /// Jenis Pengeluaran ber-split tidak bisa diganti: "Hapus Split Bill dulu".
    case adaSplit
    /// Nominal diganti tanpa mencocokkan bagiannya: lewat `SplitBill.simpan(nominal:)`.
    case splitBelumCocok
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
        teks: String? = nil, _ context: ModelContext
    ) throws -> (utama: PerluDicek?, biaya: PerluDicek?) {
        var barisBiaya: PerluDicek?
        // Dua Pocket atau lebih: pemilik yang memilih di kartu.
        let tersambung = try sambungan(app, context)
        let tiapKali = tersambung.count > 1
        // Pocket belum dipilih, jadi jenisnya dari nama app; app di luar daftar, dari semua Pocket-nya.
        var pocket = try pocket(app: app, context) ?? (tiapKali ? nil : pocketCadangan)
        // Ingatan dari pilihan pemilik mendahului sambungan app. Cocok ke dua Pocket: ditanya lagi.
        var ditanya = false
        var dilewati = false
        if sumber == .notifikasi, let pengenal = hasil.pengenal {
            let cocok = try PengenalPocket.cocok(pengenal, app: app, context)
                .filter { p in !tiapKali || tersambung.contains { $0.pocket === p } }
            dilewati = !hasil.pengenalRagu && PengenalPocket.dilewatkan(pengenal, app: app)
            if dilewati {
                pocket = nil
            } else if cocok.count == 1 {
                pocket = cocok[0]
            } else if cocok.count > 1 {
                (pocket, ditanya) = (nil, true)
            } else if !tersambung.isEmpty {
                // Kantong yang belum diingat tidak dianggap Pocket yang tersambung, walau hanya satu.
                pocket = pocketBernama(pengenal, tersambung)
                ditanya = pocket == nil
            }
        }
        let appEwallet =
            (tiapKali || ditanya || dilewati) && !tersambung.isEmpty
            && (AplikasiDidukung.daftar(.ewallet).contains(tersambung[0].app)
                || tersambung.allSatisfy { $0.pocket?.jenis == .ewallet })
        // Screenshot dan struk diminta pemilik sendiri, jadi selalu disimpan walau app-nya tidak dikenali.
        if pocket == nil, sumber == .notifikasi, app.isEmpty { return (nil, nil) }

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
        if jenis != .refund, pocket != nil || tiapKali || ditanya || dilewati, let n = nama {
            let lain = try pocketAktif(context).filter { $0 !== pocket }
            // Tarik dan setor tunai mencari Pocket berjenis tunai, apa pun namanya.
            if jenis == .transfer, n == "Tunai" {
                lawan = lain.first { $0.jenis == .tunai }
            } else if jenis == .transfer || hasil.keSendiri {
                let calon = try calonLawan(n, lain, sebutanBank: hasil.keSendiri, context)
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
            if calon.count == 1 { lawan = calon[0] }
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
        var biayaBaca = hasil.biaya
        // Pindah antar kantong di app yang sama: kedua sisinya dikenali dari nama kantong.
        var kantong = hasil.pengenal
        var kantongLawan: String?
        var (asalPindah, sampaiPindah): (String?, String?)
        let antarKantong =
            sumber == .notifikasi && !tersambung.isEmpty && hasil.pengenal?.hasPrefix("Kantong ") == true
            && hasil.pengenalLawan?.hasPrefix("Kantong ") == true && !hasil.pengenalRagu
        if antarKantong, let sendiri = hasil.pengenal, let seberang = hasil.pengenalLawan {
            let (asal, sampai) = hasil.masuk ? (seberang, sendiri) : (sendiri, seberang)
            (asalPindah, sampaiPindah) = (asal, sampai)
            let (lewatAsal, lewatSampai) = (
                PengenalPocket.dilewatkan(asal, app: app), PengenalPocket.dilewatkan(sampai, app: app))
            if lewatAsal && lewatSampai { return (nil, nil) }
            let dariPocket = try lewatAsal ? nil : pocketKantong(asal, app: app, tersambung, context)
            var kePocket = try lewatSampai ? nil : pocketKantong(sampai, app: app, tersambung, context)
            if kePocket === dariPocket { kePocket = nil }
            nama = nil
            dilewati = false
            // Satu sisi belum dikenal dan app ini masih punya Pocket lain: bisa jadi itu Pocket-nya, jadi ditanya.
            let kenal = dariPocket ?? kePocket
            let adaLain =
                kenal != nil && !lewatAsal && !lewatSampai
                && tersambung.contains { $0.pocket.map { $0 !== kenal && $0.bisaDipilih } == true }
            if dariPocket != nil && kePocket == nil && adaLain {
                // Yang kosong sisi penerima: pengenalnya yang ditunggu, jadi label dan "Tidak Ada di Renzo" di "Ke".
                (jenis, pocket, lawan, masuk, kantong, kantongLawan) = (.transfer, nil, dariPocket, true, sampai, asal)
            } else if dariPocket != nil && kePocket != nil || adaLain || kenal == nil && !lewatAsal && !lewatSampai {
                (jenis, pocket, lawan, masuk, kantong, kantongLawan) = (.transfer, dariPocket, kePocket, false, asal, sampai)
            } else if dariPocket != nil || lewatSampai {
                // Satu sisi saja: uang keluar dari sisi asal.
                (jenis, pocket, lawan, masuk, kantong) = (.pengeluaran, dariPocket, nil, false, asal)
            } else {
                (jenis, pocket, lawan, masuk, kantong) = (.pemasukan, kePocket, nil, true, sampai)
            }
            ditanya = pocket == nil
        }
        if dilewati {
            // Hanya uang ke atau dari Pocket terdaftar yang tetap ditanyakan, di sisi Pocket itu saja.
            guard jenis == .transfer, lawan != nil || lawanRagu else { return (nil, nil) }
            if !masuk { biayaBaca = nil }
            (jenis, pocket, lawan, nama, masuk) = (masuk ? .pengeluaran : .pemasukan, lawan, nil, nil, !masuk)
        }

        // Transfer antar rekening sendiri: uang keluar dari satu Pocket, masuk ke Pocket lain.
        var gantikan: UUID?
        // Transfer senominal sudah tercatat di sisi ini dan kalimatnya tidak menyebut pindahan: tidak dipasangkan,
        // supaya tidak dilebur ke Transfer itu tanpa terlihat.
        let bisaHilang =
            try teks != nil && tanpaSebutan(sidikSumber)
            && hasil.nominal.flatMap { n in
                try pocket.map { p in
                    try transaksi(n, dekat: tanggal, context).contains {
                        $0.jenis == .transfer && !$0.notifikasiDibuang && $0.pengirim != p.id
                            && (masuk ? $0.pocketTujuan : $0.pocket) === p
                    }
                }
            } == true
        if sumber == .notifikasi, !bisaHilang, !dilewati, !antarKantong, lawan == nil, let nominal = hasil.nominal, hasil.pasti,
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
        }

        // Kebiasaan per nama: hanya kalimat yang arahnya jelas, dan bukan dari app yang punya chat. Sesudah pasangan
        // Transfer dicari: bila notifikasi bank asalnya juga masuk, pasangan itulah yang berlaku.
        // App di luar daftar Renzo bisa app chat: namanya tidak dipelajari.
        let perNama =
            sumber == .notifikasi && hasil.pasti && !punyaChat(app) && AplikasiDidukung.cocokkan(app) != nil
            && jenis != .refund
        var dariKebiasaan = false
        if perNama, gantikan == nil, !dilewati, !antarKantong, lawan == nil, let n = nama,
            let biasa = try Kebiasaan.jenis(n, masuk: hasil.masuk, context)
        {
            let jadiTransfer = biasa == .transfer && jenis != .transfer
            // Sisi satunya sudah ada tetapi tidak bisa dipastikan miliknya: dibaca apa adanya.
            if try !jadiTransfer
                || bolehDariIngatan(
                    hasil.nominal, n, pocket.map { [$0] } ?? tersambung.compactMap(\.pocket), masuk: hasil.masuk, tanggal,
                    context)
            {
                (jenis, masuk, dariKebiasaan) = (biasa, hasil.masuk, jadiTransfer)
            }
        }

        if let biaya = biayaBaca, jenis == .pengeluaran || jenis == .transfer {
            // Uang masuk di sisi kosong: pengirimnya sisi yang dikenal.
            let pengirim = antarKantong && jenis == .transfer && masuk ? lawan : pocket
            let admin = try kategoriDisarankan(nama: nil, jenis: .pengeluaran, tebakan: "Admin", context)
            let baris = PerluDicek(
                sumber: sumber, nominal: biaya, jenis: .pengeluaran, judul: Pembaca.judulBiaya,
                tanggal: tanggal, pocket: pengirim, kategori: admin)
            simpan(baris, app: app, pengirim, context)
            if !dilewati, tiapKali || ditanya, pengirim == nil { baris.pengirim = dipilihKeluar }
            barisBiaya = baris
        }
        // Notifikasi app lain untuk Transfer yang sama sering tidak menyebut nama apa pun.
        // Biaya admin juga tanpa nama, tetapi bukan kabar lain dari Transfer itu.
        let tanpaNama = sumber == .notifikasi && nama == nil && hasil.judul != Pembaca.judulBiaya && (jenis == .pengeluaran || jenis == .pemasukan)
        // Digabung diam-diam hanya bila kalimatnya menyebut transfer, top up, isi saldo, atau Pocket lawannya (SE No 77).
        // Tanpa teks (dari gambar) tidak ada kalimat yang dinilai.
        let sebutPindah = teks == nil || !tanpaSebutan(sidikSumber)
        let kataTeks = " " + NamaTeks.kata(teks ?? "").joined(separator: " ") + " "
        func menyebut(_ lain: Pocket?) -> Bool {
            sebutPindah
                || lain.map { p in
                    ([p.nama] + p.aplikasi.map(\.namaApp)).contains {
                        let kata = NamaTeks.kata($0).joined(separator: " ")
                        // "Dana" juga kata biasa: e-walletnya hanya bila ditulis "ke DANA" atau "dari DANA".
                        if kata == "dana" { return teks?.memuat(#"\b(?i:ke|dari|saldo) DANA\b"#) == true }
                        return !kata.isEmpty && kataTeks.contains(" \(kata) ")
                    }
                } == true
        }
        if let nominal = hasil.nominal, let pocket,
            try buangPasanganTransfer(
                nominal, pocket, masuk: masuk, lawan: lawan,
                tanpaNama: nama == nil && hasil.jenis == .transfer, belanjaTanpaNama: tanpaNama, menyebut: menyebut,
                tanggal, context)
        {
            try context.simpanAtauBatal()
            return (nil, barisBiaya)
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
        // Pada pindah antar kantong, judul dari pembaca menyebut kantong seolah nama toko.
        var untukJudul = hasil
        if antarKantong { untukJudul.judul = nil }
        let pindah = !antarKantong ? nil
            : jenis == .pengeluaran ? sampaiPindah.map { "Pindah ke \($0)" }
            : jenis == .pemasukan ? asalPindah.map { "Pindah dari \($0)" } : nil
        let dari = masuk && jenis == .transfer ? lawan : pocket
        let ke = jenis == .transfer ? (masuk ? pocket : lawan) : nil
        let perluDicek = PerluDicek(
            sumber: sumber, nominal: hasil.nominal, jenis: jenis,
            judul: pindah
                ?? (!hasil.pasti && jenis == .pengeluaran
                    ? nama ?? "" : judul(untukJudul, jenis, dari: dari, ke: ke, kategori)),
            tanggal: tanggal, pocket: dari,
            pocketTujuan: ke, kategori: kategori, namaTerbaca: nama, refundDari: asal)
        simpan(perluDicek, app: app, pocket, context)
        perluDicek.gantikan = gantikan
        // Sisi pengirim baru diketahui setelah Pocket dipilih di kartu.
        if !dilewati, tiapKali || ditanya, pocket == nil { perluDicek.pengirim = masuk ? dipilihMasuk : dipilihKeluar }
        // Yang ragu tidak ditunggu: tidak diingat dan tidak ditawari "Tidak Ada di Renzo".
        if sumber == .notifikasi, !dilewati, !hasil.pengenalRagu, let pengenal = kantong {
            try PengenalPocket.tunggu(
                perluDicek.id, app: app, pengenal: pengenal, masuk: masuk, lawan: kantongLawan, context)
        }
        perluDicek.belumPasti = !hasil.pasti && jenis == .pengeluaran
        perluDicek.sidik =
            perNama && nama != nil
            ? Kebiasaan.tandai(
                dariKebiasaan ? Kebiasaan.tandaDipakai + (hasil.sidik ?? "") : hasil.sidik, masuk: hasil.masuk)
            : hasil.sidik
        perluDicek.sidikGambar = sidikSumber
        var menumpang = false
        if let nominal = hasil.nominal, let pocket, sumber == .notifikasi {
            if jenis == .transfer, nama == nil, lawan == nil {
                // Lawannya tidak disebut: bila Transfer dari app lain sudah menunggu, tanpa kartu kedua. Ia dibuang
                // saat Transfer itu dikonfirmasi.
                menumpang = try transferMenunggu(nominal, pocket, masuk: masuk, tanggal, context)
                    .map { menyebut(masuk ? $0.pocket : $0.pocketTujuan) } == true
            } else if tanpaNama {
                // Transfernya masih menunggu: hasil baca ini tetap disimpan, tanpa kartu kedua. Ia baru dihapus
                // saat Transfer itu dikonfirmasi, jadi tidak hilang bila Transfernya dilewati.
                if let transfer = try transferMenunggu(nominal, pocket, masuk: jenis == .pemasukan, tanggal, context),
                    menyebut(jenis == .pemasukan ? transfer.pocket : transfer.pocketTujuan)
                {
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
        return (menumpang ? nil : perluDicek, barisBiaya)
    }

    // MARK: Jalur notifikasi

    public enum HasilCatat {
        /// Popup konfirmasi.
        case butuhKartu(PerluDicek)
        /// Nominal kosong, arah belum pasti, atau Refund tanpa asal: tanpa kartu.
        case perluDicek(PerluDicek)
    }

    /// Jalur notifikasi: tidak ada yang tercatat di sini; semuanya menunggu Konfirmasi pemilik. Hasil utama lebih dulu,
    /// lalu biaya admin yang berdiri sendiri. Kosong berarti tidak ada yang perlu dilakukan. Teksnya tidak disimpan.
    public static func catatOtomatis(
        _ hasil: HasilBaca, judul: String, isi: String, app: String, _ context: ModelContext
    ) throws -> [HasilCatat] {
        // Notifikasi yang sama persis, termasuk waktu tibanya, hanya diproses sekali.
        let sidik = sidikNotifikasi(judul, isi, app, hasil.tanggal)
        for tanda in ["", tandaAutodebet, tandaBukanBayar].flatMap({ [$0, $0 + tandaBukanPindah] })
            .flatMap({ [$0, $0 + tandaTanpaSebutan] })
        {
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
        // Cashback dan bunga bukan jadwal Pemasukan apa pun.
        // Nama pengirim ("BUNGA UJI") bukan kata "bunga".
        let tanpaNama = hasil.namaTerbaca.map { teks.replacingOccurrences(of: $0, with: " ", options: .caseInsensitive) } ?? teks
        let bukanBayar =
            KelolaBills.pendaftaran(teks) || KelolaBills.bukanPembayaran(teks)
            || (hasil.masuk || !hasil.pasti)
                && tanpaNama.range(of: #"\b(cashback|bunga)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
        // Keduanya tidak pernah benar bersamaan: `autodebet` menolak yang bukan pembayaran.
        let autodebet = !punyaChat(app) && KelolaBills.autodebet(teks, namaTerbaca: hasil.namaTerbaca)
        // Hanya kalimat bernominal yang dinilai: ekor promo dan catatan bukan sebutan pindahan.
        let kalimat = Pembaca.kalimatNominal(judul, isi)
        // Kalimat bayar, QRIS, atau tagihan tidak jadi pindahan hanya karena ada kata "transfer".
        let membayar = kalimat.memuat(#"\b(qris|pembayaran|bayar|dibayar|membayar|tagihan|paid|payment)\b"#)
        let sebutPindah = kalimat.memuat(
            membayar
                ? #"\b(top[ -]?up|(isi|pengisian) (ulang )?saldo)\b"#
                : #"\b((di|men)?transfer(red|s)?|trf|top[ -]?up|(isi|pengisian) (ulang )?saldo)\b"#)
        let tanda =
            (autodebet ? tandaAutodebet : bukanBayar ? tandaBukanBayar : "")
            + (bukanPindah(teks, hasil) ? tandaBukanPindah : "") + (sebutPindah ? "" : tandaTanpaSebutan)
        let baca = try simpanBaca(hasil, app: app, sumber: .notifikasi, sidikSumber: tanda + sidik, teks: kalimat, context)
        if let utama = baca.utama {
            try SplitBill.cocokkan(utama, context)
            try isiDariBills(utama, context)
        }
        // Biaya yang menempel tampil di popup induknya.
        let sendiri = baca.biaya?.indukBiaya == nil ? baca.biaya : nil
        return [baca.utama, sendiri].compactMap { $0 }.map { p in
            // Arah "pindah ke rekening sendiri" jadi pasti begitu bank tujuannya ketemu.
            let pasti = hasil.pasti || hasil.keSendiri && p.jenis == .transfer
            let lengkap = p.nominal != nil && (p.jenis != .refund || p.refundDari != nil)
            return PopupKonfirmasi.menyala && pasti && lengkap ? .butuhKartu(p) : .perluDicek(p)
        }
    }

    /// Dikonfirmasi lewat popup sebagai pembayaran Bills: kabarnya "<Bills> Lunas".
    public static func lunasLewatKartu(_ t: Transaksi) -> Bool {
        t.bills != nil && t.jejakOtomatis?.hasPrefix(tandaKartu) == true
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

    /// Catatan yang dilebur ke Transfer: biaya adminnya ikut menunjuk Transfer itu, supaya terhapus bersamanya.
    private static func pindahBiaya(dari lama: UUID, ke baru: UUID, _ context: ModelContext) throws {
        let tanda: String? = tandaBiaya + lama.uuidString
        for t in try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.sidikGambar == tanda })) {
            t.sidikGambar = tandaBiaya + baru.uuidString
        }
    }

    /// Isi notifikasi "Pencatatan … Berhasil": biaya admin yang ikut tercatat disebut, yang ditahan juga.
    public static func ringkasanHasil(_ t: Transaksi, _ context: ModelContext) throws -> String {
        // "{Bills} Lunas": nominal dan Pocket. Pemasukan jadwal sama dengan "Sudah": nominal, Pocket, dan Kategori.
        let billsLunas = lunasLewatKartu(t) && t.bills?.pemasukan == false
        var bagian = [billsLunas ? "\(Rupiah.teks(t.nominal)) · \(t.pocket?.nama ?? "")" : ringkasan(t)]
        if let biaya = try biayaTercatat(t, context) { bagian.append("Biaya admin \(Rupiah.teks(biaya.nominal))") }
        let id: UUID? = t.id
        let ditahan = try context.fetchCount(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.indukBiaya == id }))
        if ditahan > 0 { bagian.append("Biaya admin perlu dicek") }
        // Tetap dicatat, tetapi pemilik perlu tahu uangnya tidak terlihat di Total Saldo.
        for p in [t.pocket, t.pocketTujuan] {
            if let p, p.disembunyikan { bagian.append("\(p.nama) disembunyikan, tidak masuk Total Saldo") }
        }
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

    static func punyaChat(_ app: String) -> Bool {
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
            ?? sepihakTerlambat(perluDicek, nominal, tanggal, dari, ke, context)
    }

    // MARK: Kabar sisi lain yang terlambat (lebih dari 5 menit, sampai 1 hari)

    private static let selangTerlambat: TimeInterval = 86_400

    private static func terlambat(_ nominal: Int, _ tanggal: Date, _ context: ModelContext) throws -> [Transaksi] {
        let (awal, akhir) = (tanggal - selangTerlambat, tanggal + selangTerlambat)
        return try context.fetch(
            FetchDescriptor<Transaksi>(
                predicate: #Predicate { $0.nominal == nominal && $0.tanggal >= awal && $0.tanggal <= akhir })
        ).filter { abs($0.tanggal.timeIntervalSince(tanggal)) > selangMirip }
    }

    /// Hanya catatan notifikasi yang belum disentuh pemilik yang boleh digantikan.
    private static func bolehDigantikan(_ t: Transaksi) -> Bool {
        t.sumber == .notifikasi && t.bills == nil && !terikat(t) && bolehPasang(t.sidikGambar)
            && (t.jejakOtomatis == jejak(t) || t.jejakOtomatis == tandaKartu + jejak(t))
    }

    /// Ingatan boleh menjadikan kabar ini Transfer bila sisi seberangnya, kalau sudah ada, pasti miliknya: paling
    /// banyak satu, namanya sama utuh dengan nama sendiri, dan bisa digantikan. Nama orang lain tidak dihitung.
    private static func bolehDariIngatan(
        _ nominal: Int?, _ nama: String, _ sisiIni: [Pocket], masuk: Bool, _ tanggal: Date, _ context: ModelContext
    ) throws -> Bool {
        guard let nominal else { return true }
        let arah: JenisTransaksi = masuk ? .pengeluaran : .pemasukan
        func seberang(_ pocket: Pocket?) -> Bool { pocket.map { p in !sisiIni.contains { $0 === p } } ?? true }
        var sendiri = 0
        /// `true` bila catatan atau kartu ini membuat ingatan tidak boleh dipakai.
        func menghalangi(_ lain: String?, _ digantikan: Bool) throws -> Bool {
            guard let lain, Kebiasaan.utuh(lain) else { return true }
            if try Kebiasaan.namaSendiri(lain, context) {
                sendiri += 1
                return !digantikan || sendiri > 1
            }
            return NamaTeks.sama(lain, nama)
        }
        for t in try terlambat(nominal, tanggal, context)
        where t.sumber == .notifikasi && t.jenis == arah && seberang(t.pocket) {
            if try menghalangi(t.namaTerbaca, bolehDigantikan(t)) { return false }
        }
        for p in try context.fetch(FetchDescriptor<PerluDicek>())
        where p.sumber == .notifikasi && p.jenis == arah && p.nominal == nominal && p.judul != Pembaca.judulBiaya
            && seberang(p.pocket) && abs(p.tanggal.timeIntervalSince(tanggal)) <= selangTerlambat
            && abs(p.tanggal.timeIntervalSince(tanggal)) > selangMirip
        {
            if try menghalangi(p.namaTerbaca, true) { return false }
        }
        return true
    }

    /// Pemasukan atau Pengeluaran dari nama sendiri yang tercatat duluan, bila calonnya tepat satu.
    private static func sepihakTerlambat(
        _ p: PerluDicek, _ nominal: Int, _ tanggal: Date, _ dari: Pocket, _ ke: Pocket, _ context: ModelContext
    ) throws -> Transaksi? {
        // Transfer yang dipilih pemilik sendiri: catatan tanpa nama juga boleh, karena kedua tombol "Mirip" salah.
        let dipilih = p.jenisDipilih
        if !dipilih, let nama = p.namaTerbaca, try !Kebiasaan.namaSendiri(nama, context) { return nil }
        let asal = pengirim(p)
        let calon = try terlambat(nominal, tanggal, context).filter { t in
            guard t.jenis == .pengeluaran && t.pocket === dari || t.jenis == .pemasukan && t.pocket === ke,
                t.pocket?.id != asal, bolehDigantikan(t)
            else { return false }
            guard let nama = t.namaTerbaca else { return dipilih }
            guard Kebiasaan.utuh(nama) else { return false }
            // Dipilih pemilik: nama yang sama di kedua kabar sudah cukup.
            if dipilih, let kartu = p.namaTerbaca, NamaTeks.sama(kartu, nama) { return true }
            return try Kebiasaan.namaSendiri(nama, context)
        }
        return calon.count == 1 ? calon[0] : nil
    }

    /// Transfer yang sisi lainnya sudah tercatat dari app lain, sampai 1 hari. Hanya peringatan.
    private static func kabarTerlambat(_ p: PerluDicek, _ nominal: Int, _ diganti: UUID?, _ context: ModelContext) throws -> Transaksi? {
        guard p.sumber == .notifikasi, let sisi = pengirim(p) else { return nil }
        let (awal, akhir, sendiri) = (p.tanggal - 86_400, p.tanggal + 86_400, p.id)
        // Nama orang lain yang terbaca: bukan kabar kedua.
        // "PEMILIK U" dari "PEMILIK U***": kata demi kata, yang satu awalan yang lain.
        func awalSama(_ a: String?, _ b: String?) -> Bool {
            guard let a, let b else { return false }
            let (x, y) = (NamaTeks.kata(a), NamaTeks.kata(b))
            return !x.isEmpty && !y.isEmpty && zip(x, y).allSatisfy { $0.hasPrefix($1) || $1.hasPrefix($0) }
        }
        func bolehNama(_ nama: String?) throws -> Bool { try nama.map { try Kebiasaan.mungkinSendiri($0, context) } ?? true }
        return try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.nominal == nominal && $0.tanggal >= awal && $0.tanggal <= akhir })).first { t in
            guard t.id != sendiri, t.id != diganti, t.sumber == .notifikasi, !t.notifikasiDibuang, let lain = t.pengirim ?? t.pocket?.id, lain != sisi,
                t.bills == nil, !terikat(t), bolehPasang(t.sidikGambar), try p.jenis == .transfer && p.jenisDipilih && (t.namaTerbaca == nil || p.namaTerbaca == nil) || awalSama(p.namaTerbaca, t.namaTerbaca) || (bolehNama(t.namaTerbaca) && bolehNama(p.namaTerbaca)) else { return false }
            func cocok(_ transferDari: Pocket?, _ transferKe: Pocket?, _ jenis: JenisTransaksi, _ pocket: Pocket?) -> Bool { jenis == .pengeluaran && pocket != nil && pocket === transferDari || jenis == .pemasukan && pocket != nil && pocket === transferKe }
            switch (p.jenis, t.jenis) {
            case (.transfer, .transfer): return p.pocket === t.pocket && p.pocketTujuan === t.pocketTujuan
            case (.transfer, _): return cocok(p.pocket, p.pocketTujuan, t.jenis, t.pocket)
            case (_, .transfer): return cocok(t.pocket, t.pocketTujuan, p.jenis, p.pocket)
            default: return false
            }
        }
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
        for tersimpan in ["", tandaJamKira, tandaRagu, tandaJamKira + tandaRagu].map({ $0 + sidik }) {
            if let menunggu = try context.fetch(
                FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.sidikGambar == tersimpan })
            ).first {
                return menunggu
            }
            guard try context.fetchCount(
                FetchDescriptor<Transaksi>(predicate: #Predicate { $0.sidikGambar == tersimpan })) == 0
            else { return nil }
        }

        var pocket: Pocket?
        if sumber == .struk {
            let terakhir = try RenzoStore.pengaturan(context).pocketTerakhir
            pocket = try pocketAktif(context).first { $0.id == terakhir }
        } else {
            pocket = try pocketDiTeks(baris, context)
        }
        let baru = try simpanKePerluDicek(hasil, app: "", sumber: sumber, pocketCadangan: pocket, context)
        baru?.sidikGambar = (hasil.jamPasti ? "" : tandaJamKira) + (hasil.nominalRagu ? tandaRagu : "") + sidik
        if let baru {
            try SplitBill.cocokkan(baru, context)
            try isiDariBills(baru, context)
        }
        try context.simpanAtauBatal()
        return baru
    }

    /// Sidik teks di gambar, tanpa jam di bilah status. Teksnya sendiri tidak disimpan.
    private static func sidikGambar(_ baris: [String]) -> String {
        let jamStatus = baris.first?.memuat(#"^\W*\d{1,2}[.:]\d{2}\b"#) == true
        let isi = baris.dropFirst(jamStatus ? 1 : 0).joined(separator: "\n")
        return SHA256.hash(data: Data(isi.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Kata per baris, diapit spasi.
    static func barisAsal(_ baris: [String]) -> [String] {
        Pembaca.tanpaBilahStatus(baris).filter { !$0.memuat(#"^\W*(bank )?(tujuan|penerima|ke|nama penerima|merchant)\b"#) }
            .map { " " + NamaTeks.kata($0).joined(separator: " ") + " " }
    }

    /// Baris tujuan tidak ikut dicari, karena menyebut bank penerima.
    static func pocketDiTeks(_ baris: [String], _ context: ModelContext) throws -> Pocket? {
        let teks = barisAsal(baris)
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
    static func judulPilihan(_ jenis: JenisTransaksi, _ nama: String?) -> String? {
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

    public static func kosong(_ teks: String?) -> Bool { (teks ?? "").allSatisfy(\.isWhitespace) }

    /// Shortcuts kadang gagal mengambil isi notifikasi. Satu kabar per app per 5 menit, hanya untuk app tercentang.
    /// `app` dan `idApp` kosong: asalnya tidak diketahui, pemilik tetap dikabari (SE No 75).
    /// Hasilnya kabar baru, supaya pemanggil bisa mengirim notifikasinya.
    @discardableResult
    public static func tandaiTidakTerbaca(
        app: String, idApp: String? = nil, tanggal: Date, _ context: ModelContext
    ) throws -> Pemberitahuan? {
        let asing = kosong(app) && kosong(idApp)
        if !asing { guard try !sambungan(app, context).isEmpty else { return nil } }
        let isi = asing
            ? "Ada notifikasi yang tidak terbaca. Cek app bank atau e-wallet-mu, lalu catat manual bila perlu."
            : "Notifikasi \(app) tidak terbaca. Cek app-nya, lalu catat manual bila perlu."
        let sejak = tanggal - selangMirip
        let ada = try context.fetch(
            FetchDescriptor<Pemberitahuan>(predicate: #Predicate { $0.isi == isi && $0.tanggal > sejak }))
        guard ada.isEmpty else { return nil }
        let kabar = Pemberitahuan(jenis: .tidakTerbaca, judul: "Notifikasi Tidak Terbaca", isi: isi, tanggal: tanggal)
        context.insert(kabar)
        try context.simpanAtauBatal()
        return kabar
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
        let diketik = NamaDiketik.ada(perluDicek.id)
        if !diketik, perluDicek.jenis == .pengeluaran, perluDicek.namaTerbaca == nil,
            try judulKategori(perluDicek.judul, context)
        {
            perluDicek.judul = "Bayar " + dipilih.namaTampil
        }
        perluDicek.kategori = dipilih
        if !diketik, let bills = try billsCocok(perluDicek, context) {
            perluDicek.judul = KelolaBills.judul(bills)
        } else {
            try lepasJudulBills(perluDicek, context)
        }
        try context.simpanAtauBatal()
    }

    /// Nama yang diketik pemilik: hanya Judul yang berubah, dan sesudahnya tidak ditimpa isian otomatis.
    /// `false`: tidak diubah (kosong atau sama).
    @discardableResult
    public static func ketikNama(_ teks: String, untuk perluDicek: PerluDicek, _ context: ModelContext) throws -> Bool {
        let ketikan = teks.trimmingCharacters(in: .whitespacesAndNewlines)
        // Batasnya sama dengan isian Nama di Renzo.
        let judul = String(JudulOtomatis.ketikan(ketikan, lama: perluDicek.judul).prefix(100))
        guard !ketikan.isEmpty, judul != perluDicek.judul else { return false }
        perluDicek.judul = judul
        NamaDiketik.tandai(perluDicek.id)
        try context.simpanAtauBatal()
        return true
    }

    public static func ubahJenis(_ perluDicek: PerluDicek, menjadi jenis: JenisTransaksi, _ context: ModelContext) throws {
        // Judul yang sudah diubah pemilik tidak ditimpa.
        let nama = perluDicek.namaTerbaca
        var otomatis = ["", nama, judulPilihan(perluDicek.jenis, nama)].contains(perluDicek.judul)
        if !otomatis { otomatis = try judulPasanganPocket(perluDicek.judul, context) }
        if !otomatis, let orang = try SplitBill.orangBayar(perluDicek.id, context) {
            otomatis = perluDicek.judul == SplitBill.judul(orang.nama)
        }
        // Tanpa nama, "Bayar <Kategori>" buatan Renzo; Kategorinya bisa sudah diganti sesudah judul dibuat.
        if !otomatis, nama == nil { otomatis = try judulKategori(perluDicek.judul, context) }
        // Judul jadwal Pemasukan tidak ikut ke Jenis lain.
        if !otomatis, perluDicek.jenis == .pemasukan, jenis != .pemasukan {
            otomatis = try context.fetch(FetchDescriptor<Bills>()).jadwalPemasukan.contains { $0.nama == perluDicek.judul }
        }
        if perluDicek.belumPasti || jenis != perluDicek.jenis { perluDicek.jenisDipilih = true }
        perluDicek.belumPasti = false
        if NamaDiketik.ada(perluDicek.id) { otomatis = false }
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
        // Pemasukan yang jadi Transfer: Pocket-nya sisi "Ke", tempat uangnya masuk.
        let masuk =
            perluDicek.pengirim == dipilihMasuk
            || perluDicek.jenis == .pemasukan && jenis == .transfer
            || perluDicek.jenis == .transfer && perluDicek.pengirim != nil
                && perluDicek.pengirim == perluDicek.pocketTujuan?.id
        let milik =
            masuk || perluDicek.pengirim == dipilihKeluar
            ? (masuk && perluDicek.jenis == .transfer ? perluDicek.pocketTujuan : perluDicek.pocket)
            : jenis == .pemasukan
                ? perluDicek.pocketTujuan ?? perluDicek.pocket : perluDicek.pocket ?? perluDicek.pocketTujuan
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
            perluDicek.pocket = semua.first { $0.id == asli.0 && !$0.dihapus }
            perluDicek.pocketTujuan = semua.first { $0.id == asli.1 && !$0.dihapus }
        }
        perluDicek.refundDari = nil
        try SplitBill.lepas(id, context)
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

    /// Kategori yang paling sering untuk nama terbaca yang sama (seri: yang terbaru), lalu tebakan dari teks. Tidak tertebak berarti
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
            var kali: [UUID: Int] = [:]
            let dipakai = terbaru.filter { NamaTeks.sama($0.namaTerbaca!, nama) }.compactMap(\.kategori)
                .filter { $0.jenis == jenis && !$0.dihapus }
            for k in dipakai { kali[k.id, default: 0] += 1 }
            // `dipakai` terbaru dulu, dan `max` mengambil yang pertama di antara yang seri.
            if let kategori = dipakai.max(by: { kali[$0.id]! < kali[$1.id]! }) { return isi(kategori) }
        }
        let semua = try context.fetch(FetchDescriptor<Kategori>()).filter { $0.jenis == jenis }
        // Biaya admin mengikuti tanda, walau sub-nya diganti nama atau dipindah.
        // Sub bertanda yang sudah dihapus tidak dihitung: "Admin" buatan baru dikenali dari namanya.
        if tebakan == "Admin", jenis == .pengeluaran,
            let admin = semua.first(where: { $0.tanda == "admin" && !$0.dihapus })
        {
            return admin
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
            if !NamaDiketik.ada(p.id) { p.judul = KelolaBills.judul(bills) }
        } else {
            try lepasJudulBills(p, context)
            // Mirip lebih dari satu catatan: Kategori dari ingatan nama pengirim tidak diisi (No 247). Pilihan
            // pemilik yang lain tetap.
            if p.jenis == .pemasukan, let k = p.kategori, try putusanBills(p, context).ragu,
                try kategoriDisarankan(nama: p.namaTerbaca, jenis: .pemasukan, tebakan: nil, context) === k
            {
                p.kategori = nil
            }
        }
        try context.simpanAtauBatal()
    }

    // MARK: Konfirmasi

    /// Kartunya harus menulis bahwa nominal ini perlu dicek.
    public static func nominalPerluDicek(_ perluDicek: PerluDicek) -> Bool {
        perluDicek.sidikGambar?.contains(tandaRagu) == true
    }

    /// Dalam selang 5 menit; atau, bila salah satunya dari gambar tanpa jam yang pasti, di tanggal gambar itu
    /// yang dilebarkan 5 menit di kedua ujungnya.
    private static func berdekatan(_ a: Date, _ sidikA: String?, _ b: Date, _ sidikB: String?) -> Bool {
        func sehari(_ gambar: Date, _ sidik: String?, _ lain: Date) -> Bool {
            guard sidik?.contains(tandaJamKira) == true else { return false }
            let awal = Calendar.renzo.startOfDay(for: gambar)
            return lain >= awal - selangMirip && lain <= awal + 86_400 + selangMirip
        }
        return abs(a.timeIntervalSince(b)) <= selangMirip || sehari(a, sidikA, b) || sehari(b, sidikB, a)
    }

    /// Transaksi lain dengan nominal dan Pocket sama dalam selang 5 menit.
    public static func mirip(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Transaksi? {
        if let lunas = try miripBills(perluDicek, context) {
            sudahDiperingatkan.withLock { _ = $0.insert(perluDicek.id) }
            return lunas
        }
        // Tidak ditebak: tidak ada catatan yang disebut (`miripTanpaPilihan`).
        if try putusanBills(perluDicek, context).ragu { return nil }
        if let berubah = try pasanganBerubah(perluDicek, context) {
            sudahDiperingatkan.withLock { _ = $0.insert(perluDicek.id) }
            return berubah
        }
        guard let nominal = perluDicek.nominal else { return nil }
        let pocket = [perluDicek.pocket, perluDicek.pocketTujuan].compactMap { $0?.id }
        // Transaksi yang berasal dari hasil baca ini sendiri bukan Mirip.
        let sendiri = perluDicek.id
        // Selagi satu sisinya kosong, `akanDiganti` belum bisa menjawab: pasangannya sudah bukan Mirip.
        let belumLengkap = perluDicek.jenis == .transfer && (perluDicek.pocket == nil || perluDicek.pocketTujuan == nil)
        let diganti = try akanDiganti(perluDicek, context)?.id ?? (belumLengkap ? perluDicek.gantikan : nil)
        let hari = Calendar.renzo.startOfDay(for: perluDicek.tanggal)
        let (awal, akhir) = (hari - 86_400 - selangMirip, hari + 2 * 86_400 + selangMirip)
        let senominal = try context.fetch(
            FetchDescriptor<Transaksi>(
                predicate: #Predicate { $0.nominal == nominal && $0.tanggal >= awal && $0.tanggal <= akhir },
                sortBy: [SortDescriptor(\.tanggal)]))
        func cocok(_ t: Transaksi) -> Bool {
            berdekatan(t.tanggal, t.sidikGambar, perluDicek.tanggal, perluDicek.sidikGambar) && t.id != sendiri && t.id != diganti && t.jenis != .penyesuaian && [t.pocket, t.pocketTujuan].contains { $0.map { pocket.contains($0.id) } == true }
        }
        let dekat = try senominal.first { try cocok($0) && !SplitBill.orangBerbeda(sendiri, $0.id, context) }
            ?? SplitBill.uangTerpecah(nominal, dari: awal, sampai: akhir, context).first(where: cocok)
        if let dekat { return dekat }
        return try kabarTerlambat(perluDicek, nominal, diganti, context)
    }

    /// Catatan "Sudah"/"Tandai lunas" yang notifikasinya baru datang: Pocket sama, lalu nominal persis dalam 7 hari,
    /// atau cocok seperti aturan popup. Tanpa ini pembayarannya tercatat dua kali.
    static func miripBills(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Transaksi? {
        try putusanBills(perluDicek, context).pasti
    }

    /// "Mirip" tanpa catatan: calonnya lebih dari satu dan tidak ditebak (No 84, 85). Popup memperingatkan tanpa
    /// menyebut catatan, hanya "Sama, lewati" dan "Beda, simpan"; "Beda, simpan" mencatat Pemasukan biasa.
    public static func miripTanpaPilihan(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Bool {
        guard try putusanBills(perluDicek, context).ragu else { return false }
        sudahDiperingatkan.withLock { _ = $0.insert(perluDicek.id) }
        return true
    }

    /// Popup sistem: banner "Mirip" (dengan catatan, atau `lebihDariSatu` tanpa catatan) dan tombol "Sama, ganti".
    /// Menandai kartu sudah diperingatkan, jadi "Beda, simpan" sesudahnya mencatat.
    public static func keadaanPopup(_ p: PerluDicek, _ context: ModelContext) throws -> (
        mirip: Bool, lebihDariSatu: Bool, ganti: Bool
    ) {
        let banyak = try miripTanpaPilihan(p, context)
        let ada = try banyak || mirip(p, context) != nil || miripMenunggu(p, context) != nil
        return (ada, banyak, try nominalDiganti(p, context) != nil)
    }

    /// Satu catatan "Sudah" yang pasti, atau ragu bila calonnya lebih dari satu: catatan "Sudah" dan jadwal belum
    /// masuk yang nominalnya persis ikut dihitung sebagai calon.
    static func putusanBills(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> (
        pasti: Transaksi?, ragu: Bool
    ) {
        let (semua, jadwal) = try calonBills(perluDicek, context)
        // Bills: yang paling awal, seperti sebelumnya.
        guard perluDicek.jenis == .pemasukan else { return (semua.first, false) }
        let milikJadwal = { (t: Transaksi) in jadwal.contains { $0 === t.bills } }
        // Jadwal belum masuk yang persis menang atas "Sudah" jadwal lain, kecuali yang juga persis (No 244, 85).
        let calon = jadwal.isEmpty ? semua : semua.filter { milikJadwal($0) || $0.nominal == perluDicek.nominal }
        if !jadwal.isEmpty, calon.contains(where: { !milikJadwal($0) }) { return (nil, true) }
        if calon.count <= 1 { return (calon.first, false) }
        let persis = calon.filter { $0.nominal == perluDicek.nominal }
        return persis.count == 1 ? (persis[0], false) : (nil, true)
    }

    private static func calonBills(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> (
        [Transaksi], [Bills]
    ) {
        guard [.pengeluaran, .pemasukan].contains(perluDicek.jenis), let nominal = perluDicek.nominal,
            let pocket = perluDicek.pocket
        else { return ([], []) }
        let chat = perluDicek.namaApp.map(punyaChat) == true
        let kalender = Calendar.renzo
        let tanggal = perluDicek.tanggal
        let hari = kalender.startOfDay(for: tanggal)
        // Sudah "Tandai lunas": notifikasinya bisa datang berhari-hari kemudian.
        let selang = TimeInterval(KelolaBills.selangCalon * 86_400)
        let id = perluDicek.id
        // Jadwal belum masuk yang nominalnya persis.
        let jadwalPersis =
            perluDicek.jenis == .pemasukan
            ? try KelolaBills.belumDibayarCocok(
                nominal, pocket, tanggal, nama: nil, chat: false, jenis: .pemasukan, context
            ).map(\.0) : []
        let calon = try context.fetch(
            FetchDescriptor<Transaksi>(
                predicate: #Predicate { $0.jatuhTempoDibayar != nil }, sortBy: [SortDescriptor(\.tanggal)])
        ).filter { t in
            guard t.id != id, lunasBelumDicocokkan(t), t.pocket === pocket, let bills = t.bills,
                t.jenis == perluDicek.jenis, let tempo = t.jatuhTempoDibayar
            else { return false }
            let dekat = [t.tanggal, tempo].contains { abs($0.timeIntervalSince(tanggal)) <= selang }
            if bills.pemasukan {
                // Refund, cashback, dan bunga bukan Pemasukan jadwal.
                if perluDicek.sidikGambar?.hasPrefix(tandaBukanBayar) == true { return false }
                // Selama "Sudah" belum dicocokkan: nama cocok berapa pun nominalnya, atau minimal 50% dari perkiraan.
                if t.jejakOtomatis == tandaLunas {
                    return dekat
                        && (perluDicek.namaTerbaca.map { KelolaBills.namaCocok(bills, $0) } == true
                            || KelolaBills.kiraKira(bills, nominal, dari: bills.nominal))
                }
            }
            if t.nominal == nominal, dekat {
                return true
            }
            let jarak = kalender.dateComponents([.day], from: kalender.startOfDay(for: tempo), to: hari).day!
            return !chat && (-KelolaBills.sebelum(bills)...KelolaBills.sesudahTempo).contains(jarak)
                && KelolaBills.cocokIsi(bills, nominal, nama: perluDicek.namaTerbaca, chat: false)
        }
        return (calon, jadwalPersis)
    }

    /// Bills yang akan dilunasi bila kartu ini dikonfirmasi. Kategori yang diganti pemilik jadi beda dengan milik
    /// Bills berarti bukan pembayaran Bills itu.
    public static func billsCocok(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Bills? {
        try billsMirip(perluDicek, context).flatMap { KelolaBills.bedaKategori(perluDicek.kategori, $0) ? nil : $0 }
    }

    /// Sama, sebelum Kategorinya diperhitungkan: yang mengisi popup.
    static func billsMirip(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Bills? {
        if let (bills, _) = try Kabar.dariSudah(perluDicek, context) { return bills }
        guard [.pengeluaran, .pemasukan].contains(perluDicek.jenis), let nominal = perluDicek.nominal,
            let pocket = perluDicek.pocket,
            perluDicek.sidikGambar?.hasPrefix(tandaBukanBayar) != true,
            case (nil, false) = try putusanBills(perluDicek, context)
        else { return nil }
        // Autodebet (§2): dalam 3 hari dan nominal persis, walau namanya lain.
        let autodebet = perluDicek.jenis == .pengeluaran && perluDicek.sidikGambar?.hasPrefix(tandaAutodebet) == true
        return try KelolaBills.cocok(
            nominal, pocket, perluDicek.tanggal, nama: perluDicek.namaTerbaca,
            chat: perluDicek.namaApp.map(punyaChat) == true, jenis: perluDicek.jenis, context)?.0
            ?? (autodebet ? KelolaBills.calonAutodebet(nominal, pocket, perluDicek.tanggal, context)?.0 : nil)
    }

    /// Judul "Bayar <Bills>" tidak tinggal pada kartu yang bukan pembayaran Bills itu lagi: kembali ke hasil baca.
    private static func lepasJudulBills(_ p: PerluDicek, _ context: ModelContext) throws {
        // Jenisnya bisa sudah diganti; yang dicocokkan Judul yang dipasang jadwalnya.
        guard !NamaDiketik.ada(p.id),
            try context.fetch(FetchDescriptor<Bills>()).contains(where: {
                p.judul == KelolaBills.judul($0) && (p.jenis == $0.jenisTransaksi || !$0.pemasukan)
            })
        else { return }
        p.judul =
            judulPilihan(p.jenis, p.namaTerbaca)
            ?? (p.jenis == .pemasukan ? "Transfer dari " : "Bayar ") + (p.kategori?.namaTampil ?? "Lainnya")
    }

    /// Catatan "Sudah"/"Tandai lunas" yang nominalnya bisa diganti ke nominal notifikasi ini. Ada isinya: popup
    /// "Mirip" bertombol utama "Sama, ganti" (`gantiNominal`) dan "Beda, simpan" (`konfirmasi`).
    public static func nominalDiganti(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Transaksi? {
        guard perluDicek.namaApp.map(punyaChat) != true, let t = try miripBills(perluDicek, context),
            t.jejakOtomatis == tandaLunas, !SplitBill.punyaSplit(t), let nominal = perluDicek.nominal, t.nominal != nominal,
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
        if !bills.pemasukan, bills.nominal != nominal { (t.nominalBillsSebelum, bills.nominal) = (bills.nominal, nominal) }
        t.nominal = nominal
        KelolaBills.penyeimbang(t)?.nominal = KelolaBills.nominalPenyeimbang(t)
        t.namaTerbaca = t.namaTerbaca ?? perluDicek.namaTerbaca
        KelolaBills.ingat(perluDicek.namaTerbaca, bills)
        t.jejakOtomatis = dicocokkan
        let id = perluDicek.id
        context.delete(perluDicek)
        try context.simpanAtauBatal()
        PengenalPocket.selesai(id)
        Kabar.lupakanDariSudah(id)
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
                && p.nominal == nominal
                && (p.jenis == perluDicek.jenis || sisiTransfer(p, perluDicek)
                    || uangMasuk(p, context) && uangMasuk(perluDicek, context))
                && (try? SplitBill.orangBerbeda(p.id, perluDicek.id, context)) != true
                && berdekatan(p.tanggal, p.sidikGambar, perluDicek.tanggal, perluDicek.sidikGambar)
                // Salah satunya belum ber-Pocket (app dengan beberapa Pocket): app yang sama sudah cukup.
                && (pocket.isEmpty || p.pocket == nil && p.pocketTujuan == nil
                    ? p.namaApp == perluDicek.namaApp
                    : [p.pocket, p.pocketTujuan].contains { $0.map { pocket.contains($0.id) } == true })
        }
    }

    /// Pemasukan, atau kartu yang sudah dikenali sebagai pembayaran Split Bill: uang yang sama bisa dikabarkan dua kali.
    private static func uangMasuk(_ p: PerluDicek, _ context: ModelContext) -> Bool {
        p.jenis == .pemasukan || p.jenis == .refund && (try? SplitBill.orangBayar(p.id, context)) != nil
    }

    /// Uang keluar atau masuk tanpa nama yang tidak menyebut pindahan, di sisi Transfer yang masih menunggu (SE No 77).
    private static func sisiTransfer(_ t: PerluDicek, _ p: PerluDicek) -> Bool {
        guard t.jenis == .transfer, t.sumber == .notifikasi, p.namaTerbaca == nil, tanpaSebutan(p.sidikGambar),
            let pocket = p.pocket, t.pengirim != pocket.id
        else { return false }
        return p.jenis == .pengeluaran && t.pocket === pocket || p.jenis == .pemasukan && t.pocketTujuan === pocket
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
        [.pengeluaran, .pemasukan].contains(t.jenis) && t.sumber == .manual && t.bills != nil && t.jatuhTempoDibayar != nil
            && (t.jejakOtomatis == nil || t.jejakOtomatis == tandaLunas)
    }

    /// Mencatat Transaksi dan menghapus barisnya dari Perlu dicek. Transaksi memakai id yang sama.
    @discardableResult
    public static func konfirmasi(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> Transaksi {
        try konfirmasiGabung(perluDicek, context).transaksi
    }

    /// `menggantikan`: id catatan yang dilebur ke Transfer ini; notifikasi "Pencatatan … Berhasil"-nya perlu ditarik.
    public static func konfirmasiGabung(_ perluDicek: PerluDicek, _ context: ModelContext)
        throws -> (transaksi: Transaksi, menggantikan: UUID?)
    {
        // Kartu yang sama bisa tampil di dua tempat; konfirmasi kedua tidak mencatat lagi.
        let id = perluDicek.id
        if let ada = try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })).first {
            return (ada, nil)
        }
        guard !perluDicek.belumPasti else { throw GalatCatat.jenisBelumPasti }
        guard let nominal = perluDicek.nominal, nominal > 0, nominal <= Rupiah.maksimum else { throw GalatCatat.nominalKosong }
        // Pocket yang dihapus diperlakukan seperti belum dipilih: pemilik memilih lagi, kartunya tetap.
        guard let pocket = perluDicek.pocket, !pocket.dihapus else { throw GalatCatat.pocketKosong }
        let jenis = perluDicek.jenis
        let tujuan = jenis == .transfer ? perluDicek.pocketTujuan : nil
        if jenis == .transfer, tujuan == nil || tujuan === pocket || tujuan?.dihapus == true {
            throw GalatCatat.pocketTujuanKosong
        }
        let asal = jenis == .refund && perluDicek.refundDari?.jenis == .pengeluaran ? perluDicek.refundDari : nil
        if jenis == .refund, asal == nil { throw GalatCatat.pengeluaranAsalKosong }
        // Pembayaran Split Bill boleh melewati sisa: uangnya nyata, hitungannya yang dibatasi.
        if let asal, !SplitBill.bagian(asal).contains(where: { $0.pembayaran.contains(id) }),
            nominal > asal.nominal - totalRefund(asal)
        {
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
        let diketik = NamaDiketik.ada(id)
        if !diketik, jenis == .pengeluaran, perluDicek.namaTerbaca == nil, let kategori, try judulKategori(judul, context) {
            judul = "Bayar " + kategori.namaTampil
        }
        if !diketik, jenis == .transfer, try judul == "Transfer" || judulPasanganPocket(judul, context) {
            judul = tujuan.map { "\(pocket.nama) ke \($0.nama)" } ?? "Transfer"
        }
        // Tidak disimpan diam-diam: peringatkan dulu (QA 141). Yang punya Refund atau Bills tidak bisa digantikan,
        // jadi Transfer akan menghitung uangnya dua kali (QA 142).
        if let berubah = try pasanganBerubah(perluDicek, context) {
            if terikat(berubah) || berubah.bills?.pemasukan == false { throw GalatCatat.pasanganTerikat }
            if sudahDiperingatkan.withLock({ $0.insert(perluDicek.id).inserted }) { throw GalatCatat.pasanganBerubah }
        }
        // "Sudah" bisa ditekan selagi popup menunggu: diperingatkan dulu, tidak dicatat dua kali.
        let (lunas, ragu) = try putusanBills(perluDicek, context)
        if lunas != nil || ragu, sudahDiperingatkan.withLock({ $0.insert(perluDicek.id).inserted }) {
            throw GalatCatat.miripBills
        }
        let lama = try akanDiganti(perluDicek, context)
        // Disimpan selagi "Mirip" dengan sebuah Transfer: pemilik bilang beda.
        var beda = false
        if perluDicek.sumber == .notifikasi, jenis == .pengeluaran || jenis == .pemasukan {
            let tercatat = try mirip(perluDicek, context)
            beda = try tercatat.map { $0.jenis == .transfer } ?? (miripMenunggu(perluDicek, context)?.jenis == .transfer)
        }
        // Biaya admin ikut dalam simpan yang sama, dari Pocket yang dipilih. Yang Mirip tetap menunggu sendiri.
        if jenis == .pengeluaran || jenis == .transfer, let anak = try biaya(perluDicek, context),
            let n = anak.nominal, n > 0, n <= Rupiah.maksimum
        {
            // `jenisDipilih` pada biaya: dipindahkan dari kartu yang dilewati, Pocket pembayarnya tetap.
            let pocket = anak.jenisDipilih && anak.pocket?.dihapus != true ? anak.pocket ?? pocket : pocket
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
        // Pembayaran Split Bill tidak diajarkan sebagai kebiasaan nama itu.
        let bayarSplit = try asal != nil && SplitBill.orangBayar(id, context) != nil
        if jenis != .refund { try SplitBill.lepas(id, context) }
        if perluDicek.jenisDipilih, !bayarSplit, let sidik = perluDicek.sidik {
            // Pilihan terbaru menimpa yang lama (sidik unik).
            if let masuk = Kebiasaan.arah(sidik) {
                if let nama = perluDicek.namaTerbaca { try Kebiasaan.ingat(nama, masuk: masuk, jenis, context) }
            } else {
                context.insert(IngatanJenis(sidik: sidik, jenis: jenis))
            }
        }
        // Di atas catatan lunas yang mirip, ini "Beda, simpan": Pengeluaran biasa, tanpa kaitan ke Bills.
        // Dibuka dari susulan "Sudah": jatuh tempo yang dijawab, kecuali Kategorinya diganti ("Salah cocok").
        if let (bills, tempo) = try Kabar.dariSudah(perluDicek, context) {
            if !KelolaBills.bedaKategori(kategori, bills) {
                transaksi.bills = bills
                transaksi.jatuhTempoDibayar = Calendar.renzo.siang(tempo)
                KelolaBills.ingat(transaksi.namaTerbaca, bills)
                Kabar.sudahDibayar(bills, context)
            }
            Kabar.lupakanDariSudah(id)
        } else if lunas == nil, !ragu, perluDicek.sidikGambar?.hasPrefix(tandaBukanBayar) != true {
            try KelolaBills.hubungkan(
                transaksi, chat: perluDicek.namaApp.map(punyaChat) == true,
                autodebet: perluDicek.sidikGambar?.hasPrefix(tandaAutodebet) == true, context)
        }
        var digantikan: UUID?
        var pasangan: UUID?
        if jenis == .transfer, let diganti = perluDicek.gantikan, let tujuan,
            try masihPasangan(diganti, nominal, pocket, tujuan, context)
        {
            pasangan = diganti
            try pindahBiaya(dari: diganti, ke: transaksi.id, context)
            try hapus(diganti, context)
            transaksi.notifikasiDibuang = true
            digantikan = diganti
        }
        context.delete(perluDicek)
        if jenis == .transfer, !transaksi.notifikasiDibuang, let tujuan,
            let kartu = try pasanganDiPerluDicek(
                nominal, transaksi.tanggal, pengirim: transaksi.pengirim, pocket, tujuan, kecuali: perluDicek, context)
        {
            pasangan = kartu.id
            context.delete(kartu)
            transaksi.notifikasiDibuang = true
        }
        // Termasuk kartu yang Jenisnya diubah pemilik jadi Transfer: kartu biasa di sisi lain ikut dibersihkan.
        // Sudah menggantikan sebuah catatan: kartu di sisi lain tidak ikut hilang.
        if jenis == .transfer, !transaksi.notifikasiDibuang, lama == nil, let tujuan,
            let kartu = try kartuSisiLain(
                perluDicek, transaksi.nominal, transaksi.tanggal, pengirim: transaksi.pengirim, pocket, tujuan, context)
        {
            pasangan = kartu.id
            context.delete(kartu)
            transaksi.notifikasiDibuang = true
        }
        if let lama, lama.id != digantikan {
            digantikan = lama.id
            try pindahBiaya(dari: lama.id, ke: transaksi.id, context)
            context.delete(lama)
            transaksi.notifikasiDibuang = true
        }
        // Tercatat lewat kartu: ditandai juga, supaya editan pemilik sesudahnya dikenali.
        transaksi.jejakOtomatis = tandaKartu + (beda ? tandaBeda : "") + jejak(transaksi)
        if let digantikan { Kabar.gantiBaris(digantikan, ke: transaksi, context) }
        try context.simpanAtauBatal()
        // Transfer antar kantong: nama kantong tujuan ikut diingat, supaya tidak ditanya lagi.
        let ditunggu = PengenalPocket.selesai(id)
        // Lawannya di sisi seberang pengenal yang ditunggu.
        if let lawan = PengenalPocket.selesaiLawan(id), let ditunggu, jenis == .transfer,
            let milik = ditunggu.masuk ? pocket : tujuan
        {
            PengenalPocket.ingat(lawan.pengenal, app: lawan.app, milik)
        }
        if let tunggu = ditunggu,
            let milik = tunggu.masuk && jenis == .transfer ? tujuan : pocket
        {
            PengenalPocket.ingat(tunggu.pengenal, app: tunggu.app, milik)
        }
        // Pengenal kartu pasangan yang ikut dibersihkan, supaya tidak ditanya lagi. Hanya bila Pocket di sisinya
        // memang tersambung ke app kartu itu.
        if let pasangan, let tunggu = PengenalPocket.selesai(pasangan), let milik = tunggu.masuk ? tujuan : pocket,
            try sambungan(tunggu.app, context).contains(where: { $0.pocket === milik })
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
                // Sub "Admin" yang dibuat lagi tidak bertanda: dikenali dari namanya, sama dengan `kategoriDisarankan`.
                && ($0.kategori?.tanda == "admin" || $0.kategori.map { NamaTeks.sama($0.nama, "Admin") } == true
                    || $0.judul == Pembaca.judulBiaya)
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
        penyeimbang.nominal = KelolaBills.nominalPenyeimbang(t)
        penyeimbang.pocket = t.pocket
    }

    /// Baris "Menggantikan" di kartu: Judul dan jam catatan yang akan terhapus, supaya jelas yang mana.
    public static func barisDiganti(_ t: Transaksi) -> String {
        barisDiganti(t.judul, t.jenis, t.tanggal)
    }

    private static func barisDiganti(_ judul: String, _ jenis: JenisTransaksi, _ tanggal: Date) -> String {
        let judul = !judul.isEmpty ? judul : jenis == .pemasukan ? "Pemasukan" : "Pengeluaran"
        let jam = Calendar.renzo.dateComponents([.hour, .minute], from: tanggal)
        return judul + String(format: " · %02d.%02d", jam.hour ?? 0, jam.minute ?? 0)
    }

    /// Sama, untuk kartu Transfer: catatan atau kartu menunggu yang akan hilang bila dikonfirmasi.
    public static func barisDiganti(_ p: PerluDicek, _ context: ModelContext) throws -> String? {
        if let t = try akanDiganti(p, context) { return barisDiganti(t) }
        return try kartuDilebur(p, context).map { barisDiganti($0.judul, $0.jenis, $0.tanggal) }
    }

    /// Kartu uang keluar atau masuk yang ikut dihapus `konfirmasiGabung`, urutannya sama.
    private static func kartuDilebur(_ p: PerluDicek, _ context: ModelContext) throws -> PerluDicek? {
        guard p.jenis == .transfer, let nominal = p.nominal, let dari = p.pocket, let ke = p.pocketTujuan, dari !== ke
        else { return nil }
        if let id = p.gantikan, try masihPasangan(id, nominal, dari, ke, context) {
            return try context.fetch(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.id == id })).first
        }
        let (tanggal, asal) = (tanggalSah(p.tanggal), pengirim(p))
        guard p.sumber == .notifikasi,
            try pasanganDiPerluDicek(nominal, tanggal, pengirim: asal, dari, ke, kecuali: p, context) == nil,
            let kartu = try kartuSisiLain(p, nominal, tanggal, pengirim: asal, dari, ke, context), kartu.jenis != .transfer
        else { return nil }
        return kartu
    }

    /// Refund toko dan uang Split Bill, paling banyak sebesar nominalnya.
    public static func totalRefund(_ pengeluaran: Transaksi) -> Int {
        min(pengeluaran.nominal, pengeluaran.refund.reduce(0) { $0 + $1.nominal })
    }

    /// Ber-Refund atau ber-Split Bill: tidak boleh dilebur ke Transfer.
    public static func terikat(_ t: Transaksi) -> Bool { !t.refund.isEmpty || SplitBill.punyaSplit(t) }

    /// Dipanggil sebelum mengubah Transaksi yang sudah tercatat.
    public static func periksaUbah(_ t: Transaksi, jenis: JenisTransaksi, nominal: Int) throws {
        let split = SplitBill.bagian(t)
        if !split.isEmpty {
            if jenis != .pengeluaran { throw GalatCatat.adaSplit }
            if nominal != t.nominal, nominal != split.reduce(0, { $0 + $1.nominal }) {
                throw GalatCatat.splitBelumCocok
            }
        }
        if t.kompensasi != nil && jenis != t.jenis
            || t.modelContext.map({ KelolaBills.pembayaran(penyeimbang: t, $0) != nil }) == true
        {
            throw GalatCatat.penyeimbang
        }
        let minimal = totalRefund(t)
        if minimal > 0, jenis != .pengeluaran || nominal < minimal { throw GalatCatat.dibawahRefund(minimal: minimal) }
        // Bukan Pengeluaran lagi: Refund yang masih menunggu dilepas, ikut tersimpan bersama editnya.
        if jenis != .pengeluaran { for menunggu in t.perluDicekRefund { menunggu.refundDari = nil } }
        // Jenis diganti: bukan lagi pembayaran Bills atau uang jadwalnya.
        if jenis != t.jenis { KelolaBills.lepasTanpaSimpan(t) }
    }

    /// Menghapus Transaksi beserta Refund-nya dalam satu simpan. Hasilnya id yang terhapus, untuk menarik
    /// notifikasinya.
    public static func hapusTransaksi(_ t: Transaksi, _ context: ModelContext) throws -> [UUID] {
        if KelolaBills.pembayaran(penyeimbang: t, context) != nil { throw GalatCatat.penyeimbang }
        // Biaya admin yang tercatat bersamanya ikut: dibaca lagi, biayanya tidak boleh jadi dua.
        let biaya = try biayaTercatat(t, context)
        let semua = t.refund + [t] + [KelolaBills.penyeimbang(t)].compactMap { $0 } + (biaya.map { $0.refund + [$0] } ?? [])
        let id = semua.map(\.id)
        // Kartu pembayaran yang masih menunggu kembali jadi uang masuk biasa. Sebelum salinan Undo dibuat, supaya
        // Undo tidak menempelkan Pengeluaran asal lagi.
        for x in semua { for b in SplitBill.bagian(x) { try SplitBill.lepasKartu(b, context) } }
        let urungan = Urungan.transaksi(semua)
        semua.forEach(context.delete)
        try context.simpanAtauBatal()
        Urungan.terakhir = urungan
        return id
    }

    /// "Sama, lewati" di kartu Mirip transaksi, atau hapus dari Perlu dicek.
    public static func lewati(_ perluDicek: PerluDicek, dihapus: Bool = false, _ context: ModelContext) throws {
        // "Sama, lewati" pada catatan "Tandai lunas": sudah dicocokkan, notifikasi berikutnya tidak ditahan lagi.
        let mirip = try mirip(perluDicek, context)
        // Dihapus pemilik: biayanya ikut. Pada "Sama, lewati" atas catatan, biayanya ikut hanya bila catatan itu sudah
        // punya biaya senominal; selain itu belum tentu sudah tercatat. Atas kartu yang masih menunggu, biayanya
        // pindah ke kartu itu bila ia belum punya; bila punyanya berbeda nominal, biayanya tetap menunggu.
        var anak = try biaya(perluDicek, context)
        if !dihapus, let mirip, let a = anak, try biayaTercatat(mirip, context)?.nominal != a.nominal { anak = nil }
        var pindah: (anak: PerluDicek, ke: UUID)?
        if !dihapus, mirip == nil, let a = anak, let kembar = try miripMenunggu(perluDicek, context) {
            switch try biaya(kembar, context)?.nominal {
            case nil: (anak, pindah) = (nil, (a, kembar.id))
            case a.nominal: break
            // Biaya berbeda belum tentu biaya yang sama: menunggu sebagai kartu sendiri.
            default: anak = nil
            }
        }
        let id = perluDicek.id
        let tunggu = PengenalPocket.selesai(id)
        let urungan = Urungan.hasilBaca([perluDicek] + [anak].compactMap { $0 }, mirip: mirip, tunggu: tunggu, pindah: pindah?.anak)
        if let pindah { (pindah.anak.indukBiaya, pindah.anak.jenisDipilih) = (pindah.ke, true) }
        if let mirip, lunasBelumDicocokkan(mirip) { mirip.jejakOtomatis = dicocokkan }
        // Kedua sisinya sudah berkabar: tidak menandai lagi. Kabar ulang dari app yang sama bukan sisi lainnya.
        if let mirip, mirip.jenis == .transfer, perluDicek.sumber == .notifikasi, let sisi = pengirim(perluDicek),
            sisi != mirip.pengirim
        {
            mirip.notifikasiDibuang = true
        }
        if let anak { context.delete(anak) }
        context.delete(perluDicek)
        try context.simpanAtauBatal()
        Kabar.lupakanDariSudah(id)
        Urungan.terakhir = urungan
    }

    // MARK: Tidak Ada di Renzo

    /// Nama kantong atau 4 angka yang terbaca dari notifikasi untuk baris Pocket sisi itu.
    /// Sisi yang masih kosong meminjam pengenal kartu pasangannya yang menunggu.
    public static func pengenalSisi(untuk perluDicek: PerluDicek, tujuan: Bool) -> String? {
        if let sendiri = pengenalSendiri(perluDicek, tujuan: tujuan) { return sendiri }
        guard perluDicek.jenis == .transfer, (tujuan ? perluDicek.pocketTujuan : perluDicek.pocket) == nil,
            let id = perluDicek.gantikan,
            let lain = try? perluDicek.modelContext?.fetch(
                FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.id == id })).first,
            lain.pocket == nil, tujuan == (lain.jenis == .pemasukan)
        else { return nil }
        return PengenalPocket.ditunggu(id)?.pengenal
    }

    private static func pengenalSendiri(_ perluDicek: PerluDicek, tujuan: Bool) -> String? {
        guard perluDicek.sumber == .notifikasi, let tunggu = PengenalPocket.ditunggu(perluDicek.id),
            tujuan == (tunggu.masuk && perluDicek.jenis == .transfer)
        else { return nil }
        return tunggu.pengenal
    }

    /// Ditawarkan di baris Pocket sisi yang pengenalnya terbaca.
    public static func bolehTidakAda(untuk perluDicek: PerluDicek, tujuan: Bool) -> Bool {
        pengenalSendiri(perluDicek, tujuan: tujuan) != nil
    }

    /// Kantong itu dilewati mulai sekarang. Hasil bacanya dibuang bersama biaya adminnya; Transfer ke atau dari
    /// Pocket terdaftar menjadi Pemasukan atau Pengeluaran di Pocket itu. Bisa diurungkan.
    /// Mengembalikan pengenalnya, atau `nil` bila tidak ada.
    @discardableResult
    public static func tidakAdaDiRenzo(_ perluDicek: PerluDicek, _ context: ModelContext) throws -> String? {
        let id = perluDicek.id
        guard perluDicek.sumber == .notifikasi, let tunggu = PengenalPocket.ditunggu(id) else { return nil }
        let sisiMasuk = tunggu.masuk && perluDicek.jenis == .transfer
        // Dari dua notifikasi (`gantikan`), sisi lain sudah punya hasil bacanya sendiri.
        let lain =
            perluDicek.jenis == .transfer && perluDicek.gantikan == nil
            ? (sisiMasuk ? perluDicek.pocket : perluDicek.pocketTujuan) : nil
        let anak = try biaya(perluDicek, context)
        let urungan: Urungan
        if let lain {
            // Biaya admin milik pengirim: ikut dibuang hanya bila kantong itu pengirimnya.
            let buang = sisiMasuk ? nil : anak
            urungan = Urungan.satuSisi(
                perluDicek, biaya: buang.map { Urungan.hasilBaca([$0], mirip: nil, tunggu: nil) }, tunggu: tunggu)
            if let buang { context.delete(buang) }
            let jenis: JenisTransaksi = sisiMasuk ? .pengeluaran : .pemasukan
            let kategori = try kategoriDisarankan(
                nama: nil, jenis: sisiMasuk ? .pengeluaran : .pemasukan, tebakan: nil, context)
            perluDicek.jenis = jenis
            perluDicek.pocket = lain
            perluDicek.pocketTujuan = nil
            perluDicek.kategori = kategori
            perluDicek.namaTerbaca = nil
            perluDicek.judul =
                PengenalPocket.pindahKantong(id)
                ? "Pindah \(sisiMasuk ? "ke" : "dari") \(tunggu.pengenal)"
                : sisiMasuk ? "Bayar " + (kategori?.namaTampil ?? "Lainnya") : "Pemasukan"
            perluDicek.pengirim = lain.id
        } else {
            urungan = Urungan.hasilBaca(
                [perluDicek] + [anak].compactMap { $0 }, mirip: nil, tunggu: tunggu, dilewatkan: true)
            if let anak { context.delete(anak) }
            context.delete(perluDicek)
        }
        try context.simpanAtauBatal()
        PengenalPocket.selesai(id)
        Kabar.lupakanDariSudah(id)
        PengenalPocket.lewatkan(tunggu.pengenal, app: tunggu.app)
        Urungan.terakhir = urungan
        return tunggu.pengenal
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
                    && t.judul != Pembaca.judulBiaya && t.bills?.pemasukan != false && !terikat(t)
                    // Yang dikonfirmasi lewat kartu juga boleh, tetapi penggantinya selalu lewat kartu.
                    && (t.jejakOtomatis == jejak(t) || t.jejakOtomatis == tandaKartu + jejak(t))
            }
            if calon.count == 1 { return calon[0] }
        }
        return nil
    }

    /// Awalan jejak Transaksi yang dikonfirmasi pemilik: tidak pernah dihapus tanpa kartu.
    static let tandaKartu = "kartu\n"
    /// Sesudah `tandaKartu`: disimpan pemilik selagi "Mirip" dengan Transfer, jadi tidak pernah digantikan atau
    /// dipasangkan otomatis. `sepihak` dan `bolehDigantikan` sudah menolaknya karena jejaknya tidak sama.
    private static let tandaBeda = "beda\n"
    private static func dibedakan(_ t: Transaksi) -> Bool { t.jejakOtomatis?.hasPrefix(tandaKartu + tandaBeda) == true }
    /// Di `sidikGambar` biaya admin yang tercatat bersama induknya.
    private static let tandaBiaya = "biaya\n"
    /// Di depan `sidikGambar`: gambarnya tanpa jam yang pasti.
    private static let tandaJamKira = "jamkira\n"
    /// Di depan `sidikGambar`: nominalnya perlu dicek pemilik.
    private static let tandaRagu = "ragu\n"
    /// Di depan `sidikGambar`: teks notifikasinya menyebut autodebet atau tagihan.
    static let tandaAutodebet = "autodebet\n"
    /// Di depan `sidikGambar`: teksnya bukan bukti pembayaran, jadi tidak melunasi Bills.
    private static let tandaBukanBayar = "bukanbayar\n"
    /// Di depan `sidikGambar`: belanja, tagihan, atau uang masuk yang bukan pindahan; tidak dipasangkan jadi Transfer.
    private static let tandaBukanPindah = "belanja\n"
    /// Penanda: kalimat notifikasinya tidak menyebut transfer, top up, atau isi saldo.
    private static let tandaTanpaSebutan = "tanpasebut\n"

    /// Cadangan tidak membawa jejak, jadi catatan hasil baca yang dipulihkan bisa saja pernah diedit:
    /// hanya boleh digantikan lewat kartu.
    static func tandaiDipulihkan(_ t: Transaksi) { t.jejakOtomatis = tandaKartu + jejak(t) }

    static func jejak(_ t: Transaksi) -> String {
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
        belanjaTanpaNama: Bool, menyebut: (Pocket?) -> Bool, _ tanggal: Date,
        _ context: ModelContext
    ) throws -> Bool {
        let cocok = try transaksi(nominal, dekat: tanggal, context).first { t in
            guard t.jenis == .transfer, !t.notifikasiDibuang, t.pengirim != pocket.id,
                (masuk ? t.pocketTujuan : t.pocket)?.id == pocket.id
            else { return false }
            // Belanja atau pemasukan tanpa nama tidak dibuang oleh Transfer yang diketik sendiri.
            guard let lawan else {
                return (tanpaNama || (belanjaTanpaNama && t.sumber != .manual))
                    && menyebut(masuk ? t.pocket : t.pocketTujuan)
            }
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
            // Yang dijadikan Transfer oleh pemilik sendiri tetap kembaran.
            guard p.jenisDipilih || !berdiriSendiri(p) else { return false }
            return lawan == nil ? !belumDipilih && p.namaTerbaca == nil : lawan?.id == (masuk ? dari : ke).id
        }
    }

    /// Kartu uang keluar atau masuk di sisi lain Transfer yang baru dikonfirmasi, hanya bila calonnya tepat satu.
    private static func kartuSisiLain(
        _ sendiri: PerluDicek, _ nominal: Int, _ tanggal: Date, pengirim asal: UUID?, _ dari: Pocket, _ ke: Pocket,
        _ context: ModelContext
    ) throws -> PerluDicek? {
        guard sendiri.sumber == .notifikasi, let app = sendiri.namaApp else { return nil }
        let semua = try context.fetch(FetchDescriptor<PerluDicek>())
        let terpakai = Set(semua.filter { $0 !== sendiri && $0.jenis == .transfer }.compactMap(\.gantikan))
        let calon = try semua.filter { p in
            guard p !== sendiri, p.sumber == .notifikasi, p.nominal == nominal,
                abs(p.tanggal.timeIntervalSince(tanggal)) <= selangMirip, let lain = p.namaApp,
                try !samaApp(app, lain, context)
            else { return false }
            // Kembarannya: sudah Transfer juga, Dari dan Ke sama.
            if p.jenis == .transfer { return p.pocket === dari && p.pocketTujuan === ke && (p.jenisDipilih || !berdiriSendiri(p)) }
            // Kartu biasa hanya bila Transfernya pilihan pemilik, dan di sisi yang berlawanan dengan app-nya.
            guard sendiri.jenisDipilih, asal == dari.id || asal == ke.id else { return false }
            let (arah, sisi) = asal == dari.id ? (JenisTransaksi.pemasukan, ke) : (.pengeluaran, dari)
            guard p.jenis == arah, !berdiriSendiri(p), !p.belumPasti, p.judul != Pembaca.judulBiaya, bolehPasang(p.sidikGambar),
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
                && !terpakai.contains(p.id) && !berdiriSendiri(p)
        }) {
            return p.id
        }
        return try transaksi(nominal, dekat: tanggal, context).first { t in
            t.jenis == arah && t.sumber == .notifikasi && t.namaTerbaca == nil && t.judul != Pembaca.judulBiaya && t.bills?.pemasukan != false && !terikat(t)
                && t.pocket === pocket && !terpakai.contains(t.id) && !dibedakan(t)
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
        return t.map { !dibedakan($0) && !terikat($0) && $0.bills?.pemasukan != false && cocok($0.jenis, $0.nominal, $0.pocket) } ?? false
    }

    // MARK: Transfer antar rekening sendiri

    /// Sisi keluar yang belanja atau tagihan, dan sisi masuk yang bukan pindahan uang sendiri.
    private static func bukanPindah(_ teks: String, _ hasil: HasilBaca) -> Bool {
        let pola =
            hasil.masuk
            ? #"\b(cashback|bunga|gaji|payroll|salary|interest|refund|pengembalian|dikembalikan|hadiah|bonus)\b"#
            : #"\b(qris|merchant|belanja|pembelian|beli|dibeli|pembayaran|bayar|dibayar|membayar|tagihan|paid|payment|purchase)\b|"#
                + KelolaBills.polaAutodebet
        return teks.range(of: pola, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func tanpaSebutan(_ sidik: String?) -> Bool {
        sidik?.contains(tandaTanpaSebutan) == true
    }

    /// Kartu tanpa nama yang tidak dilebur ke Transfer yang menyebut pindahan atau dipilih pemilik: uang keluar yang
    /// kalimatnya tidak menyebut pindahan, dan uang masuk yang jelas bukan pindahan. `pasanganAntarRekening` tidak
    /// memakainya: leburannya selalu lewat popup, dengan baris "Menggantikan".
    private static func berdiriSendiri(_ p: PerluDicek) -> Bool {
        p.namaTerbaca == nil && (p.jenis == .pemasukan ? !bolehPasang(p.sidikGambar) : tanpaSebutan(p.sidikGambar))
    }

    private static func bolehPasang(_ sidik: String?) -> Bool {
        sidik?.contains(tandaBukanPindah) != true
    }

    /// Kedua sisi punya kata yang tidak ada di sisi lain, juga bukan singkatan atau potongannya.
    private static func duaOrang(_ a: Set<String>, _ b: Set<String>) -> Bool {
        if a.isDisjoint(with: b) { return true }
        let sapaan: Set<String> = ["bpk", "bapak", "ibu", "sdr", "sdri", "tn", "ny", "nn", "hj", "h", "pt", "cv"]
        let (x, y) = (a.subtracting(b).subtracting(sapaan), b.subtracting(a).subtracting(sapaan))
        guard !x.isEmpty, !y.isEmpty else { return false }
        return !x.contains { i in y.contains { i.hasPrefix($0) || $0.hasPrefix(i) } }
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
        var calon: [(id: UUID, pocket: Pocket?, nama: String?, app: String)] = []
        // Kartu yang jadi Transfer dari ingatan dan satu sisinya masih kosong: tetap calon pasangan.
        var dariIngatan: [UUID: PerluDicek] = [:]
        func ingatan(_ p: PerluDicek) -> Bool {
            p.jenis == .transfer && !p.jenisDipilih && Kebiasaan.dariIngatan(p.sidik)
                && p.sidik.flatMap(Kebiasaan.arah) == (arah == .pemasukan)
                && (arah == .pemasukan ? p.pocket : p.pocketTujuan) == nil
        }
        for p in menunggu
        where p.sumber == .notifikasi && (p.jenis == arah || ingatan(p)) && !p.belumPasti && p.nominal == nominal
            && abs(p.tanggal.timeIntervalSince(tanggal)) <= selangMirip && p.judul != Pembaca.judulBiaya
            && bolehPasang(p.sidikGambar) && !terpakai.contains(p.id)
        {
            let lain = ingatan(p) && arah == .pemasukan ? p.pocketTujuan : p.pocket
            if ingatan(p) { dariIngatan[p.id] = p }
            if let lain, let pocket {
                if lain !== pocket { calon.append((p.id, lain, p.namaTerbaca, p.namaApp ?? "")) }
                continue
            }
            let appLain = p.namaApp ?? ""
            let pilihan = try boleh(lain, appLain)
            if try !samaApp(app, appLain, context), !sendiri.isEmpty, !pilihan.isEmpty,
                sendiri.union(pilihan).count > 1
            {
                calon.append((p.id, lain, p.namaTerbaca, appLain))
            }
        }
        for t in try transaksi(nominal, dekat: tanggal, context)
        where t.sumber == .notifikasi && t.jenis == arah && t.bills?.pemasukan != false && !terikat(t)
            && t.judul != Pembaca.judulBiaya && bolehPasang(t.sidikGambar) && !terpakai.contains(t.id) && !dibedakan(t)
        {
            // Catatan tidak menyimpan app-nya: bila sisi ini belum diketahui, Pocket milik app ini dianggap app sama.
            if let lain = t.pocket, pocket.map({ lain !== $0 }) ?? (!sendiri.isEmpty && !sendiri.contains(lain.id)) {
                calon.append((t.id, lain, t.namaTerbaca, ""))
            }
        }
        // Dua nama yang terbaca tanpa satu kata pun yang sama adalah dua orang. Nama terpotong tetap berbagi kata.
        // Nama yang menyebut bank atau Pocket sisi seberang ("ke Mandiri") bukan nama orang lain.
        func sebutan(_ app: String, _ p: Pocket?) throws -> [String] {
            let pocket = try p.map { [$0] } ?? sambungan(app, context).compactMap(\.pocket)
            // Catatan tidak menyimpan app-nya: dipakai app yang tersambung ke Pocket-nya.
            return NamaTeks.kata(app) + pocket.flatMap { p in ([p.nama] + p.aplikasi.map(\.app)).flatMap(NamaTeks.kata) }
        }
        let sini = try sebutan(app, pocket)
        try calon.removeAll { satu in
            guard let nama, let lain = satu.nama else { return false }
            let (a, b) = (Set(NamaTeks.kata(nama)), Set(NamaTeks.kata(lain)))
            return try duaOrang(a, b) && a.isDisjoint(with: sebutan(satu.app, satu.pocket)) && b.isDisjoint(with: sini)
                && !Kebiasaan.mungkinSendiri(nama, context) && !Kebiasaan.mungkinSendiri(lain, context)
        }
        guard calon.count == 1, let satu = calon.first else { return nil }
        // Uang keluar dengan nama Bills adalah pembayaran, bukan pindahan.
        if let keluar = arah == .pemasukan ? nama : satu.nama,
            try context.fetch(FetchDescriptor<Bills>()).contains(where: { !$0.pemasukan && NamaTeks.sama($0.nama, keluar) })
        {
            return nil
        }
        // Kembali ke arah aslinya, supaya pasangannya ditangani seperti biasa.
        if let kartu = dariIngatan[satu.id] {
            kartu.jenis = arah
            kartu.pocket = satu.pocket
            kartu.pocketTujuan = nil
            kartu.kategori = try kategoriDisarankan(
                nama: kartu.namaTerbaca, jenis: arah == .pemasukan ? .pemasukan : .pengeluaran, tebakan: nil, context)
            if !NamaDiketik.ada(kartu.id) { kartu.judul = judulPilihan(arah, kartu.namaTerbaca) ?? kartu.judul }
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
    private static func calonLawan(_ nama: String, _ lain: [Pocket], sebutanBank: Bool, _ context: ModelContext) throws
        -> (calon: [Pocket], ragu: Bool)
    {
        let persis = lain.filter { NamaTeks.sama($0.nama, nama) }
        let kata = NamaTeks.kata(nama)
        if !persis.isEmpty || kata.isEmpty { return (persis, persis.count > 1) }
        let dicari = " " + kata.joined(separator: " ") + " "
        // Sebutan bank hanya untuk tujuan rekening pemilik: "Transfer ke BRI" bisa rekening orang lain.
        func memuat(_ app: String) -> Bool {
            (" " + NamaTeks.kata(app).joined(separator: " ") + " ").contains(dicari)
                || sebutanBank && AplikasiDidukung.sebutanBank[app]?.contains { NamaTeks.sama($0, nama) } == true
        }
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
    static func transaksi(_ nominal: Int, dekat tanggal: Date, _ context: ModelContext) throws -> [Transaksi] {
        let (awal, akhir) = (tanggal - selangMirip, tanggal + selangMirip)
        return try context.fetch(
            FetchDescriptor<Transaksi>(
                predicate: #Predicate { $0.nominal == nominal && $0.tanggal >= awal && $0.tanggal <= akhir },
                sortBy: [SortDescriptor(\.tanggal)]))
    }

    private static func pocketAktif(_ context: ModelContext) throws -> [Pocket] {
        try context.fetch(FetchDescriptor<Pocket>(sortBy: [SortDescriptor(\.urutan)])).filter(\.bisaDipilih)
    }

    /// "GoPay" atau "OVO Cash" di app-nya sendiri (juga GoPay di Gojek) bukan lawan transfer, kecuali ada
    /// Pocket lain yang namanya persis begitu.
    private static func menyebutDiri(_ nama: String, _ app: String, _ context: ModelContext) throws -> Bool {
        let diri = [app] + (["Gojek": "GoPay", "Shopee": "ShopeePay"][app].map { [$0] } ?? [])
        guard diri.contains(where: { NamaTeks.kata(nama).starts(with: NamaTeks.kata($0)) }) else { return false }
        return try diri.contains { NamaTeks.sama($0, nama) }
            || !pocketAktif(context).contains { NamaTeks.sama($0.nama, nama) }
    }

    /// "Kantong Jajan" cocok dengan Pocket "Jago Jajan". Tepat satu, atau tidak diisi; 4 angka tidak pernah ditebak.
    private static func pocketBernama(_ pengenal: String, _ tersambung: [AplikasiNotifikasi]) -> Pocket? {
        guard pengenal.hasPrefix("Kantong ") else { return nil }
        let kata = Set(NamaTeks.kata(pengenal).dropFirst())
        let calon = tersambung.compactMap(\.pocket).filter {
            $0.bisaDipilih && !kata.isEmpty && kata.isSubset(of: NamaTeks.kata($0.nama))
        }
        return calon.count == 1 ? calon[0] : nil
    }

    /// Pocket untuk satu nama kantong: ingatan bila tepat satu, selain itu nama Pocket yang tersambung.
    private static func pocketKantong(
        _ pengenal: String, app: String, _ tersambung: [AplikasiNotifikasi], _ context: ModelContext
    ) throws -> Pocket? {
        let diingat = try PengenalPocket.cocok(pengenal, app: app, context)
        return diingat.count > 1 ? nil : diingat.first ?? pocketBernama(pengenal, tersambung)
    }

    private static func sambungan(_ app: String, _ context: ModelContext) throws -> [AplikasiNotifikasi] {
        let tercentang = try context.fetch(FetchDescriptor<AplikasiNotifikasi>())
        let nama = AplikasiDidukung.cocokkan(app, tambahan: tercentang.map(\.app))
        return tercentang.filter { $0.app == nama && $0.pocket?.dihapus != true }
    }

    private static func samaApp(_ a: String, _ b: String, _ context: ModelContext) throws -> Bool {
        let tercentang = try context.fetch(FetchDescriptor<AplikasiNotifikasi>()).map(\.app)
        func baku(_ app: String) -> String { AplikasiDidukung.cocokkan(app, tambahan: tercentang) ?? app }
        return NamaTeks.sama(baku(a), baku(b))
    }

    /// Nama Pocket yang tersambung ke app itu, untuk `Pembaca`: pengirim bernama itu adalah pemilik sendiri.
    public static func namaPocket(app: String, _ context: ModelContext) throws -> [String] {
        try sambungan(app, context).compactMap(\.pocket?.nama)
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
            if !boleh.isEmpty, boleh.count > 1 || PengenalPocket.ditunggu(lain.id) == nil { return boleh }
        }
        guard masuk || perluDicek.pengirim == dipilihKeluar, let app = perluDicek.namaApp,
            tujuan == (masuk && perluDicek.jenis == .transfer)
        else { return nil }
        let boleh = try sambungan(app, context).compactMap(\.pocket).sorted { $0.urutan < $1.urutan }
        // Satu Pocket saja tidak membatasi kantong yang belum dikenal: bisa milik Pocket lain.
        return boleh.count > 1 || !boleh.isEmpty && PengenalPocket.ditunggu(perluDicek.id) == nil ? boleh : nil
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
