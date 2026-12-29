import Foundation
import SwiftData

/// Isi halaman Pemberitahuan dan jadwal Pengingat Bills.
public enum Kabar {
    /// Titik merah hanya untuk yang masih perlu dilihat: tidak ada lagi tempo sampai besok yang belum dibayar.
    static func sudahDibayar(
        _ bills: Bills, _ context: ModelContext, hariIni: Date = .now, kalender: Calendar = .renzo
    ) {
        guard let tanggalMulai = try? RenzoStore.pengaturan(context).tanggalMulaiPeriode else { return }
        let besok = kalender.date(byAdding: .day, value: 1, to: kalender.startOfDay(for: hariIni))!
        let periode = Periode(tanggalMulai: tanggalMulai, memuat: hariIni, kalender: kalender)
        var tempo = Hitung.jatuhTempoDitagih(bills, di: periode, hariIni: hariIni, kalender: kalender)
        let periodeBesok = Periode(tanggalMulai: tanggalMulai, memuat: besok, kalender: kalender)
        if periodeBesok != periode, Hitung.jatuhTempo(bills, di: periodeBesok, kalender: kalender).contains(besok) {
            tempo.append(besok)
        }
        tempo.removeAll { $0 > besok }
        guard Hitung.belumLunas(bills, tempo, kalender).isEmpty else { return }
        let id: UUID? = bills.id
        let baris = try? context.fetch(FetchDescriptor<Pemberitahuan>(predicate: #Predicate { $0.sasaran == id }))
        for k in baris ?? [] where [.billsTerlewat, .billsBesok].contains(k.jenis) { k.dibaca = true }
    }

    /// Dipanggil saat app dibuka. Aman dipanggil berulang: satu kabar per jenis, sasaran, dan waktu kejadian.
    public static func perbarui(_ context: ModelContext, hariIni: Date = .now, kalender: Calendar = .renzo) throws {
        // Dikelompokkan per sasaran: menelusuri seluruh daftar untuk tiap Bills melambat kuadratis.
        var ada = Dictionary(grouping: try context.fetch(FetchDescriptor<Pemberitahuan>()), by: \.sasaran)
        let dihapus = dihapusSampai
        let dihapusDepan = simpan.dictionary(forKey: kunciDihapusDepan) ?? [:]
        func tambah(
            _ jenis: JenisPemberitahuan, _ judul: String, _ isi: String, sasaran: UUID, tanggal: Date,
            dibaca: Bool = false
        ) {
            // Yang terjadi sebelum "Hapus semua" tidak dibuat ulang. Perlu Dicek disaring dari waktu dibuatnya.
            guard jenis == .perluDicek
                || (tanggal > dihapus && dihapusDepan[kejadian(jenis, sasaran, tanggal, kalender)] == nil)
            else { return }
            guard ada[sasaran]?.contains(where: {
                $0.jenis == jenis && kalender.isDate($0.tanggal, inSameDayAs: tanggal)
            }) != true else { return }
            let kabar = Pemberitahuan(jenis: jenis, judul: judul, isi: isi, tanggal: tanggal)
            (kabar.sasaran, kabar.dibaca) = (sasaran, dibaca)
            context.insert(kabar)
            ada[sasaran, default: []].append(kabar)
        }
        /// Satu baris per jenis dan sasaran: yang lama diganti isinya.
        func perbaruiSatu(
            _ jenis: JenisPemberitahuan, _ judul: String, _ isi: String, sasaran: UUID, tanggal: Date, belumDibaca: Bool
        ) {
            let lama = ada[sasaran]?.filter { $0.jenis == jenis }.max { $0.tanggal < $1.tanggal }
            guard let lama else { return tambah(jenis, judul, isi, sasaran: sasaran, tanggal: tanggal) }
            guard tanggal > lama.tanggal else { return }
            (lama.isi, lama.tanggal) = (isi, tanggal)
            if belumDibaca { lama.dibaca = false }
        }
        func jamSembilan(_ tanggal: Date, geser: Int) -> Date {
            let hari = kalender.date(byAdding: .day, value: geser, to: tanggal)!
            return kalender.date(bySettingHour: 9, minute: 0, second: 0, of: hari)!
        }
        let awalHari = kalender.startOfDay(for: hariIni)
        let besok = kalender.date(byAdding: .day, value: 1, to: awalHari)!
        let tanggalMulai = try RenzoStore.pengaturan(context).tanggalMulaiPeriode
        let periode = Periode(tanggalMulai: tanggalMulai, memuat: hariIni, kalender: kalender)
        // Besok bisa sudah masuk Periode berikutnya.
        let periodeBesok = Periode(tanggalMulai: tanggalMulai, memuat: besok, kalender: kalender)
        for bills in try context.fetch(FetchDescriptor<Bills>()) {
            let isi = "\(bills.nama) · \(Rupiah.teks(bills.nominal))"
            // Terlewat: sama jangkauannya dengan daftar Bills. Harian dan mingguan hanya satu baris, yang terbaru.
            let ditagih = Hitung.jatuhTempoDitagih(bills, di: periode, hariIni: hariIni, kalender: kalender)
            let terlewat = Hitung.belumLunas(bills, ditagih.filter { $0 < awalHari }, kalender)
            for tempo in bills.ulang.perTanggal ? Array(terlewat.suffix(1)) : terlewat {
                let tanggal = jamSembilan(tempo, geser: 1)
                let judul = bills.pemasukan ? "Pemasukan Belum Masuk" : "Bills Terlewat"
                if bills.ulang.perTanggal {
                    // Harian tidak menyalakan titik merah lagi tiap hari. Pemasukan harian yang tidak ditanya: tanpa baris.
                    if bills.pemasukan, !bills.pengingat { continue }
                    perbaruiSatu(
                        .billsTerlewat, judul, isi, sasaran: bills.id, tanggal: tanggal,
                        belumDibaca: bills.ulang == .mingguan)
                } else {
                    tambah(.billsTerlewat, judul, isi, sasaran: bills.id, tanggal: tanggal)
                }
            }
            // Pemasukan tanpa pengingat H-1.
            if !bills.pemasukan, Hitung.jatuhTempo(bills, di: periodeBesok, kalender: kalender).contains(besok),
                !Hitung.belumLunas(bills, [besok], kalender).isEmpty
            {
                let tanggal = jamSembilan(besok, geser: -1)
                if bills.ulang != .harian {
                    tambah(.billsBesok, "Bills Jatuh Tempo Besok", isi, sasaran: bills.id, tanggal: tanggal)
                } else if bills.pengingat {
                    perbaruiSatu(
                        .billsBesok, "Bills Jatuh Tempo Besok", isi, sasaran: bills.id, tanggal: tanggal,
                        belumDibaca: false)
                }
            }
        }
        // Notifikasi terjadwal yang sudah lewat waktunya. Sesudah yang di atas, supaya barisnya tidak dobel.
        let terjadwal = terjadwal()
        let semuaBills = Dictionary(
            try context.fetch(FetchDescriptor<Bills>()).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for j in terjadwal where j.waktu <= hariIni {
            guard let bills = semuaBills[j.bills] else { continue }
            let lunas = Hitung.belumLunas(bills, [j.tempo], kalender).isEmpty
            if j.tanya {
                tambah(
                    .billsTerlewat, j.judul, j.isi, sasaran: j.bills, tanggal: jamSembilan(j.tempo, geser: 1),
                    dibaca: lunas)
            } else if bills.ulang == .harian {
                perbaruiSatu(.billsBesok, j.judul, j.isi, sasaran: j.bills, tanggal: j.waktu, belumDibaca: false)
            } else {
                tambah(.billsBesok, j.judul, j.isi, sasaran: j.bills, tanggal: j.waktu, dibaca: lunas)
            }
        }
        // Hasil baca yang tidak diselesaikan di kartu.
        let batas = hariIni - Pencatat.selangMirip
        for p in Pencatat.tampil(try context.fetch(FetchDescriptor<PerluDicek>()))
        where p.dibuat < batas && p.dibuat > dihapus {
            // Satu baris per hasil baca, juga bila barisnya sudah dibuat saat notifikasinya dikirim di hari lain.
            guard ada[p.id]?.contains(where: { $0.jenis == .perluDicek }) != true else { continue }
            tambah(.perluDicek, "Transaksi Perlu Dicek", isiPerluDicek(p), sasaran: p.id, tanggal: p.tanggal)
        }
        // Transaksinya tetap ada; barisnya saja yang dibersihkan.
        let usang = kalender.date(byAdding: .day, value: -30, to: hariIni)!
        for k in ada.values.joined() where [.tercatat, .lunas].contains(k.jenis) && k.tanggal < usang {
            context.delete(k)
        }
        try context.simpanAtauBatal()
        // Sesudah tersimpan: gagal berarti dicoba lagi saat dibuka berikutnya.
        simpanTerjadwal(terjadwal.filter { $0.waktu > hariIni })
    }

    /// "Hapus semua" di halaman Notifikasi (PRD §4.7): hanya baris Pemberitahuan; Transaksi, Bills, dan Perlu Dicek
    /// tetap. Kabar sampai saat itu, termasuk pengingat dan pertanyaan Bills, tidak dibuat ulang oleh `perbarui`;
    /// kabar sesudahnya tetap masuk (No 261).
    public static func hapusSemua(
        _ context: ModelContext, sekarang: Date = .now, kalender: Calendar = .renzo
    ) throws {
        let semua = try context.fetch(FetchDescriptor<Pemberitahuan>())
        // Paling jauh awal besok: jam yang sempat dimajukan tidak boleh menahan kabar sampai tanggal itu (SE No 88).
        let besok = kalender.date(byAdding: .day, value: 1, to: kalender.startOfDay(for: sekarang))!
        let batas = min(max(sekarang, dihapusSampai), besok)
        // Baris pengingat bisa bertanggal jam 09.00 hari ini walau dibuat lebih pagi. Kejadiannya diingat satu per satu,
        // bukan dijadikan batas, supaya kabar lain yang datang sebelum jam itu tetap masuk.
        var depan = (simpan.dictionary(forKey: kunciDihapusDepan) as? [String: Date] ?? [:]).filter { $0.value > batas }
        for k in semua where k.tanggal > batas {
            if let sasaran = k.sasaran { depan[kejadian(k.jenis, sasaran, k.tanggal, kalender)] = k.tanggal }
        }
        for k in semua { context.delete(k) }
        try context.simpanAtauBatal()
        simpan.set(batas, forKey: kunciDihapus)
        simpan.set(depan, forKey: kunciDihapusDepan)
    }

    /// Waktu "Hapus semua" terakhir.
    static var dihapusSampai: Date { simpan.object(forKey: kunciDihapus) as? Date ?? .distantPast }
    private static let kunciDihapus = "kabarDihapusSampai"
    /// Baris yang dihapus walau bertanggal sesudah tombol ditekan, per kejadian.
    private static let kunciDihapusDepan = "kabarDihapusDepan"

    /// Sama dengan pencocokan `perbarui`: satu kabar per jenis, sasaran, dan hari.
    private static func kejadian(
        _ jenis: JenisPemberitahuan, _ sasaran: UUID, _ tanggal: Date, _ kalender: Calendar
    ) -> String {
        "\(jenis.rawValue) \(sasaran.uuidString) \(kalender.startOfDay(for: tanggal).timeIntervalSince1970)"
    }

    static func isiPerluDicek(_ p: PerluDicek) -> String {
        [p.judul, p.nominal.map(Rupiah.teks) ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Jatuh tempo yang dimaksud kabar Bills: waktunya selalu sehari sebelum atau sesudah tempo itu.
    public static func jatuhTempo(_ kabar: Pemberitahuan, kalender: Calendar = .renzo) -> Date? {
        let geser: Int
        switch kabar.jenis {
        case .billsBesok: geser = 1
        case .billsTerlewat: geser = -1
        default: return nil
        }
        return kalender.date(byAdding: .day, value: geser, to: kalender.startOfDay(for: kabar.tanggal))
    }

    // MARK: Jadwal notifikasi Bills

    public struct Pengingat: Equatable, Sendable {
        public let id: String
        /// Jam 09.00.
        public let waktu: Date
        public let judul: String
        /// Nama Bills saja, tanpa nominal dan Pocket.
        public let isi: String
        /// Hanya pertanyaan "udah dibayar?": sasaran tombol "Sudah" dan "Belum".
        public let bills: UUID?
        public let tempo: Date?
        /// Hanya pengingat H-1: Bills yang digabung di dalamnya.
        var untuk: [UUID] = []
    }

    /// iOS menampung 64 notifikasi terjadwal; sisanya dipakai notifikasi hasil catat.
    static let pengingatMaksimum = 60
    /// Pertanyaan tambahan sesudah "Belum" pertama.
    static let hariBelum = 7

    /// Isi pengingat jam 20.00: jumlah yang menunggu di Perlu dicek, tanpa nominal dan nama. `nil` bila kosong.
    public static func pengingatDicek(_ context: ModelContext) throws -> String? {
        let jumlah = Pencatat.tampil(try context.fetch(FetchDescriptor<PerluDicek>())).count
        return jumlah == 0 ? nil : "\(jumlah) transaksi nunggu dicek."
    }

    /// Seluruh jadwal, yang terdekat dulu: pengingat H-1 (digabung per hari) dan pertanyaan H+1 dan H+4 per Bills, dari
    /// dua jatuh tempo belum Lunas berikutnya dan yang baru lewat. Bills harian tidak ditanya.
    public static func jadwal(_ bills: [Bills], sekarang: Date = .now, kalender: Calendar = .renzo) -> [Pengingat] {
        let hariIni = kalender.startOfDay(for: sekarang)
        // Cukup jauh untuk "Belum" yang dijawab di H+4 lalu ditanya seminggu lagi.
        let sejak = kalender.date(byAdding: .day, value: -12, to: hariIni)!
        let belum = jawabanBelum()
        func pukul(_ hari: Int, dari tanggal: Date) -> Date {
            let geser = kalender.date(byAdding: .day, value: hari, to: tanggal)!
            return kalender.date(bySettingHour: 9, minute: 0, second: 0, of: geser)!
        }
        var besok: [Date: [Bills]] = [:]
        var daftar: [Pengingat] = []
        for b in bills.sorted(by: { $0.nama < $1.nama }) {
            // Pemasukan: tanpa H-1, dan `pengingat` berarti "Tanya Kalau Belum Masuk", juga untuk yang harian.
            var ingat = b.pengingat && !b.pemasukan ? 2 : 0
            let ditanya = b.pemasukan ? b.pengingat : b.ulang != .harian
            var tanya = ditanya ? 2 : 0
            for tempo in Hitung.belumDibayar(b, sejak: ditanya ? sejak : hariIni, kalender) {
                if ingat > 0, pukul(-1, dari: tempo) > sekarang {
                    besok[pukul(-1, dari: tempo), default: []].append(b)
                    ingat -= 1
                }
                if tempo >= hariIni {
                    if tanya == 0 {
                        if ingat == 0 { break }
                        continue
                    }
                    tanya -= 1
                }
                guard ditanya else { continue }
                let waktu =
                    belum[kunciBelum(b.id, tempo, kalender)].map { pertama in
                        (1...hariBelum).map { pukul($0, dari: pertama) }
                    } ?? [pukul(1, dari: tempo), pukul(4, dari: tempo)]
                for w in waktu where w > sekarang {
                    daftar.append(
                        Pengingat(
                            id: "tanya-\(b.id.uuidString)-\(Int(tempo.timeIntervalSince1970))-\(Int(w.timeIntervalSince1970))",
                            waktu: w, judul: b.pemasukan ? "Pemasukan" : "Bills",
                            isi: "\(b.nama) udah \(b.pemasukan ? "masuk" : "dibayar")?", bills: b.id, tempo: tempo))
                }
            }
        }
        for (waktu, isi) in besok {
            let satu = isi[0]
            let teks =
                isi.count > 1
                ? "Besok \(satu.nama) dan \(isi.count - 1) lainnya jatuh tempo."
                : "Besok \(satu.nama) jatuh tempo. Pastiin saldonya cukup."
            daftar.append(
                Pengingat(
                    id: "bills-\(Int(waktu.timeIntervalSince1970))", waktu: waktu, judul: "Bills Jatuh Tempo Besok",
                    isi: teks, bills: nil, tempo: nil, untuk: isi.map(\.id)))
        }
        return Array(daftar.sorted { ($0.waktu, $0.id) < ($1.waktu, $1.id) }.prefix(pengingatMaksimum))
    }

    // MARK: Jadwal yang sudah dipasang

    /// Satu notifikasi Bills yang dipasang, per Bills: barisnya dibuat `perbarui` sesudah waktunya lewat.
    private struct Terjadwal: Codable {
        let waktu: Date
        let bills: UUID
        let tempo: Date
        let tanya: Bool
        let judul, isi: String
    }

    /// Dipanggil setiap jadwal diganti, juga bila izin notifikasi mati. Yang belum lewat diganti seluruhnya, jadi
    /// yang ditarik (Bills lunas atau dihapus) tidak pernah jadi baris.
    public static func catatJadwal(
        _ daftar: [Pengingat], _ bills: [Bills], sekarang: Date = .now, kalender: Calendar = .renzo
    ) {
        let baru = daftar.flatMap { p -> [Terjadwal] in
            if let id = p.bills, let tempo = p.tempo {
                return [Terjadwal(waktu: p.waktu, bills: id, tempo: tempo, tanya: true, judul: p.judul, isi: p.isi)]
            }
            let tempo = kalender.date(byAdding: .day, value: 1, to: kalender.startOfDay(for: p.waktu))!
            return bills.filter { p.untuk.contains($0.id) }.map {
                Terjadwal(
                    waktu: p.waktu, bills: $0.id, tempo: tempo, tanya: false, judul: p.judul,
                    isi: "\($0.nama) · \(Rupiah.teks($0.nominal))")
            }
        }
        simpanTerjadwal(terjadwal().filter { $0.waktu <= sekarang } + baru)
    }

    private static let kunciJadwal = "billsTerjadwal"

    private static func terjadwal() -> [Terjadwal] {
        simpan.data(forKey: kunciJadwal).flatMap { try? JSONDecoder().decode([Terjadwal].self, from: $0) } ?? []
    }

    private static func simpanTerjadwal(_ daftar: [Terjadwal]) {
        simpan.set(try? JSONEncoder().encode(daftar), forKey: kunciJadwal)
    }

    // MARK: "Sudah" dan "Belum"

    public enum HasilSudah {
        case tercatat(Transaksi)
        /// Ada catatan atau hasil baca mirip yang belum terhubung: pemilik yang memilih.
        case adaMirip(Bills)
        /// Saldo Pocket sudah disesuaikan sesudah jatuh tempo: tanyakan dulu.
        case tanyaSaldo(Bills)
        /// Tombol dari notifikasi lama: Bills atau jatuh temponya sudah tidak ada, atau sudah Lunas.
        case basi
    }

    /// Bills yang jatuh temponya masih pantas ditanyakan.
    public static func masihDitanya(_ id: UUID, tempo: Date, _ context: ModelContext) throws -> Bills? {
        guard let bills = try context.fetch(FetchDescriptor<Bills>(predicate: #Predicate { $0.id == id })).first,
            Hitung.jatuhTempo(bills, sepadan: tempo).map({ Calendar.renzo.isDate($0, inSameDayAs: tempo) }) == true,
            Hitung.statusBills(bills, jatuhTempo: tempo, hariIni: .now) != .lunas
        else { return nil }
        return bills
    }

    /// Hasil baca di Perlu Dicek yang mirip jatuh tempo ini: nominalnya sama lebih dulu, lalu yang tanggalnya
    /// paling dekat. Susulan "mirip" tanpa catatan yang bisa dipilih membuka kartu ini.
    public static func perluDicekMirip(_ bills: Bills, tempo: Date, _ context: ModelContext) throws -> PerluDicek? {
        let kalender = Calendar.renzo
        let awal = kalender.date(byAdding: .day, value: -KelolaBills.selangCalon, to: kalender.startOfDay(for: tempo))!
        let lain = try context.fetch(FetchDescriptor<Bills>()).filter {
            $0 !== bills && $0.jenisTransaksi == bills.jenisTransaksi
        }
        // Nama atau Judul milik Bills atau jadwal lain, bukan milik yang ini: bukan mirip (No 255).
        func milik(_ b: Bills, _ p: PerluDicek) -> Bool {
            p.judul == KelolaBills.judul(b) || p.namaTerbaca.map { KelolaBills.namaCocok(b, $0) } == true
        }
        return try context.fetch(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.tanggal >= awal }))
            .filter { p in
                p.jenis == bills.jenisTransaksi
                    && (milik(bills, p) || !lain.contains { milik($0, p) })
                    && (p.nominal == bills.nominal
                        || p.nominal.map { KelolaBills.kiraKira(bills, $0, dari: bills.nominal) } == true
                        || p.namaTerbaca.map { KelolaBills.namaCocok(bills, $0) } == true)
            }
            .min { a, b in
                let sa = a.nominal == bills.nominal, sb = b.nominal == bills.nominal
                if sa != sb { return sa }
                return abs(a.tanggal.timeIntervalSince(tempo)) < abs(b.tanggal.timeIntervalSince(tempo))
            }
    }

    private static let kunciDariSudah = "kartuDariSudah"

    /// Susulan "mirip" tanpa catatan yang bisa dipilih: kartu Perlu Dicek yang mirip, terisi dari Bills yang dijawab
    /// "Sudah", dan saat dikonfirmasi tertaut ke jatuh tempo itu (PRD §4.4 "Tidak dobel", No 255).
    public static func bukaDariSudah(_ bills: Bills, tempo: Date, _ context: ModelContext) throws -> PerluDicek? {
        guard let p = try perluDicekMirip(bills, tempo: tempo, context) else { return nil }
        var isi = simpan.dictionary(forKey: kunciDariSudah) as? [String: String] ?? [:]
        isi[p.id.uuidString] = kunciBelum(bills.id, tempo, .renzo)
        simpan.set(isi, forKey: kunciDariSudah)
        try Pencatat.isiDariBills(p, context)
        return p
    }

    /// Susulan "mirip": kartu Perlu Dicek yang dibuka (lewat `bukaDariSudah`) bila tidak ada catatan yang bisa
    /// dipilih, atau bila tidak ada catatan bernominal persis tetapi kartunya persis (PRD §4.8, No 258).
    /// `nil`: "Sudah Tercatat?" dengan `KelolaBills.calonPembayaran`.
    public static func kartuDariSudah(_ bills: Bills, tempo: Date, _ context: ModelContext) throws -> PerluDicek? {
        let calon = try KelolaBills.calonPembayaran(bills, jatuhTempo: tempo, context)
        guard let p = try perluDicekMirip(bills, tempo: tempo, context),
            calon.isEmpty || p.nominal == bills.nominal && !calon.contains(where: { $0.nominal == bills.nominal })
        else { return nil }
        return try bukaDariSudah(bills, tempo: tempo, context)
    }

    /// Bills dan jatuh tempo yang dijawab "Sudah" untuk kartu ini, selama jenisnya sama dan belum Lunas.
    static func dariSudah(_ p: PerluDicek, _ context: ModelContext) throws -> (Bills, Date)? {
        guard let nilai = (simpan.dictionary(forKey: kunciDariSudah) as? [String: String])?[p.id.uuidString]
        else { return nil }
        let bagian = nilai.split(separator: "|")
        guard bagian.count == 2, let id = UUID(uuidString: String(bagian[0])), let detik = TimeInterval(bagian[1])
        else { return nil }
        let tempo = Date(timeIntervalSince1970: detik)
        guard let b = try context.fetch(FetchDescriptor<Bills>(predicate: #Predicate { $0.id == id })).first,
            b.jenisTransaksi == p.jenis, Hitung.statusBills(b, jatuhTempo: tempo, hariIni: .now) != .lunas
        else { return nil }
        return (b, tempo)
    }

    static func lupakanDariSudah(_ id: UUID) {
        var isi = simpan.dictionary(forKey: kunciDariSudah) as? [String: String] ?? [:]
        guard isi.removeValue(forKey: id.uuidString) != nil else { return }
        simpan.set(isi, forKey: kunciDariSudah)
    }

    /// "Sudah": dicatat sesuai isi Bills bertanggal jatuh tempo.
    public static func jawabSudah(_ id: UUID, tempo: Date, _ context: ModelContext) throws -> HasilSudah {
        guard let bills = try masihDitanya(id, tempo: tempo, context) else { return .basi }
        if try perluDicekMirip(bills, tempo: tempo, context) != nil
            || !KelolaBills.calonPembayaran(bills, jatuhTempo: tempo, context).isEmpty
        {
            return .adaMirip(bills)
        }
        if try KelolaBills.perluTanyaSaldo(bills, jatuhTempo: tempo, context) { return .tanyaSaldo(bills) }
        guard
            let t = try KelolaBills.tandaiLunas(
                bills, jatuhTempo: tempo, tanggal: tanggalSudah(bills, tempo: tempo), context)
        else { return .basi }
        return .tercatat(t)
    }

    /// Tanggal catatan "Sudah" dan "Tandai Sudah Masuk". Bills: tanggal jatuh temponya. Pemasukan: juga tanggal
    /// jadwalnya, kecuali pernah dijawab "Belum" atau jadwalnya di Periode sebelum Periode berjalan (hari ini,
    /// supaya tampil di Daily), dan tidak pernah di masa depan.
    public static func tanggalSudah(_ bills: Bills, tempo: Date, sekarang: Date = .now) -> Date {
        let jadwal = Calendar.renzo.siang(tempo)
        guard bills.pemasukan else { return jadwal }
        let mulai = bills.modelContext.flatMap { try? RenzoStore.pengaturan($0).tanggalMulaiPeriode } ?? 1
        let periodeLalu = tempo < Periode(tanggalMulai: mulai, memuat: sekarang).mulai
        let belum = jawabanBelum()[kunciBelum(bills.id, tempo, .renzo)] != nil
        return belum || periodeLalu ? sekarang : min(jadwal, sekarang)
    }

    /// "Belum": tidak mencatat; ditanya lagi tiap hari. Menekan lagi tidak memperpanjang.
    public static func jawabBelum(_ id: UUID, tempo: Date, sekarang: Date = .now) {
        var belum = jawabanBelum()
        let kunci = kunciBelum(id, tempo, .renzo)
        // Yang sudah lama lewat tidak dipakai lagi.
        belum = belum.filter { sekarang.timeIntervalSince($0.value) < 30 * 86_400 }
        if belum[kunci] == nil { belum[kunci] = sekarang }
        simpan.set(belum, forKey: kunciSimpan)
    }

    /// Sesudah cadangan dipulihkan: jawaban itu milik data yang lama.
    static func lupakanBelum() {
        simpan.removeObject(forKey: kunciSimpan)
        simpan.removeObject(forKey: kunciJadwal)
        simpan.removeObject(forKey: kunciDariSudah)
        simpan.removeObject(forKey: kunciDihapus)
        simpan.removeObject(forKey: kunciDihapusDepan)
    }

    /// Diisi tes, supaya tidak memakai penyimpanan app.
    @TaskLocal public static var suite: String?
    private static var simpan: UserDefaults { suite.flatMap { UserDefaults(suiteName: $0) } ?? .standard }
    private static let kunciSimpan = "billsBelum"

    private static func jawabanBelum() -> [String: Date] {
        simpan.dictionary(forKey: kunciSimpan) as? [String: Date] ?? [:]
    }

    private static func kunciBelum(_ id: UUID, _ tempo: Date, _ kalender: Calendar) -> String {
        "\(id.uuidString)|\(Int(kalender.startOfDay(for: tempo).timeIntervalSince1970))"
    }
}
