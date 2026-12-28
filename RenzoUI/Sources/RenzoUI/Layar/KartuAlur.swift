import RenzoCore
import SwiftData
import SwiftUI

/// Kartu Konfirmasi di dalam app beserta lembar-lembar untuk mengubah isinya.
struct KartuAlur: ViewModifier {
    private enum Ubah: String, Identifiable {
        case nominal, judul, jenis, orang, kategori, subKategori, pocket, pocketTujuan, pengeluaranAsal, tanggal
        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var context
    @Binding var kartu: PerluDicek?
    /// Sesudah satu diputuskan, kartu berikutnya langsung terbuka (hanya di Perlu Dicek).
    let lanjut: Bool
    /// Kartu di jendelanya sendiri, di atas semua layar. `selesai` menerima toast-nya saat kartu itu ditutup.
    var diAtas = false
    /// Dibuka lewat baris Nama di popup: lembar "Ubah Nama" langsung tampil, siap diketik.
    var ubahNama = false
    var selesai: ((PesanToast?) -> Void)?
    @Query private var antrean: [PerluDicek]
    @State private var ubah: Ubah?
    @State private var mauHapus = false
    @State private var pesan: PesanToast?
    /// Nama yang sedang ditanyakan "Ini nama kamu sendiri?".
    @State private var tanyaNama: String?
    /// Kategori yang paling mungkin, dihitung sekali per kartu supaya urutannya tidak berubah.
    @State private var mungkin: [Kategori]?
    /// Saat kartu yang sedang tampil muncul, atau saat terakhir ketukan terlalu dini diabaikan.
    @State private var tampilSejak = ContinuousClock.now

    /// Ketukan beruntun dari kartu sebelumnya tidak boleh mencatat yang baru muncul, sebelum sempat dibaca.
    private func sesudahDibaca(_ aksi: () -> Void) {
        if UIAccessibility.isVoiceOverRunning || tampilSejak.duration(to: .now) >= .seconds(1.2) {
            aksi()
        } else {
            // Selama ketukannya masih beruntun, hitungannya diulang.
            tampilSejak = .now
        }
    }

    func body(content: Content) -> some View {
        content
            .lapisan(kartu != nil, letak: .bottom) {
                // Dibaca di sini, bukan di dalam isi lembar, supaya lembarnya memakai nilai terbaru.
                if let kartu, !kartu.terhapus {
                    let atas = mungkin ?? []
                    tampilan(kartu)
                        // Disembunyikan, bukan dibuang: tidak dua kartu bertumpuk, dan lembar isiannya tetap.
                        .opacity(!diAtas && JendelaKartu.bersama.tampil ? 0 : 1)
                        .id(kartu.persistentModelID)
                        .accessibilityAction(.escape) { self.kartu = nil }
                        .lembar(item: $ubah) { bagian in
                            // Dikonfirmasi lewat popup selagi lembarnya terbuka.
                            if !kartu.terhapus { lembar(bagian, kartu, atas: atas) }
                        }
                }
            }
            // Di atas kartu; Batal kembali ke kartu dengan isian tetap.
            .lapisan(mauHapus && kartu != nil) {
                Dialog("Hapus Transaksi?", isi: "Transaksi ini belum tercatat.", bahaya: true) {
                    Button("Batal") { mauHapus = false }.buttonStyle(.kedua)
                    Button("Hapus") {
                        Getar.hapus()
                        mauHapus = false
                        if let kartu { lewati(kartu, dihapus: true) }
                    }
                    .buttonStyle(.utama)
                }
            }
            .lapisan(tanyaNama != nil && kartu != nil) {
                Dialog("Ini nama kamu sendiri?", isi: "\(tanyaNama ?? ""). Kalau ya, kiriman berikutnya dari nama ini terisi sebagai Transfer.") {
                    Button("Bukan") { jawabNama(ya: false) }.buttonStyle(.kedua)
                    Button("Ya") { jawabNama(ya: true) }.buttonStyle(.utama)
                }
            }
            .toast($pesan)
            .onChange(of: kartu?.persistentModelID) { _, id in
                (tanyaNama, mungkin) = (nil, nil)
                if id != nil {
                    tampilSejak = .now
                    if ubahNama { ubah = .judul }
                } else {
                    selesai?(pesan)
                }
            }
            // Sudah dikonfirmasi atau dilewati dari kartu iOS: kartu di app ikut tertutup.
            .onChange(of: antrean.map(\.persistentModelID)) { _, masih in
                if let id = kartu?.persistentModelID, !masih.contains(id) {
                    ubah = nil
                    kartu = nil
                }
            }
    }

    private func tampilan(_ p: PerluDicek) -> some View {
        let terikat = pasanganTerikat(p)
        // Lebih dari satu catatan "Sudah": tanpa catatan pilihan, `mirip` dan `miripMenunggu` ikut kosong.
        let banyak = terikat == nil && ((try? Pencatat.miripTanpaPilihan(p, context)) ?? false)
        let tercatat = terikat == nil ? (try? Pencatat.mirip(p, context)) ?? nil : nil
        // Sama dengan popup: kembarannya yang masih menunggu juga diperingatkan.
        let menunggu = terikat == nil && tercatat == nil ? (try? Pencatat.miripMenunggu(p, context)) ?? nil : nil
        // Sudah dicatat lewat "Sudah"/"Tandai lunas" dengan nominal lain: notifikasinya menawarkan penggantian.
        let lama = (try? Pencatat.nominalDiganti(p, context)) ?? nil
        let orang = (try? SplitBill.barisOrang(p, context)) ?? nil
        let terpilih = if case .terpilih = orang { true } else { false }
        return KartuKonfirmasi(
            nominal: p.nominal, jenis: p.jenis, judul: lama?.bills.map { $0.pemasukan ? $0.nama : "Bills: \($0.nama)" } ?? p.judul, kategori: p.kategori?.utama.nama, pocket: p.pocket?.nama,
            tanggal: p.tanggal, pocketTujuan: p.pocketTujuan?.nama,
            pengeluaranAsal: p.refundDari.map { ($0.tanggal, $0.nominal) },
            mirip: tercatat.map { ($0.judul, $0.nominal, $0.tanggal) }
                ?? menunggu.flatMap { m in m.nominal.map { (m.judul, $0, m.tanggal) } }, menggantikan: terikat.map(Pencatat.barisDiganti) ?? (try? Pencatat.barisDiganti(p, context)) ?? nil, belumPasti: p.belumPasti,
            ubahJenis: { ubah = .jenis },
            hapus: { mauHapus = true }, menempel: true,
            subKategori: p.kategori?.induk == nil ? nil : p.kategori?.nama,
            adaSub: p.kategori.map { !$0.utama.subAktif.isEmpty } ?? false,
            biaya: (try? Pencatat.biaya(p, context))?.nominal,
            nominalLama: lama?.nominal, miripMenunggu: menunggu != nil, miripLebihDariSatu: banyak, transferTerikat: terikat != nil,
            lebihBesar: (try? Kebiasaan.lebihBesar(p, context)) ?? false,
            orang: orang, splitBill: terpilih ? p.refundDari?.judul : nil,
            // Digeser ke bawah sama dengan "Nanti": kartunya tetap menunggu di Perlu dicek.
            tutup: { kartu = nil }
        ) { aksi, label in
            Button {
                switch aksi {
                case .nominal: ubah = .nominal
                case .judul: ubah = .judul
                case .orang: ubah = .orang
                case .kategori:
                    mungkin = mungkin ?? (try? Kebiasaan.kategoriMungkin(p, context))
                    ubah = .kategori
                case .subKategori: ubah = .subKategori
                case .pocket: ubah = .pocket
                case .pocketTujuan: ubah = .pocketTujuan
                case .pengeluaranAsal: ubah = .pengeluaranAsal
                case .tanggal: ubah = .tanggal
                case .nanti: kartu = nil
                case .konfirmasi, .bedaSimpan: sesudahDibaca { konfirmasi(p) }
                case .samaLewati: sesudahDibaca { lewati(p) }
                case .samaGanti: sesudahDibaca { ganti(p) }
                // Hanya ada di kartu iOS.
                case .jenis, .ubahDiRenzo: break
                }
            } label: {
                label
            }
        }
        // Isian yang diganti lewat lembar berganti halus; hanya di app, kartu iOS tidak ikut.
        .animation(Gerak.pudar, value: "\(p.nominal ?? 0)|\(p.jenis)|\(p.judul)|\(p.kategori?.jalur ?? "")|\(p.pocket?.nama ?? "")|\(p.pocketTujuan?.nama ?? "")|\(p.tanggal)")
    }

    /// Catatan pasangan Transfer yang membuat Konfirmasi pasti ditolak (`GalatCatat.pasanganTerikat`).
    private func pasanganTerikat(_ p: PerluDicek) -> Transaksi? {
        guard p.jenis == .transfer, p.nominal != nil, p.pocket != nil, p.pocketTujuan != nil, let id = p.gantikan else {
            return nil
        }
        let cari = FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })
        return (try? context.fetch(cari))?.first { Pencatat.terikat($0) || $0.bills != nil }
    }

    private func gantiJenis(_ p: PerluDicek, _ jenis: JenisTransaksi) {
        do {
            try Pencatat.ubahJenis(p, menjadi: jenis, context)
            mungkin = nil
            tanyaNama = try Kebiasaan.namaDitanyakan(p, context)
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
        ubah = nil
    }

    private func jawabNama(ya: Bool) {
        tanyaNama = nil
        guard let p = kartu, !p.terhapus else { return }
        do { try Kebiasaan.jawabNamaSendiri(p, ya: ya, context) } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }

    @ViewBuilder private func lembar(_ bagian: Ubah, _ p: PerluDicek, atas: [Kategori]) -> some View {
        switch bagian {
        case .nominal:
            UbahNominal(jenis: p.belumPasti ? nil : p.jenis, nominal: p.nominal) { jenis, nominal in
                p.nominal = nominal
                if let jenis, p.belumPasti || jenis != p.jenis { gantiJenis(p, jenis) } else { tersimpan() }
            }
        case .jenis:
            LembarJenis(terpilih: p.belumPasti ? nil : p.jenis) { gantiJenis(p, $0) }
        case .judul:
            UbahJudul(judul: p.judul, awal: p.judul, langsungKetik: ubahNama) {
                // Lewat sini supaya yang diketik tidak ditimpa Kategori, Jenis, Bills, atau nama dari layar.
                do { try Pencatat.ketikNama($0, untuk: p, context) } catch {
                    pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
                }
                ubah = nil
            }
        case .orang:
            LembarPilihOrang(kartu: p) {
                do { try SplitBill.pilihOrang($0, untuk: p, context) } catch {
                    pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
                }
                mungkin = nil
                ubah = nil
            }
        case .kategori, .subKategori:
            LembarKategori(
                jenis: p.jenis == .pemasukan ? .pemasukan : .pengeluaran, terpilih: p.kategori, saran: p.kategori,
                atas: atas, induk: bagian == .subKategori ? p.kategori?.utama : nil
            ) {
                do { try Pencatat.pilihKategori($0, untuk: p, context) } catch {
                    pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
                }
                tersimpan()
            }
        case .pocket:
            LembarPocket(
                judul: judulPocket(p, tujuan: false), terpilih: p.pocket, kecuali: p.jenis == .transfer ? p.pocketTujuan : nil, boleh: boleh(p, tujuan: false),
                tidakAda: aksiTidakAda(p, tujuan: false)
            ) {
                p.pocket = $0
                try? Pencatat.isiDariBills(p, context)
                tersimpan()
            }
        case .pocketTujuan:
            LembarPocket(
                judul: judulPocket(p, tujuan: true), terpilih: p.pocketTujuan, kecuali: p.pocket, boleh: boleh(p, tujuan: true), tidakAda: aksiTidakAda(p, tujuan: true)
            ) { p.pocketTujuan = $0; tersimpan() }
        case .pengeluaranAsal:
            LembarPengeluaranAsal { p.refundDari = $0; tersimpan() }
        case .tanggal:
            LembarTanggal(p.tanggal) { p.tanggal = $0; tersimpan() }
        }
    }

    private func boleh(_ p: PerluDicek, tujuan: Bool) -> [Pocket]? {
        (try? Pencatat.pocketBoleh(untuk: p, tujuan: tujuan, context)) ?? nil
    }

    /// Menyebut kantong dari notifikasinya, supaya jelas apa yang dilewati lewat "Tidak Ada di Renzo".
    private func judulPocket(_ p: PerluDicek, tujuan: Bool) -> String {
        ["Pilih Pocket", Pencatat.pengenalSisi(untuk: p, tujuan: tujuan)].compactMap { $0 }.joined(separator: " · ")
    }

    private func aksiTidakAda(_ p: PerluDicek, tujuan: Bool) -> (() -> Void)? {
        Pencatat.bolehTidakAda(untuk: p, tujuan: tujuan) ? { tidakAda(p) } : nil
    }

    private func tidakAda(_ p: PerluDicek) {
        if p.terhapus { return }
        ubah = nil
        do {
            guard try Pencatat.tidakAdaDiRenzo(p, context) != nil else { return }
            // Transfer dengan sisi lain yang terdaftar tidak hilang: jadi Pemasukan atau Pengeluaran, kartunya tetap.
            if p.terhapus { kartu = nil }
            pesan = toastHapus("Kantong ini dilewati mulai sekarang", context, tampil: { pesan = $0 })
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }

    private func tersimpan() {
        try? context.save()
        ubah = nil
    }

    private func konfirmasi(_ p: PerluDicek) {
        if p.terhapus { return }
        let (id, urutan) = (p.id, daftarTampil().map(\.id))
        do {
            try Pencatat.konfirmasi(p, context)
            buka(sesudah: id, urutan)
            // Biaya yang tidak ikut tercatat menunggu di Perlu dicek.
            pesan = (try? Pencatat.biaya(p, context)) != nil
                ? PesanToast("Biaya admin perlu dicek", nada: .info) : PesanToast("Transaksi tersimpan")
        } catch GalatCatat.refundMelebihi(let sisa) {
            pesan = PesanToast("Refund melebihi sisa Pengeluaran \(Rupiah.teks(sisa)).".rpUtuh, nada: .bahaya)
        } catch GalatCatat.pocketKosong {
            pesan = PesanToast("Pilih Pocket dulu.", nada: .bahaya)
        } catch GalatCatat.pocketTujuanKosong {
            pesan = PesanToast("Pilih Pocket tujuan yang berbeda.", nada: .bahaya)
        } catch GalatCatat.pasanganBerubah {
            pesan = PesanToast("Catatan pasangannya sudah berubah. Periksa dulu, lalu Konfirmasi lagi.", nada: .bahaya)
        } catch GalatCatat.pasanganTerikat {
            pesan = PesanToast("Catatan pertama punya Refund atau Bills. Ubah Jenisnya jadi Pemasukan atau Pengeluaran.", nada: .bahaya)
        } catch GalatCatat.miripBills {
            pesan = PesanToast("\(p.jenis == .pemasukan ? "Pemasukan" : "Bills") ini sudah dicatat. Periksa dulu, lalu Konfirmasi lagi.", nada: .bahaya)
        } catch GalatCatat.kategoriKosong {
            pesan = PesanToast("Pilih Kategori dulu.", nada: .bahaya)
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }

    private func ganti(_ p: PerluDicek) {
        if p.terhapus { return }
        let (id, urutan) = (p.id, daftarTampil().map(\.id))
        do {
            // `nil`: keadaannya sudah berubah, kartunya digambar ulang.
            guard try Pencatat.gantiNominal(p, context) != nil else { return }
            buka(sesudah: id, urutan)
            pesan = PesanToast("Transaksi tersimpan")
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }

    /// Urutan yang sama dengan daftar Perlu Dicek.
    private func daftarTampil() -> [PerluDicek] {
        let semua = FetchDescriptor<PerluDicek>(sortBy: [SortDescriptor(\.tanggal, order: .reverse)])
        return Pencatat.tampil((try? context.fetch(semua)) ?? [])
    }

    private func buka(sesudah id: UUID, _ urutan: [UUID]) {
        let sisa = lanjut ? daftarTampil() : []
        let pilihan = berikutnya(sesudah: id, di: urutan, sisa: sisa.map(\.id))
        kartu = sisa.first { $0.id == pilihan }
    }

    private func lewati(_ p: PerluDicek, dihapus: Bool = false) {
        if p.terhapus { return }
        let (id, urutan) = (p.id, daftarTampil().map(\.id))
        kartu = nil
        do {
            try Pencatat.lewati(p, dihapus: dihapus, context)
            // Sesudah hapus tidak lanjut, supaya "Undo" tidak tertutup kartu berikutnya.
            if !dihapus { buka(sesudah: id, urutan) }
            pesan = dihapus ? toastHapus("Transaksi dihapus", context, tampil: {
                // Jendela kartunya sudah tidak ada saat "Undo" diketuk: hasilnya ke layar di bawah.
                if let selesai { selesai($0) } else { pesan = $0 }
            }) : nil
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}

extension View {
    /// Menampilkan Kartu Konfirmasi untuk `kartu` di atas layar ini.
    public func kartuKonfirmasi(_ kartu: Binding<PerluDicek?>) -> some View {
        modifier(KartuAlur(kartu: kartu, lanjut: false))
    }

    func kartuKonfirmasi(_ kartu: Binding<PerluDicek?>, lanjut: Bool) -> some View {
        modifier(KartuAlur(kartu: kartu, lanjut: lanjut))
    }
}

/// Yang tepat di bawah `id` pada `urutan` dan masih menunggu; bila tidak ada, yang paling atas.
func berikutnya(sesudah id: UUID, di urutan: [UUID], sisa: [UUID]) -> UUID? {
    urutan.drop { $0 != id }.dropFirst().first(where: sisa.contains) ?? sisa.first
}

private struct UbahNominal: View {
    /// `nil` selama belum dipilih; menyimpan nominal tidak boleh ikut memilihkan jenis.
    @State private var jenis: JenisTransaksi?
    @State private var nominal: Int?
    private let awal: (jenis: JenisTransaksi?, nominal: Int?)
    let simpan: (JenisTransaksi?, Int) -> Void

    init(jenis: JenisTransaksi?, nominal: Int?, simpan: @escaping (JenisTransaksi?, Int) -> Void) {
        _jenis = State(initialValue: jenis)
        _nominal = State(initialValue: nominal)
        awal = (jenis, nominal)
        self.simpan = simpan
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("Ubah Jenis dan Nominal").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            DaftarJenis(terpilih: jenis) { jenis = $0 }
            NominalBesar(nilai: nominal)
            Keypad(nilai: $nominal)
            AreaBawah(luber: Spasi.s16) {
                Button("Simpan") { simpan(jenis, nominal ?? 0) }
                    .buttonStyle(.utama)
                    .tunggu((nominal ?? 0) == 0 ? "Isi Nominal dulu." : nil)
            }
        }
        .preference(key: LembarAbu.self, value: true)
        .preference(key: IsianBelumDisimpan.self, value: jenis != awal.jenis || nominal != awal.nominal)
    }
}

private struct DaftarJenis: View {
    var terpilih: JenisTransaksi?
    let pilih: (JenisTransaksi) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(JenisTransaksi.pilihan, id: \.self) { item in
                BarisLembar(terpilih: item == terpilih, terakhir: item == JenisTransaksi.pilihan.last) { pilih(item) } isi: {
                    Text(item.nama).gaya(item == terpilih ? .bodyMedium : .body)
                }
            }
        }
    }
}

private struct LembarJenis: View {
    var terpilih: JenisTransaksi?
    let pilih: (JenisTransaksi) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("Pilih Jenis").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            DaftarJenis(terpilih: terpilih, pilih: pilih)
        }
    }
}

/// "Pilih Orang": semua yang belum lunas. `pilih(nil)`: bukan Split Bill.
private struct LembarPilihOrang: View {
    @Environment(\.modelContext) private var context
    let kartu: PerluDicek
    let pilih: (UUID?) -> Void

    var body: some View {
        let calon = (try? SplitBill.calonOrang(kartu, context)) ?? []
        let dipilih: UUID? =
            if case .terpilih(let nama) = (try? SplitBill.barisOrang(kartu, context)) ?? nil {
                calon.first { $0.nama == nama && $0.transaksi === kartu.refundDari }?.id
            } else {
                nil
            }
        LembarDaftar(judul: "Pilih Orang", sasaran: dipilih) {
            ForEach(calon) { c in
                BarisLembar(terpilih: c.id == dipilih, terakhir: c.id == calon.last?.id && kartu.jenis != .refund) {
                    pilih(c.id)
                } isi: {
                    Text("\(c.nama) · \(c.transaksi.judul)").gaya(c.id == dipilih ? .bodyMedium : .body)
                }
                .id(c.id)
            }
            if kartu.jenis == .refund {
                BarisLembar(terakhir: true, aksi: { pilih(nil) }) { Text("Bukan Split Bill").gaya(.body) }
            }
        }
    }
}

private struct UbahJudul: View {
    @State var judul: String
    /// Nama saat lembarnya dibuka; `@State` supaya tidak ikut berubah saat kartunya digambar ulang.
    @State var awal: String
    let langsungKetik: Bool
    let simpan: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("Ubah Nama").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            Input("Nama", nilai: $judul, langsungKetik: langsungKetik)
            AreaBawah(luber: Spasi.s16) {
                Button("Simpan") { simpan(judul.trimmingCharacters(in: .whitespacesAndNewlines)) }
                    .buttonStyle(.utama)
                    .tunggu(judul.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Isi Nama dulu." : nil)
            }
        }
        .preference(key: IsianBelumDisimpan.self, value: judul != awal)
    }
}

extension JenisTransaksi {
    /// Yang bisa dipilih pemilik; penyesuaian hanya dibuat "Sesuaikan saldo".
    fileprivate static let pilihan: [JenisTransaksi] = [.pengeluaran, .pemasukan, .transfer, .refund]
}
