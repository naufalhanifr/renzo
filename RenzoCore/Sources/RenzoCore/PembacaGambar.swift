import Foundation

#if canImport(Vision)
    import Vision
#endif

/// Screenshot bukti transfer atau bayar, dan foto struk. Gambar diolah di memori, tidak ditulis ke berkas.
public enum PembacaGambar {
    /// Teks di gambar, baris demi baris dari atas. Kosong bila tidak ada teks.
    public static func baris(dari gambar: Data) async throws -> [String] {
        try await potongan(dari: gambar).map(\.teks)
    }

    /// Ukuran teks yang sedang dipakai iPhone; banner notifikasi ikut membesar bersamanya.
    public enum UkuranTeks: Sendable {
        /// Sampai Large, XL sampai XXXL, dan ukuran aksesibilitas atau yang tidak dikenali.
        case biasa, sedang, besar
    }

    /// Untuk potret layar otomatis: `tertutup` banyaknya baris teratas di daerah banner notifikasi.
    public static func barisLayar(dari gambar: Data, ukuran: UkuranTeks) async throws -> (baris: [String], tertutup: Int) {
        let hasil = try await potongan(dari: gambar)
        return (hasil.map(\.teks), tertutup(hasil, ukuran: ukuran))
    }

    /// Tepi bawah banner iOS (isi 2 baris), diukur di simulator sebagai bagian dari tinggi layar: SE, 390, Dynamic
    /// Island. Large: 0,131, 0,141, 0,157. XL: 0,141, 0,148, 0,165. XXL: 0,151, 0,156, 0,173. XXXL: 0,162, 0,164,
    /// 0,181. Aksesibilitas terbesar: 0,41, 0,36, 0,44. Dipakai nilai tertinggi tiap tingkat plus sedikit jarak:
    /// salah ke arah ini hanya membuat namanya kosong.
    /// `atas`: tepi atas baris, dihitung dari bawah gambar (0 sampai 1).
    static func tertutup(_ baris: [(teks: String, atas: CGFloat)], ukuran: UkuranTeks) -> Int {
        let batas: CGFloat =
            switch ukuran {
            case .biasa: 0.17
            case .sedang: 0.2
            case .besar: 0.45
            }
        return baris.prefix { 1 - $0.atas < batas }.count
    }

    private static func potongan(dari gambar: Data) async throws -> [(teks: String, atas: CGFloat)] {
        var permintaan = RecognizeTextRequest()
        permintaan.recognitionLanguages = [Locale.Language(identifier: "id-ID"), Locale.Language(identifier: "en-US")]
        let hasil = try await permintaan.perform(on: gambar)
        return susunBerletak(
            hasil.compactMap { amatan in
                guard let teks = amatan.topCandidates(1).first?.string else { return nil }
                let k = amatan.boundingBox
                return (teks, CGRect(x: k.origin.x, y: k.origin.y, width: k.width, height: k.height))
            })
    }

    /// Label dan nilainya sering sejajar (kiri dan kanan): disatukan jadi satu baris. y Vision dihitung dari bawah.
    static func susun(_ potongan: [(teks: String, kotak: CGRect)]) -> [String] { susunBerletak(potongan).map(\.teks) }

    static func susunBerletak(_ potongan: [(teks: String, kotak: CGRect)]) -> [(teks: String, atas: CGFloat)] {
        var baris: [[(teks: String, kotak: CGRect)]] = []
        var tengah: [CGFloat] = []
        for p in potongan.sorted(by: { $0.kotak.minY > $1.kotak.minY }) {
            if let t = tengah.last, abs(t - p.kotak.midY) < p.kotak.height / 2 {
                baris[baris.count - 1].append(p)
            } else {
                baris.append([p])
                tengah.append(p.kotak.midY)
            }
        }
        baris = baris.map { $0.sorted { $0.kotak.minX < $1.kotak.minX } }

        // Nama panjang di kolom kanan yang turun ke baris kedua: satu nilai, bukan dua baris. Hanya bila hurufnya
        // sama besar, rata kiri atau kanan, rapat, dan tanpa angka. Selain itu dibiarkan.
        func sambungan(_ a: (teks: String, kotak: CGRect), _ b: (teks: String, kotak: CGRect), jarak: CGFloat) -> Bool {
            let (x, y) = (a.kotak, b.kotak)
            return [a.teks, b.teks].allSatisfy { $0.contains(where: \.isLetter) && !$0.contains(where: \.isNumber) }
                && abs(x.height - y.height) < 0.2 * x.height
                && min(abs(x.minX - y.minX), abs(x.maxX - y.maxX)) < 0.02 && x.minY - y.maxY < jarak * x.height
        }
        var i = 0
        while i + 1 < baris.count {
            let (atas, bawah) = (baris[i], baris[i + 1])
            if atas.count == 2, bawah.count == 1, bawah[0].kotak.minX > atas[0].kotak.maxX,
                sambungan(atas[1], bawah[0], jarak: 0.8)
            {
                // Label sejajar dengan baris pertama nilainya.
                baris[i] += bawah
                baris.remove(at: i + 1)
            } else if i + 2 < baris.count, atas.count == 1, bawah.count == 1, baris[i + 2].count == 1,
                atas[0].teks.memuat(Pembaca.labelNamaLayar + #"$"#),
                abs(bawah[0].kotak.minX - baris[i + 2][0].kotak.minX) < 0.02,
                !baris[i + 2][0].teks.memuat(Pembaca.bukanSambungan),
                sambungan(bawah[0], baris[i + 2][0], jarak: 0.8)
            {
                // Label di atas dua baris nilainya.
                baris[i + 1] += baris[i + 2]
                baris.remove(at: i + 2)
            } else if i + 2 < baris.count, atas.count == 1, bawah.count == 1, baris[i + 2].count == 1,
                atas[0].kotak.minX > bawah[0].kotak.maxX, baris[i + 2][0].kotak.minX > bawah[0].kotak.maxX,
                sambungan(atas[0], baris[i + 2][0], jarak: 1.2)
            {
                // Label di tengah dua baris nilainya.
                baris[i] = bawah + atas + baris[i + 2]
                baris.removeSubrange((i + 1)...(i + 2))
            }
            i += 1
        }
        return baris.map { ($0.map(\.teks).joined(separator: " "), $0.map(\.kotak.maxY).max() ?? 0) }
    }
}

extension Pembaca {
    /// `nil` bila tidak ada satu pun isian yang terbaca, atau bukti transaksinya gagal atau tertunda.
    public static func baca(baris: [String], diterima: Date, kalender: Calendar = .renzo) -> HasilBaca? {
        let baris = potong(baris).map(rapikan).filter { !$0.isEmpty }
        let semua = baris.joined(separator: "\n")
        guard !semua.memuat(#"\b(gagal|ditolak|failed|declined|tertunda|pending|dibatalkan|belum (ber)?hasil|tidak berhasil)\b"#)
        else { return nil }

        /// Angka di baris berlabel itu, atau di baris sesudahnya bila labelnya berdiri sendiri. Dari bawah ke atas.
        func angkaBerlabel(_ label: String) -> [(baris: Int, nilai: Int)] {
            baris.indices.reversed().filter { baris[$0].memuat(#"^\W*("# + label + #")\b"#) }.compactMap { i in
                if let n = angkaBaris(baris[i]) { return (i, n) }
                // "Biaya admin Gratis" atau "Rp 0" sudah punya nilai: angka di bawahnya milik baris lain.
                if baris[i].memuat(#"\b(gratis|free)\b|(\brp\.?|\bidr|:)\s*0(?![\d.,])|\s0$"#) { return nil }
                return i + 1 < baris.count ? angkaBaris(baris[i + 1]).map { (i, $0) } : nil
            }
        }
        let biaya = angkaBerlabel("biaya admin|biaya administrasi|biaya transfer|biaya layanan|admin fee|biaya")
            .first { !baris[$0.baris].memuat(sudahDihitung) }?.nilai
        let pokok = angkaBerlabel("nominal( transfer)?|jumlah( transfer)?|amount").first
        let jelasDibayar = #"grand total|total (yang |harus |sudah |telah )*(di)?bayar|total pembayaran|total akhir"#
        let dibayar = angkaBerlabel(jelasDibayar)
        // Tanpa yang jelas bukan uang keluar.
        /// "Total Limit Tersisa", "Total Saldo", dan sejenisnya bukan uang yang keluar, di mana pun katanya.
        func bukanBayar(_ i: Int) -> Bool {
            let label = String(baris[i].prefix { !$0.isNumber })
            // "Total Potong Saldo" justru yang dibayar.
            let dariSaldo = label.memuat(#"\b(potong|dipotong|terpotong|pakai|dipakai|debet|didebet|debit|didebit|dari|via)( dari)? (saldo|tabungan)\b"#)
            return label.memuat(#"\b(limit|sisa|tersisa|kuota|aset|portofolio|investasi|pinjaman|bulan ini|tahun ini)\b"#)
                || !dariSaldo && label.memuat(#"\b(saldo|balance|tabungan)\b"#)
        }
        let lainnya = angkaBerlabel(
            #"total(?!\W*(saldo|balance|pengeluaran|pemasukan|diskon|discount|hemat|penghematan|saving|potongan|voucher|cashback|biaya|poin|point|qty|item|kembali))"#)
            .filter { !bukanBayar($0.baris) }
        // "Total Biaya" biasanya jumlah akhir, jadi yang paling bawah dipakai. Hanya jumlah biayanya bila nilainya
        // paling banyak setengah total di atasnya, tanpa tanda potongan di gambar dan tanpa angka lain di antaranya.
        // shortcut: batas setengah itu tebakan; ganti bila ada bukti bayar asli yang salah terbaca.
        let adaPotongan = semua.memuat(
            #"\b(diskon|discount|disc|potongan|voucher|kupon|promo|cashback|koin|coins?|poin|points?|hemat|subsidi|gratis|bonus|reward|dp|uang muka)\b|[-−–]\s*(rp\.?|idr)?\s*\d{1,3}[.,]\d{3}"#)
        // Angka di baris sendiri: labelnya di baris atasnya.
        func labelBaris(_ i: Int) -> String {
            i > 0 && baris[i].memuat(#"^\W*(rp|idr)?[^\p{L}]*$"#) ? baris[i - 1] : baris[i]
        }
        func angkaLainBaris(_ i: Int) -> Bool {
            guard baris[i].memuat(#"\d[.,]\d{3}"#) else { return false }
            return !labelBaris(i).memuat(#"\b(biaya|admin|fee|ongkir|ongkos|tunai|cash|kembali(an)?)\b|^\W*total\b"#)
        }
        let angkaLain = baris.indices.map(angkaLainBaris)
        let semuaBiaya = angkaBerlabel("total biaya")
        let totalBiaya = semuaBiaya.filter { b in
            guard let t = lainnya.first else { return true }
            return b.baris > t.baris
                && (b.nilai > t.nilai / 2 || adaPotongan || ((t.baris + 1)..<b.baris).contains { angkaLain[$0] })
        }
        let semuaTotal = dibayar + totalBiaya + lainnya
        var nominal: Int?, terpisah: Int?
        if let p = pokok {
            // Nominal + biaya = total: terpisah. Total = nominal: biayanya sudah termasuk.
            let jumlah = biaya.map { p.nilai + $0 }
            (nominal, terpisah) = (p.nilai, biaya)
            if !semuaTotal.contains(where: { $0.nilai == jumlah }) {
                // "Total" polos atau total yang dibayar di bawah Nominal mengalahkannya; "Total Tagihan" tidak.
                let akhir = dibayar + angkaBerlabel(#"total(?=\s*($|:|rp|idr|\d))"#)
                // "Nominal" lalu "Total Biaya" kecil, tanpa total lain: itu biayanya.
                if biaya == nil, dibayar.isEmpty, lainnya.isEmpty, !adaPotongan,
                    let b = semuaBiaya.first(where: { $0.baris > p.baris && $0.nilai <= p.nilai / 2 }),
                    !((p.baris + 1)..<b.baris).contains { angkaLain[$0] }
                {
                    terpisah = b.nilai
                } else if dibayar.isEmpty, lainnya.isEmpty,
                    let b = semuaBiaya.first(where: { $0.baris > p.baris && $0.nilai > p.nilai })
                {
                    // Lebih besar dari nominalnya: bukan jumlah biaya, melainkan jumlah akhir.
                    (nominal, terpisah) = (b.nilai, nil)
                } else if semuaTotal.contains(where: { $0.nilai == p.nilai }) {
                    terpisah = nil
                } else if let t = akhir.first(where: { $0.baris > p.baris }) {
                    (nominal, terpisah) = (t.nilai, nil)
                }
            }
        } else if let t = semuaTotal.first {
            nominal = t.nilai
        } else {
            // Total yang tidak dikenali di atas tidak boleh masuk lewat sini, juga bila angkanya di baris bawahnya.
            let totalLain = { (b: String) in b.memuat(#"^\W*total\b"#) }
            let berRupiah = Set(
                baris.indices.filter { i in
                    baris[i].memuat(#"\b(rp|idr)\b|\brp\.?\s?\d"#) && !totalLain(baris[i])
                        && !(i > 0 && totalLain(baris[i - 1]) && angkaBaris(baris[i - 1]) == nil)
                }.compactMap { angkaBaris(baris[$0]) })
            nominal = berRupiah.count == 1 ? berRupiah.first : nil
            terpisah = nominal == biaya ? nil : biaya
        }

        // Hubungan angkanya mengalahkan tebakan kata: yang di atas dikurangi yang di bawahnya sama dengan "Total Biaya"
        // berarti itu jumlah akhir. Tanpa bukti ke arah mana pun, nominalnya ditandai untuk dicek.
        /// "Dibayar", "Jumlah Bayar", "Bayar", atau "Nominal" terhadap total, biaya, potongan, sisa, dan kembalian.
        /// `nominal` kosong: angka tebakan dipakai apa adanya.
        func hubunganDibayar() -> (nominal: Int?, biaya: Int?, ragu: Bool)? {
            func nilai(_ i: Int) -> Int? { angkaBaris(baris[i].ganti(#"[-−–]\s*(?=(rp|idr|\d))"#, "")) }
            let bayar = angkaBerlabel(
                #"((sudah|telah|udah) )?(jumlah (yang )?(di)?bayar(kan)?|jumlah pembayaran|nominal( pembayaran)?|dibayar(kan)?|bayar(?!\s+(ke|dengan|pakai|via|dari)))"#
            ).first
            var biayaLain = 0, potongan = 0, sisa = 0, kembali = 0, banyakBiaya = 0
            var uangMuka = false
            for i in baris.indices {
                guard baris[i].memuat(#"\d"#), let n = nilai(i), i != bayar?.baris else { continue }
                let label = labelBaris(i)
                if label.memuat(#"\b(uang muka|dp|down payment)\b"#) { uangMuka = true }
                if label.memuat(#"\b(saldo|balance|limit|kuota|poin|points?)\b"#) { continue }
                if label.memuat(#"\b(kembali(an)?|change)\b"#) {
                    kembali += n
                } else if label.memuat(#"\b(sisa|kurang)\b"#) {
                    sisa += n
                } else if label.memuat(#"\b(diskon|discount|disc|potongan|voucher|kupon|promo|cashback|koin|hemat|subsidi|deposit|dp|uang muka)\b"#)
                    || baris[i].memuat(#"[-−–]\s*(rp\.?|idr)?\s*\d{1,3}[.,]\d{3}"#)
                {
                    potongan += n
                } else if label.memuat(#"\b(biaya|admin|fee|ongkir|ongkos|pajak|ppn|tax|service|layanan)\b"#),
                    !label.memuat(#"^\W*total\b"#), n > 0
                {
                    (biayaLain, banyakBiaya) = (biayaLain + n, banyakBiaya + 1)
                }
            }
            let total = dibayar + lainnya
            func pisah(_ uang: Int, _ b: Int) -> (nominal: Int?, biaya: Int?, ragu: Bool) {
                b > 0 && b < uang ? (uang - b, b, false) : (uang, nil, false)
            }
            if let d = bayar, d.nilai >= 100 {
                let atas = total.filter { $0.baris < d.baris }.map(\.nilai)
                // Subtotal dan Harga ikut membuktikan, tetapi tanpa bukti tidak membuat ragu.
                let pembanding =
                    atas + angkaBerlabel("subtotal|sub total|harga").filter { $0.baris < d.baris }.map(\.nilai)
                if !pembanding.isEmpty {
                    if atas.contains(d.nilai) { return nil }
                    let tambah = biayaLain - potongan - sisa
                    if biayaLain + potongan + sisa > 0, pembanding.contains(d.nilai - tambah) { return pisah(d.nilai, biayaLain) }
                    if kembali > 0, pembanding.contains(d.nilai - kembali) { return (d.nilai - kembali, nil, false) }
                    if biayaLain > 0, let t = pembanding.first(where: { $0 == d.nilai + biayaLain - potongan }) {
                        return pisah(t, t - d.nilai)
                    }
                    if !atas.isEmpty { return (nil, nil, true) }
                }
            }
            // Uang muka dan sisa tanpa baris bayar: tidak ada yang menyebut mana yang dibayar sekarang.
            if bayar == nil, uangMuka, sisa > 0 { return (nil, nil, true) }
            // Dua biaya, atau biaya dan potongan, di bawah Nominal: hanya pasti bila ada total yang membenarkannya.
            guard let p = pokok, banyakBiaya > 1 || banyakBiaya == 1 && potongan > 0 else { return nil }
            let harus = p.nilai + biayaLain - potongan
            return total.contains { $0.nilai == harus } ? pisah(harus, harus - p.nilai) : (nil, nil, true)
        }

        var nominalRagu = false
        if !semuaBiaya.isEmpty {
            // Angka bertanda minus ("-60.000") dibaca tanpa tandanya.
            let angka = baris.indices.compactMap { i in
                angkaBaris(baris[i].ganti(#"[-−–]\s*(?=(rp|idr|\d))"#, "")).map { (baris: i, nilai: $0) }
            }
            let bukanBiaya = angka.filter { !labelBaris($0.baris).memuat(#"\b(biaya|admin|fee|ongkir|ongkos)\b"#) }
            // "Total" dikurangi satu baris sama dengan "Total Biaya". Total = harga + biaya dan sisa sesudah potongan
            // angkanya sama persis, jadi label baris itu yang memutuskan.
            let tunaiKembali = #"\b(tunai|cash|kembali(an)?)\b"#
            let potongan =
                #"\b(diskon|discount|disc|potongan|voucher|kupon|promo|cashback|koin|coins?|poin|points?|hemat|subsidi|gratis|bonus|reward|deposit|dp|uang muka)\b|[-−–]\s*(rp\.?|idr)?\s*\d{1,3}[.,]\d{3}"#
            let harga =
                #"\b(nominal|harga|jumlah|transfer|subtotal|sub total|pembayaran|bayar|belanja|pembelian|amount|tagihan|pokok|pesanan|produk|total)\b"#
            var hubungan: (nominal: Int, biaya: Int?, ragu: Bool)?
            let label = baris.indices.map(labelBaris)
            // Tanda minus ada di baris angkanya, bukan di labelnya.
            let diPotongan = baris.indices.map { label[$0].memuat(potongan) || baris[$0].memuat(potongan) }
            let diHarga = label.map { $0.memuat(harga) }
            let dipakai = angka.filter { !label[$0.baris].memuat(tunaiKembali) }
            let biasa = Set(bukanBiaya.map(\.baris))
            let ongkir = semua.memuat(#"\b(ongkir|ongkos|pengiriman)\b"#)
            var dicoba: Set<Int> = []
            // shortcut: satu nominal biaya dicoba sekali, dari barisnya yang paling bawah.
            for b in semuaBiaya where hubungan == nil && dicoba.insert(b.nilai).inserted {
                let sebelum = dipakai.filter { $0.baris < b.baris }
                let menurutNilai = Dictionary(grouping: sebelum.filter { biasa.contains($0.baris) || diPotongan[$0.baris] }, by: \.nilai)
                var (adaPotongan, berharga, lain) = (false, nil as (total: Int, x: Int)?, nil as (total: Int, x: Int)?)
                for t in sebelum where biasa.contains(t.baris) {
                    for x in menurutNilai[t.nilai - b.nilai] ?? [] where x.baris != t.baris {
                        if diPotongan[x.baris] { adaPotongan = true }
                        if diHarga[x.baris], berharga == nil { berharga = (t.nilai, x.nilai) }
                        if lain == nil { lain = (t.nilai, x.nilai) }
                    }
                }
                if adaPotongan {
                    hubungan = (b.nilai, nil, false)
                } else if let p = berharga {
                    // Ongkos kirim bagian dari belanjanya, bukan biaya admin: tidak dipisah.
                    hubungan = ongkir ? (p.total, nil, false) : (p.x, b.nilai, false)
                } else if let p = lain {
                    // Label tidak dikenal. Biaya di atas seperempat harga tidak wajar: itu sisa yang dibayar.
                    hubungan = b.nilai * 4 > p.x ? (b.nilai, nil, false) : (p.total, nil, true)
                }
            }
            if let h = hubungan {
                (nominal, terpisah, nominalRagu) = (h.nominal, h.biaya, h.ragu)
            } else {
                // Ada angka lebih besar, dan tidak satu pun terbukti "angka lain + Total Biaya".
                let nilai = Set(angka.map(\.nilai))
                let terbesar = bukanBiaya.map(\.nilai).max() ?? 0
                nominalRagu = Set(semuaBiaya.map(\.nilai)).contains { b in
                    terbesar > b && !bukanBiaya.contains { nilai.contains($0.nilai - b) }
                }
            }
        } else if let h = hubunganDibayar() {
            (nominal, terpisah, nominalRagu) = (h.nominal ?? nominal, h.nominal == nil ? terpisah : h.biaya, h.ragu)
        }

        let masuk = semua.memuat(#"\b(dana masuk|uang masuk|diterima dari|transfer masuk|received from)\b"#)
        let isiSaldo = semua.memuat(#"\btop ?up\b|\bisi saldo\b"#)
        let tunai = semua.memuat(#"\b(tarik|penarikan|setor) tunai\b"#)
        let jenis: JenisTransaksi = isiSaldo || tunai ? .transfer : masuk ? .pemasukan : .pengeluaran

        let labelNama = masuk ? "nama pengirim|pengirim|dari" : "nama penerima|penerima|merchant|nama toko|tujuan|ke"
        var nama: String?
        for (i, b) in baris.enumerated() where nama == nil && b.memuat(#"^("# + labelNama + #")\b"#) {
            let sisa = b.ganti(#"^("# + labelNama + #")\b\s*:?\s*"#, "")
            let isi = sisa.isEmpty && i + 1 < baris.count ? baris[i + 1] : sisa
            if isi.memuat(#"\p{L}{2}"#), !hanyaWaktu(isi, orang: true) { nama = isi }
        }
        // Nama toko tanpa label: baris atas yang jelas nama usaha. Selain itu lebih baik kosong.
        // Jam tanpa tanggal di baris pertama: status bar, jadi gambar ini screenshot.
        let adaStatusBar = adaBilahStatus(baris)
        if nama == nil, !masuk, !isiSaldo {
            // Tautan kembali sebaris jam atau tepat di bawahnya; iOS membaca "◀" sebagai angka.
            let calon = tanpaBilahStatus(Array(baris.prefix(4))).map { $0.ganti(sapaan, "") }
            nama = calon.first {
                $0.memuat(#"^(toko|warung|kedai|resto|rumah makan|cafe|kafe|depot|apotek|salon|laundry|bakery|swalayan|minimarket)\b|\b(mart|store|shop|studio)$"#)
                    && angkaBaris($0) == nil
            }
        }
        // Foto struk kertas: baris teratas biasanya nama toko. Di halaman app tebakan itu lebih sering salah.
        let halamanApp = adaStatusBar
            || baris.contains { $0.memuat(#"\b(berhasil|sukses|successful|diterima|sudah dibayar)\b|^\W*(kembali ke|lihat (rincian|detail))\b"#) }
        if nama == nil, !halamanApp, semua.memuat(#"\b(subtotal|kembali(an)?|tunai|kasir)\b"#) {
            nama = namaTeratas(baris)
        }
        if tunai { nama = "Tunai" }
        let terbaca = waktu(semua, kalender)
        let terbacaTanggal = terbaca?.tanggal
        // "Tidak terbaca" hanya bila tidak ada satu pun isian; nominal saja yang kosong diisi pemilik.
        guard nominal != nil || nama != nil || terbacaTanggal != nil
                || baris.contains(where: { angkaBaris($0) != nil })
        else { return nil }
        nama = nama.map(hurufI)
        if let n = nama, n == n.uppercased() { nama = n.capitalized }

        // Judul saja, sama dengan notifikasi. Ada tanda toko atau pembayaran berarti ragu: tetap "Bayar".
        let keOrang = keOrang(semua)

        let judul = nama.map(JudulOtomatis.rapikan).map { n in
            switch jenis {
            case .pemasukan: "Transfer dari " + n
            case .transfer: "Top Up " + n
            default: (keOrang ? "Transfer ke " : "Bayar ") + n
            }
        }
        return HasilBaca(
            nominal: nominal, jenis: jenis, masuk: masuk, namaTerbaca: nama, judul: judul,
            tanggal: terbacaTanggal ?? diterima,
            // Baris biaya di samping belanjanya bukan petunjuk Kategori.
            tebakanKategori: tebakKategori(
                nama,
                biaya != nil && biaya == nominal
                    ? semua
                    : semua.ganti(
                        #"\b(biaya (admin\w*|transfer|layanan|pengiriman|penanganan|lainnya)|admin fee)\b[^\n]*"#, ""),
                jenis),
            biaya: jenis != .pemasukan && nominal != nil ? terpisah : nil,
            // Nominal yang ragu masuk Perlu Dicek "belum pasti".
            pasti: !nominalRagu, jamPasti: terbaca?.pasti == true, nominalRagu: nominalRagu)
    }

    /// Pembaca teks iOS membaca "I" besar sebagai "l" kecil ("luran"). Diganti hanya pada "l" sebelum huruf mati
    /// dan pada "luran", bila nama itu dua kata atau lebih dan semua kata lainnya berawal huruf besar.
    static func hurufI(_ nama: String) -> String {
        var kata = nama.components(separatedBy: " ")
        func kecil(_ k: String) -> Bool { k.first(where: \.isLetter)?.isLowercase == true }
        let salah = kata.indices.filter { kata[$0].memuat(#"^(?-i:l(?=[b-df-hj-np-tv-z])|luran\b)"#) }
        guard kata.count > 1, !kata.indices.contains(where: { !salah.contains($0) && kecil(kata[$0]) }),
            salah.count < kata.count
        else { return nama }
        for i in salah { kata[i] = "I" + kata[i].dropFirst() }
        return kata.joined(separator: " ")
    }

    /// Nama toko di beberapa baris teratas struk; `nil` bila tidak ada yang meyakinkan (QA No 208).
    private static func namaTeratas(_ baris: [String]) -> String? {
        for (i, b) in baris.prefix(5).enumerated() {
            if b.memuat(judulDokumen) || b.memuat(isianStruk) { continue }
            // Daftar barang, alamat, dan isian pembayaran sudah mulai: nama toko tidak ada di bawahnya.
            if angkaBaris(b) != nil
                || b.memuat(#"^\W*(jl|jln|jalan|metode|sumber dana|subtotal|sub total)\b|^\W*(total|harga)\W*$"#)
                || (i + 1 < baris.count && baris[i + 1].memuat(#"^\d+\s*[x×@]"#))
            { return nil }
            // Sapaan yang berdiri sendiri dilewati; yang menyebut tokonya disisakan namanya.
            let nama = b.ganti(sapaan, "")
            // Isian (":" atau "#"), tautan kembali, jam, baris berisi tanggal saja, lalu judul halaman: tidak tersisa kata lain.
            // Label dan waktu sebaris ("Merchant 26 Des 2026") bukan nama toko (QA No 230).
            let sisa = nama.ganti(#"^\W*(nama )?(merchant( name)?|toko|usaha|penerima|pengirim|tujuan)\b\W*"#, "")
            if sisa != nama, hanyaWaktu(sisa), sisa.memuat(#"\d{4}|\d[ /.-]+\p{L}|\b(hari ini|kemarin)\b"#) { continue }
            if nama.memuat(#"\p{L}{3}"#),
                !b.memuat(#"[:#]|^\s*[◀◁◂‹«<←❮•·]|\b(struk|receipt|bukti)\b"#), !b.memuat(polaJamBaris), !b.memuat(polaTanggalSaja),
                nama.ganti(kataJudul, "").memuat(#"\p{L}"#)
            { return nama }
        }
        return nil
    }

    private static func adaBilahStatus(_ baris: [String]) -> Bool {
        baris.first.map { $0.memuat(polaJamBaris) && !$0.memuat(polaTanggalBaris) } ?? false
    }

    /// Tanpa bilah status dan tautan kembali di bawahnya: "◀ GoPay" menyebut app asal, bukan isi halaman (QA No 232).
    static func tanpaBilahStatus(_ baris: [String]) -> [String] {
        guard adaBilahStatus(baris) else { return baris }
        return baris.enumerated().filter { !($0.offset == 0 || $0.offset == 1 && $0.element.memuat(#"^\S\s"#)) }.map(\.element)
    }

    private static let polaJamBaris = #"\b([01]?\d|2[0-3])[:.][0-5]\d\b"#
    private static let bulan = namaBulan + #"\b"#
    private static let polaTanggalBaris = #"\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4}|\b\d{1,2}[ -]"# + bulan
    private static let polaTanggalSaja =
        #"^\W*((tanggal|tgl|date|senin|selasa|rabu|kamis|jumat|jum'at|sabtu|minggu)\W+)*(\d{1,2}[ -]"# + bulan + #"|\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4})[\W\d]*((wib|wita|wit)\b[\W\d]*)?$"#

    /// Ekornya sengaja posesif (`*+`): pengulangan yang tumpang tindih membekukan pembaca (SE No 76).
    private static let judulDokumen =
        #"^\W*((no|nomor)\b\.?\s*)?(sales )?(nota|faktur|bill|invoice|inv|kuitansi|struk|receipt)\b( (penjualan|pembelian|pembayaran|tunai|sales))?([\s.-]*+((no|nomor)\b[\s.-]*+)?(?=[\w/.-]*\d)[\w/.-]*+)?\W*$"#
    /// Hanya isian: diikuti ":", "#", angka, atau berdiri sendiri, supaya "Order Kopi" tetap nama toko.
    private static let isianStruk =
        #"^\W*((kasir|cashier|meja|table|telp|tlp|hp|phone|wa|no|nomor|npwp|tanggal|tgl|date|jam|waktu|time|order|pelanggan|customer|server|pelayan)\b\.?\s*)+([:#]|\d|$)"#

    private static let sapaan =
        #"^\W*(selamat datang di|welcome to)\b\W*|^\W*(selamat (datang|pagi|siang|sore|malam|berbelanja|menikmati)|welcome)\W*$|^\W*(terima kasih|thank you)\b.*"#

    private static let kataJudul =
        #"\b(selesai|success|completed|pembayaran|payment|transaksi|transfer|bayar|rincian|detail|details|ringkasan|summary|pesanan|order|tagihan|belanja|pembelian|invoice|nota|kuitansi|resi|konfirmasi|checkout|lunas|status|info(rmasi)?|qris|kasir|tunai|kembali(an)?)\b"#

    static func keOrang(_ semua: String) -> Bool {
        semua.ganti(#"\bbiaya (transfer|admin\w*)\b"#, "").memuat(#"\btransfer\b|\b(rekening|bank) (tujuan|penerima)\b"#)
            && !semua.memuat(
                #"\b(qris|merchant|toko|warung|kedai|resto|cafe|kafe|struk|subtotal|kasir|kembalian|belanja|pembelian|pembayaran|bayar|mart|store|shop)\b"#)
    }

    /// Angka rupiah terakhir di baris, dengan atau tanpa "Rp". Tanpa "Rp" harus berpemisah ribuan.
    static func angkaBaris(_ baris: String) -> Int? {
        let cocok = baris.semua(
            #"(?:(?:Rp|IDR)\.?\s*(\d{1,3}(?:[.,]\d{3})+|\d+)|(?<![\d.,:/-])(\d{1,3}(?:[.,]\d{3})+))(?:[.,]\d{2})?(?![\d/:-])"#)
        guard let terakhir = cocok.last, let mentah = terakhir.grup[0] ?? terakhir.grup[1],
            let nilai = Int(mentah.filter(\.isNumber)), (1...Rupiah.maksimum).contains(nilai)
        else { return nil }
        return nilai
    }

    /// "19 Des 2026" atau "19/12/2026", dengan jam bila ada.
    static func tanggal(_ teks: String, _ kalender: Calendar) -> Date? { waktu(teks, kalender)?.tanggal }

    /// `pasti`: jamnya milik tanggal itu (sebaris, berlabel, atau tepat di baris sebelahnya), bukan jam status bar
    /// atau jam buka toko.
    static func waktu(_ teks: String, _ kalender: Calendar) -> (tanggal: Date, pasti: Bool)? {
        let bulan = ["jan", "feb", "mar", "apr", "mei", "jun", "jul", "agu", "sep", "okt", "nov", "des"]
        let lain = ["may": 5, "aug": 8, "oct": 10, "dec": 12]
        var k = DateComponents()
        let letak: Range<String.Index>
        let baris = teks.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        // Semuanya dihitung sekali jalan atau sekali per baris: gambar bisa memuat ribuan angka mirip jam.
        func bernomor(_ cocok: [Cocok]) -> [(cocok: Cocok, baris: Int)] {
            var (nomor, sampai) = (0, teks.startIndex)
            return cocok.map { c in
                nomor += teks.utf8[sampai..<c.range.lowerBound].reduce(0) { $1 == 10 ? $0 + 1 : $0 }
                sampai = c.range.lowerBound
                return (c, nomor)
            }
        }
        // Masa berlaku dan rencana bukan waktu transaksi. Labelnya sebaris, atau sendirian di baris atasnya.
        let rencana = baris.map {
            $0.memuat(#"\b(berlaku (sampai|hingga|s/d|sd)|valid (until|till|thru)|kedaluwarsa|kadaluarsa|expired?|exp|jatuh tempo|estimasi)\b"#)
        }
        let bukanTransaksi = baris.indices.map { i in
            rencana[i] || i > 0 && rencana[i - 1] && !baris[i - 1].contains(where: \.isNumber)
        }
        func pertama(_ pola: String) -> (cocok: Cocok, baris: Int)? {
            bernomor(teks.semua(pola)).first { !bukanTransaksi[$0.baris] }
        }
        let barisTanggal: Int
        if let (c, i) = pertama(#"\b(\d{1,2})[ -](jan|feb|mar|apr|mei|may|jun|jul|agu|aug|sep|okt|oct|nov|des|dec)[a-z]*[ -](20\d\d)\b"#) {
            let nama = c.grup[1]!.lowercased()
            (k.day, k.month, k.year) = (Int(c.grup[0]!), bulan.firstIndex(of: nama).map { $0 + 1 } ?? lain[nama], Int(c.grup[2]!))
            (letak, barisTanggal) = (c.range, i)
        } else if let (c, i) = pertama(#"\b(\d{1,2})/(\d{1,2})/(20\d\d)\b"#) {
            (k.day, k.month, k.year) = (Int(c.grup[0]!), Int(c.grup[1]!), Int(c.grup[2]!))
            (letak, barisTanggal) = (c.range, i)
        } else {
            return nil
        }
        // Detik ikut dibaca: tanpa itu "14.05.33" terbaca 05.33.
        let polaJam = #"\b([01]?\d|2[0-3])[:.]([0-5]\d)(?:[:.][0-5]\d)?(?!\d|[.:,]\d)(?: ?([ap])\.?m\b)?"#
        let semuaJam = bernomor(teks.semua(polaJam))
        func antara(_ r: Range<String.Index>) -> Int {
            r.lowerBound >= letak.upperBound
                ? teks.utf8.distance(from: letak.upperBound, to: r.lowerBound)
                : teks.utf8.distance(from: r.upperBound, to: letak.lowerBound)
        }
        /// Jam buka toko atau rentang jam: tidak pernah jam transaksi.
        let rentang = baris.indices.map {
            bukanTransaksi[$0] || baris[$0].memuat(#"\b(buka|tutup|operasional|open|closed?)\b|\d[:.]\d\d\s*[-–—]\s*\d{1,2}[:.]\d\d"#)
        }
        /// Barisnya tanpa jam dan zona waktunya.
        let sisaBaris = baris.map { $0.ganti(polaJam, "").ganti(#"\b(wib|wita|wit)\b"#, "") }
        /// Makin kecil makin pasti; `nil`: tidak pasti.
        func tingkat(_ i: Int) -> Int? {
            guard !rentang[i] else { return nil }
            if i == barisTanggal { return 0 }
            // Di luar baris tanggal, barisnya hanya boleh berisi jam, dengan atau tanpa label waktu transaksi.
            // "Waktu cetak 18:20", "Estimasi tiba 18:30", "Jarak 1.20 km", dan "Pajak 10.00%" bukan jam bayar.
            let sisa = sisaBaris[i]
            if sisa.memuat(#"^\W*(waktu|jam|pukul|pkl|time)( (transaksi|pembayaran|transfer|bayar))?\W*$"#) { return 1 }
            guard !sisa.memuat(#"[\p{L}\p{N}%]"#) else { return nil }
            if i > 0, baris[i - 1].memuat(#"^\W*(waktu|jam|pukul|pkl|time)( (transaksi|pembayaran|transfer|bayar))?\W*$"#) { return 1 }
            // Dua baris teratas milik status bar.
            return i > 1 && abs(i - barisTanggal) == 1 ? 2 : nil
        }
        let tingkatBaris = Dictionary(uniqueKeysWithValues: Set(semuaJam.map(\.baris)).compactMap { i in tingkat(i).map { (i, $0) } })
        let calon = semuaJam.compactMap { c in tingkatBaris[c.baris].map { (jam: c.cocok, tingkat: $0) } }
        let pasti = calon.min {
            ($0.tingkat, $0.jam.range.lowerBound >= letak.upperBound ? 0 : 1, antara($0.jam.range))
                < ($1.tingkat, $1.jam.range.lowerBound >= letak.upperBound ? 0 : 1, antara($1.jam.range))
        }?.jam
        // Tanpa yang pasti, hanya perkiraan: baris berisi jam saja, di luar status bar dulu. Baris berlabel lain dan
        // rentang jam tidak pernah dipakai.
        let barisTelanjang = baris.indices.map { !rentang[$0] && !sisaBaris[$0].memuat(#"[\p{L}\p{N}%]"#) }
        let telanjang = semuaJam.filter { barisTelanjang[$0.baris] }
        let kira = (telanjang.first { $0.baris > 1 } ?? telanjang.first
            // Status bar sering bertulisan lain di sampingnya ("10:15 5G").
            ?? semuaJam.first { $0.baris == 0 && !rentang[0] })?.cocok
        if let c = pasti ?? kira, let j = Int(c.grup[0]!) {
            let sore = c.grup[2]?.lowercased()
            (k.hour, k.minute) = (sore == nil || j > 12 ? j : j % 12 + (sore == "p" ? 12 : 0), Int(c.grup[1]!))
        }
        return k.isValidDate(in: kalender) ? kalender.date(from: k).map { ($0, pasti != nil) } : nil
    }
}
