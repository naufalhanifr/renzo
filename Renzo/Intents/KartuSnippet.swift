import AppIntents
import RenzoCore
import RenzoUI
import SwiftData
import SwiftUI

/// Kartu konfirmasi di atas app lain. Sistem bisa memanggil `perform` berkali-kali, jadi hanya membaca data.
struct KartuSnippet: SnippetIntent {
    static let title: LocalizedStringResource = "Kartu konfirmasi Renzo"
    static let isDiscoverable = false

    @Parameter(title: "Hasil baca") var id: String

    init() {}
    init(id: UUID) { self.id = id.uuidString }

    @MainActor func perform() async throws -> some IntentResult & ShowsSnippetView {
        // Terkunci: kartunya kosong, tanpa nominal, Judul, dan Pocket.
        if hpTerkunci { return .result(view: KabarKartu("Buka Renzo untuk melihatnya.")) }
        let context = try Penyimpanan.wadah().mainContext
        guard let hasil = try cariHasilBaca(id, context) else {
            let tersimpan = try cariTransaksi(id, context) != nil
            return .result(view: KabarKartu(tersimpan ? "Transaksi tersimpan" : "Dilewati. Tidak ada yang dicatat."))
        }
        // App dengan beberapa Pocket: kartunya terbuka di pilihan Pocket sampai sisinya terisi.
        for (isian, tujuan) in [(IsianPilihan.pocket, false), (.pocketTujuan, true)]
        where BukaPilihanIntent.terbuka[id] == nil && (tujuan ? hasil.pocketTujuan : hasil.pocket) == nil {
            if try Pencatat.pocketBoleh(untuk: hasil, tujuan: tujuan, context) != nil
                || Pencatat.pengenalSisi(untuk: hasil, tujuan: tujuan) != nil
            {
                BukaPilihanIntent.terbuka[id] = isian
            }
        }
        if let isian = BukaPilihanIntent.terbuka[id] {
            // Tanpa izin notifikasi, kabar "Tidak Dicatat Lagi" tidak sampai: pilihannya tidak ditawarkan di popup.
            return .result(view: try daftarPilihan(isian, hasil, bolehLewati: await KabarCatat.diizinkan(), context).pasPopup())
        }
        // Jadi Mirip selagi popup tampil (Pocket baru dipilih): tanpa banner; ditekan, popup muncul lagi dengan tombol
        // yang benar dan bannernya, sebelum apa pun tercatat.
        let tombol = tombolTampil[id]
        let tercatat = try Pencatat.mirip(hasil, context).map { ($0.judul, $0.nominal, $0.tanggal) }
        let cocok = try tercatat
            ?? Pencatat.miripMenunggu(hasil, context).flatMap { p in p.nominal.map { (p.judul, $0, p.tanggal) } }
        let mirip = tombol?.mirip == false ? nil : cocok
        // Lebih dari satu catatan "Sudah": banner tanpa catatan, sebelum "Beda, simpan" bisa mencatat (No 84, 85).
        let lebihDariSatu = try tombol?.mirip != false && Pencatat.keadaanPopup(hasil, context).lebihDariSatu
        // Catatan "Sudah"/"Tandai lunas" yang nominalnya berubah: tombol sistem "Sama, ganti".
        let ganti = tombol?.ganti == false ? nil : try Pencatat.nominalDiganti(hasil, context)
        let kategori = hasil.kategori
        // Baris "Sub Kategori" ada bila Kategorinya (atau, selagi kosong, ada Kategori yang) bersub.
        let adaSub =
            try kategori.map { $0.induk != nil || !$0.subAktif.isEmpty }
            ?? context.fetch(FetchDescriptor<Kategori>()).contains { $0.induk != nil && !$0.dihapus }
        let orang = try SplitBill.barisOrang(hasil, context)
        return .result(
            view: KartuKonfirmasi(
                nominal: hasil.nominal, jenis: hasil.jenis,
                judul: ganti?.bills.map { $0.pemasukan ? $0.nama : "Bills: \($0.nama)" } ?? hasil.judul,
                kategori: kategori.map { ($0.induk ?? $0).nama },
                pocket: hasil.pocket?.nama, tanggal: hasil.tanggal, pocketTujuan: hasil.pocketTujuan?.nama,
                pengeluaranAsal: hasil.refundDari.map { ($0.tanggal, $0.nominal) },
                mirip: mirip,
                menggantikan: try Pencatat.barisDiganti(hasil, context), ringkas: true, tombolSistem: true,
                subKategori: kategori.flatMap { $0.induk == nil ? nil : $0.nama }, adaSub: adaSub,
                dariApp: hasil.sumber == .notifikasi ? hasil.namaApp : nil,
                biaya: try Pencatat.biaya(hasil, context)?.nominal, nominalLama: ganti?.nominal,
                miripMenunggu: tercatat == nil, miripLebihDariSatu: lebihDariSatu, lebihBesar: try Kebiasaan.lebihBesar(hasil, context),
                orang: orang,
                splitBill: { if case .terpilih = orang { hasil.refundDari?.judul } else { nil } }()
            ) { aksi, label in
                switch aksi {
                case .kategori: Button(intent: BukaPilihanIntent(id: id, isian: .kategori)) { label }
                case .pocket: Button(intent: BukaPilihanIntent(id: id, isian: .pocket)) { label }
                case .pocketTujuan: Button(intent: BukaPilihanIntent(id: id, isian: .pocketTujuan)) { label }
                case .samaLewati: Button(intent: LewatiIntent(id: id)) { label }
                // Tombol disediakan sistem di bawah kartu. Nominal, Judul, Tanggal, dan Pengeluaran asal tidak bisa
                // diisi di snippet: ubahnya lewat "Ubah di Renzo", atau Nanti lalu Perlu dicek.
                case .nominal, .tanggal, .pengeluaranAsal: Button(intent: DiamIntent()) { label }
                // Kotak ketik iOS tidak bisa dipakai selagi popup menunggu (Shortcuts berhenti), jadi Nama diubah di Renzo.
                case .judul:
                    if hasil.jenis == .transfer || ganti != nil {
                        Button(intent: DiamIntent()) { label }
                    } else {
                        Button(intent: UbahDiRenzoIntent(id: id, ubahNama: true)) { label }
                    }
                case .orang: Button(intent: BukaPilihanIntent(id: id, isian: .orang)) { label }
                case .subKategori: Button(intent: BukaPilihanIntent(id: id, isian: .subKategori)) { label }
                case .bedaSimpan: Button(intent: BedaSimpanIntent(id: id)) { label }
                case .jenis: Button(intent: BukaPilihanIntent(id: id, isian: .jenis)) { label }
                case .ubahDiRenzo: Button(intent: UbahDiRenzoIntent(id: id)) { label }
                case .nanti, .konfirmasi, .samaGanti: label
                }
            }.pasPopup())
    }

    @MainActor private func daftarPilihan(
        _ isian: IsianPilihan, _ hasil: PerluDicek, bolehLewati: Bool, _ context: ModelContext
    ) throws -> some View
    {
        if isian == .jenis {
            return AnyView(
                KartuPilihan(
                    judul: "Pilih Jenis", pilihan: IsianPilihan.pilihanJenis.map { ($0.id, $0.nama, nil) },
                    terpilih: IsianPilihan.pilihanJenis.first { $0.jenis == hasil.jenis }?.id,
                    ringkasan: [hasil.judul, hasil.nominal.map(Rupiah.teks) ?? ""].filter { !$0.isEmpty }
                        .joined(separator: " · ")
                ) { dipilih, label in
                    Button(intent: PilihIntent(id: id, pilihan: dipilih)) { label }
                })
        }
        if isian == .namaSendiri {
            return AnyView(
                KartuPilihan(
                    judul: "Ini nama kamu sendiri?", pilihan: IsianPilihan.pilihanSendiri.map { ($0.id, $0.nama, nil) },
                    terpilih: nil, ringkasan: hasil.namaTerbaca
                ) { dipilih, label in
                    Button(intent: PilihIntent(id: id, pilihan: dipilih)) { label }
                })
        }
        if isian == .orang {
            let halaman = DaftarPilihan.halaman(
                try SplitBill.calonOrang(hasil, context), ke: BukaPilihanIntent.halaman[id] ?? 0)
            // Sudah dipilih: bisa dikembalikan jadi Pemasukan biasa.
            let bukan: [(id: UUID, nama: String, ikon: String?)] =
                hasil.jenis == .refund ? [(IsianPilihan.bukanSplit, "Bukan Split Bill", nil)] : []
            return AnyView(
                KartuPilihan(
                    judul: "Pilih Orang",
                    pilihan: bukan + halaman.isi.map { ($0.id, "\($0.nama) · \($0.transaksi.judul)", nil) },
                    terpilih: try SplitBill.orangBayar(hasil.id, context)?.id,
                    ringkasan: hasil.judul.isEmpty ? nil : hasil.judul,
                    lain: halaman.adaLain ? lain("Orang Lain") : nil
                ) { dipilih, label in
                    Button(intent: PilihIntent(id: id, pilihan: dipilih)) { label }
                })
        }
        if isian == .pocket || isian == .pocketTujuan {
            return AnyView(try daftarPocket(tujuan: isian == .pocketTujuan, hasil, bolehLewati: bolehLewati, context))
        }
        let jenis: JenisKategori = hasil.jenis == .pemasukan ? .pemasukan : .pengeluaran
        let induk = isian == .subKategori ? hasil.kategori.map { $0.induk ?? $0 } : nil
        let semua = try induk?.subAktif
            ?? context.fetch(FetchDescriptor<Kategori>()).filter { $0.jenis == jenis && $0.induk == nil && !$0.dihapus }
        var urut = DaftarPilihan.urutPemakaian(semua)
        if isian == .kategori {
            // Nama baru atau tanpa nama: 3 yang paling mungkin di atas.
            let mungkin = try BukaPilihanIntent.mungkin[id] ?? Kebiasaan.kategoriMungkin(hasil, context).map(\.id)
            BukaPilihanIntent.mungkin[id] = mungkin
            let atas = mungkin.compactMap { m in urut.first { $0.id == m } }
            urut = atas + urut.filter { !mungkin.contains($0.id) }
        }
        let halaman = DaftarPilihan.halaman(urut, ke: BukaPilihanIntent.halaman[id] ?? 0)
        let kurang = isian == .subKategori && BukaPilihanIntent.diminta.contains(id)
        return AnyView(
            KartuPilihan(
                judul: kurang ? "Pilih Sub Kategori dulu" : induk?.nama ?? "Pilih Kategori",
                pilihan: halaman.isi.map { ($0.id, $0.nama, $0.ikon) },
                terpilih: induk == nil ? hasil.kategori.map { ($0.induk ?? $0).id } : hasil.kategori?.id,
                ringkasan: [hasil.judul, hasil.nominal.map(Rupiah.teks) ?? ""].filter { !$0.isEmpty }
                    .joined(separator: " · "),
                peringatan: kurang, lain: halaman.adaLain ? lain(induk == nil ? "Kategori Lain" : "Sub Lain") : nil
            ) { dipilih, label in
                Button(intent: PilihIntent(id: id, pilihan: dipilih)) { label }
            })
    }

    private func lain(_ label: String) -> (label: String, tombol: (AnyView) -> AnyView) {
        let id = id
        return (label, { isi in AnyView(Button(intent: LainIntent(id: id)) { isi }) })
    }

    @MainActor private func daftarPocket(
        tujuan: Bool, _ hasil: PerluDicek, bolehLewati: Bool, _ context: ModelContext
    ) throws -> some View {
        let kecuali = tujuan ? hasil.pocket?.id : hasil.jenis == .transfer ? hasil.pocketTujuan?.id : nil
        let terpilih = tujuan ? hasil.pocketTujuan?.id : hasil.pocket?.id
        let boleh = try Pencatat.pocketBoleh(untuk: hasil, tujuan: tujuan, context)
        let semua = try (boleh ?? context.fetch(FetchDescriptor<Pocket>()))
            .filter { !$0.disembunyikan && $0.id != kecuali }
        let tidakAda = bolehLewati && Pencatat.bolehTidakAda(untuk: hasil, tujuan: tujuan)
        let pengenal = Pencatat.pengenalSisi(untuk: hasil, tujuan: tujuan)
        // Empat baris Pocket ditambah satu baris aksi: lebih dari itu lewat 340 pt, batas tinggi popup iOS.
        let halaman = DaftarPilihan.halaman(
            DaftarPilihan.urutPocket(semua), ke: BukaPilihanIntent.halaman[id] ?? 0, muat: 4)
        let daftar = KartuPilihPocket(
            nominal: hasil.nominal, jenis: hasil.jenis, judul: hasil.judul,
            pilihan: halaman.isi.map { ($0.id, $0.nama) },
            terpilih: terpilih,
            // Sama dengan syarat pembuka otomatis di `perform`: selama sisi ini kosong, "Kembali" membukanya lagi.
            kembali: boleh == nil && !tidakAda && pengenal == nil || (tujuan ? hasil.pocketTujuan : hasil.pocket) != nil, tujuan: tujuan,
            lain: halaman.adaLain ? lain("Pocket Lain") : nil,
            pengenal: pengenal
        ) { dipilih, label in
            Button(intent: PilihIntent(id: id, pilihan: dipilih)) { label }
        }
        return VStack(spacing: Spasi.s8) {
            daftar
            HStack(spacing: 0) {
                Button(intent: LewatiIntent(id: id)) { aksi("Jangan Dicatat") }
                if tidakAda {
                    Rectangle().fill(Warna.garisSubtle).frame(width: 1, height: 44)
                    Button(intent: TidakAdaIntent(id: id)) { aksi("Tidak Ada di Renzo") }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Spasi.s8)
            .permukaan(Warna.card, garis: Warna.garisSubtle)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    @MainActor private func aksi(_ teks: String) -> some View {
        Text(teks).gaya(.bodyMedium, Warna.peringatan)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
    }
}

private struct KabarKartu: View {
    let teks: String

    init(_ teks: String) { self.teks = teks }

    var body: some View {
        Text(teks)
            .gaya(.body)
            .frame(maxWidth: .infinity)
            .padding(Spasi.s16)
    }
}

@MainActor func cariHasilBaca(_ id: String, _ context: ModelContext) throws -> PerluDicek? {
    guard let id = UUID(uuidString: id) else { return nil }
    return try context.fetch(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.id == id })).first
}

@MainActor func cariTransaksi(_ id: String, _ context: ModelContext) throws -> Transaksi? {
    guard let id = UUID(uuidString: id) else { return nil }
    return try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })).first
}
