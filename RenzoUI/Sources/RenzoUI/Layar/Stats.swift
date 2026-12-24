import Charts
import RenzoCore
import SwiftData
import SwiftUI

public enum BagianStats: String, CaseIterable, Sendable { case ringkasan = "Ringkasan", bills = "Bills" }

/// Pilihan di kartu Tren dan Kategori.
private enum Arus: String, CaseIterable {
    case pengeluaran = "Pengeluaran", pemasukan = "Pemasukan", transfer = "Transfer"

    var warna: Color {
        self == .pengeluaran ? Warna.pengeluaran : self == .pemasukan ? Warna.pemasukan : Warna.teksPrimary
    }

    func jumlah(_ transaksi: [Transaksi], di periode: Periode) -> Int {
        switch self {
        case .pengeluaran: Hitung.total(transaksi, di: periode).pengeluaran
        case .pemasukan: Hitung.total(transaksi, di: periode).pemasukan
        case .transfer:
            transaksi.reduce(0) { $1.jenis == .transfer && periode.memuat($1.tanggal) ? $0 + $1.nominal : $0 }
        }
    }

    /// Nilai per Pocket; Refund mengurangi Pocket asal Pengeluarannya.
    func perPocket(_ transaksi: [Transaksi], di periode: Periode) -> [(pocket: Pocket, nilai: Int)] {
        var per: [UUID: (pocket: Pocket, nilai: Int)] = [:]
        for t in transaksi {
            guard let pocket = t.jenis == .refund ? t.refundDari?.pocket : t.pocket else { continue }
            let nilai = jumlah([t], di: periode)
            if nilai != 0 { per[pocket.id, default: (pocket, 0)].nilai += nilai }
        }
        return per.values.filter { $0.nilai > 0 }.sorted { ($0.nilai, $1.pocket.urutan) > ($1.nilai, $0.pocket.urutan) }
    }
}

private let warnaBagian: [Color] = [
    Warna.teksPrimary, Warna.teksSecondary, Color(hex: 0x50545F), Warna.teksTertiary, Warna.teksDisabled,
    Warna.garisStrong,
]

public struct Stats: View {
    @Query private var transaksi: [Transaksi]
    @Query private var pengaturan: [Pengaturan]
    @State private var dipilih: Date?
    @State private var pilihPeriode = false
    @State private var cari = false
    // Dibuka dan diberi kabar dari sini, supaya toast-nya tidak ikut tergulir bersama isi.
    @State private var detailBills: TempoBills?
    @State private var detailPocket: Pocket?
    @State private var pesan: PesanToast?

    let hariIni: Date
    @Binding var bagian: BagianStats
    /// Tanggal di kalender diketuk: dibuka di Home.
    let bukaKalender: (Date) -> Void

    @State private var arah: CGFloat = 0

    public init(hariIni: Date = .now, bagian: Binding<BagianStats>, bukaKalender: @escaping (Date) -> Void) {
        self.hariIni = hariIni
        _bagian = bagian
        self.bukaKalender = bukaKalender
    }

    public var body: some View {
        let tanggalMulai = pengaturan.first?.tanggalMulaiPeriode ?? 1
        let semua = Periode.daftar(transaksi, tanggalMulai: tanggalMulai, hariIni: hariIni)
        let periode = Periode(tanggalMulai: tanggalMulai, memuat: dipilih ?? hariIni)
        VStack(spacing: 0) {
            HeaderLayar(judul: "Stats", kanan: {
                TombolIkon(ikon: "search20", label: "Cari") { cari = true }
                TombolNotifikasi()
            })
            ScrollView {
                VStack(spacing: Spasi.s12) {
                    PilPeriode(semua: semua, periode: periode, dipilih: $dipilih, lembar: $pilihPeriode)
                    SegmentedControl(BagianStats.allCases, terpilih: $bagian.berarah($arah))
                    switch bagian {
                    case .ringkasan:
                        RingkasanStats(
                            periode: periode, tanggalMulai: tanggalMulai, hariIni: hariIni, dilihat: $detailPocket,
                            bukaKalender: bukaKalender)
                        .transition(.geser(arah))
                    case .bills:
                        BillsStats(dibuka: $detailBills, pesan: $pesan, periode: periode, hariIni: hariIni).transition(.geser(arah))
                    }
                }
                .padding(.horizontal, Spasi.s16)
                .padding(.top, Spasi.s12)
                .padding(.bottom, Spasi.s24)
            }
            .keAtasSaatDiketuk()
            .geserTab()
        }
        .background(Warna.page)
        .onChange(of: hariIni) { lama, _ in
            // Periode berjalan yang dipilih lewat ketukan ikut pindah, sama seperti yang belum dipilih.
            if let d = dipilih, Periode(tanggalMulai: tanggalMulai, memuat: d).memuat(lama) { dipilih = nil }
        }
        .navigationDestination(isPresented: $cari) { Cari() }
        .detailBills($detailBills, hariIni: hariIni)
        .detailPocket($detailPocket)
        .toast($pesan)
        .bottomSheet(tampil: $pilihPeriode) {
            LembarPeriode(daftar: semua, terpilih: periode) {
                dipilih = $0.mulai
                pilihPeriode = false
            }
        }
    }
}

/// Tombol kalender, lalu paling banyak tiga Periode yang berurutan sampai yang dipilih ikut tampil.
struct PilPeriode: View {
    let semua: [Periode]
    let periode: Periode
    /// Awal Periode yang dipilih.
    @Binding var dipilih: Date?
    /// Lembar "Pilih Periode".
    @Binding var lembar: Bool

    var body: some View {
        let awal = max(0, (semua.firstIndex(of: periode) ?? 0) - 2)
        let tampil = Array(semua.dropFirst(awal).prefix(3).reversed())
        // Tombol kalender di luar gulungan, supaya tidak ikut tergeser keluar layar.
        return HStack(spacing: Spasi.s8) {
            TombolIkon(ikon: "calendar", label: "Pilih Periode") { lembar = true }
            ScrollViewReader { gulir in
                ScrollView(.horizontal) {
                    HStack(spacing: Spasi.s8) {
                        ForEach(tampil, id: \.self) { p in
                            let aktif = p == periode
                            Button {
                                if !aktif { Getar.pilih() }
                                dipilih = p.mulai
                            } label: {
                                Text(p.pendek)
                                    .gaya(.label, aktif ? Warna.teksOnPrimary : Warna.teksPrimary)
                                    .padding(.horizontal, Spasi.s16)
                                    .frame(minHeight: 36)
                                    .background(aktif ? Warna.aksi : Warna.card, in: .capsule)
                                    .overlay { if !aktif { Capsule().strokeBorder(Warna.garisStrong) } }
                                    .frame(minHeight: 44)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.kartu)
                            .animation(Gerak.pudar, value: aktif)
                            .accessibilityLabel(p.label)
                            .accessibilityAddTraits(aktif ? .isSelected : [])
                        }
                    }
                }
                .scrollIndicators(.hidden)
                // Chip terpilih harus terlihat utuh, saat dibuka maupun saat Periode berganti.
                .task(id: periode) { gulir.scrollTo(periode) }
            }
        }
    }
}

extension Periode {
    /// `1 – 31 Des`, atau `25 Nov – 24 Des`.
    var pendek: String {
        Calendar.renzo.isDate(mulai, equalTo: selesai, toGranularity: .month)
            ? "\(Calendar.renzo.component(.day, from: mulai)) – \(Tanggal.pendek(selesai))"
            : "\(Tanggal.pendek(mulai)) – \(Tanggal.pendek(selesai))"
    }
}

/// Irisan donat di bawah ketukan; `nil` di lubang tengah. Irisan mulai dari jam 12, searah jarum jam.
func irisan(di titik: CGPoint, sisi: CGFloat, nilai: [Int]) -> Int? {
    let (x, y) = (titik.x - sisi / 2, titik.y - sisi / 2)
    // Sedikit ke dalam lubang masih dihitung: cincinnya tipis untuk jari.
    guard hypot(x, y) > sisi * 0.2 else { return nil }
    let sudut = atan2(x, -y)
    var sisa = (sudut < 0 ? sudut + 2 * .pi : sudut) / (2 * .pi) * Double(nilai.reduce(0, +))
    return nilai.firstIndex { sisa -= Double($0); return sisa < 0 }
}

private struct RingkasanStats: View {
    @Environment(\.dynamicTypeSize) private var ukuranHuruf
    @Query private var transaksi: [Transaksi]
    @Query private var bills: [Bills]
    @Query private var perluDicek: [PerluDicek]
    @State private var tren = Arus.pengeluaran
    /// Titik Tren dan irisan donat yang sedang diketuk.
    @State private var titikDipilih: Periode?
    @State private var irisanDipilih: Kategori.ID?
    @State private var kategori = Arus.pengeluaran
    @State private var cari: Kategori?
    /// Kategori yang lembar rincian sub-nya terbuka; `dituju` dibuka di Cari sesudah lembarnya tertutup.
    @State private var rincian: Kategori?
    @State private var rincianTampil = false
    @State private var dituju: Kategori?
    @Environment(\.accessibilityReduceMotion) private var diam

    let periode: Periode
    let tanggalMulai: Int
    let hariIni: Date
    @Binding var dilihat: Pocket?
    let bukaKalender: (Date) -> Void

    var body: some View {
        if periode.memuat(hariIni) { aman }
        kartuTren
        kartuKategori
        kalender
    }

    @ViewBuilder private var aman: some View {
        let belum = Hitung.billsBelumLunas(bills, di: periode, hariIni: hariIni)
        let angka = Hitung.amanDibelanjakan(
            total: Hitung.total(transaksi, di: periode).total, billsBelumLunas: belum, periode: periode,
            hariIni: hariIni)
        let terpakai = RiwayatHari.susun(transaksi, [], di: periode)
            .first { $0.id == Calendar.renzo.startOfDay(for: hariIni) }?.keluar ?? 0
        KartuRingkasan(
            label: "Aman Dibelanjakan Hari Ini", nilai: Rupiah.teks(angka.perHari), satuan: "per hari",
            keterangan: "\(angka.sisaHari) hari lagi · \(Rupiah.teks(terpakai).rpUtuh) terpakai")
        Tumpuk(sejajar: .top, jarak: Spasi.s12) {
            angkaKecil("Bebas Periode", Rupiah.teks(angka.bebasPeriode))
            angkaKecil("Bills", Rupiah.teks(belum))
        }
        .padding(Spasi.s12)
        .permukaan(Warna.card, elevasi: .satu)
    }

    private func angkaKecil(_ label: String, _ nilai: String, _ warna: Color = Warna.teksPrimary) -> some View {
        VStack(alignment: .leading, spacing: Spasi.s2) {
            Text(label).gaya(.label, Warna.teksSecondary)
            Text(nilai).gaya(.body, warna).nominalUtuh().angkaBergerak(nilai)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func kartu(
        _ judul: String, keterangan: String? = nil, tepi: CGFloat = Spasi.s12, jarak: CGFloat = Spasi.s12,
        @ViewBuilder isi: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: jarak) {
            HStack {
                Text(judul).gaya(.subtitle).accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spasi.s8)
                if let keterangan { Text(keterangan).gaya(.body, Warna.teksSecondary) }
            }
            isi()
        }
        .padding(tepi)
        .frame(maxWidth: .infinity, alignment: .leading)
        .permukaan(Warna.card, elevasi: .satu)
    }

    /// Dari nilai terkecil sampai terbesar, supaya garisnya memenuhi tinggi grafik.
    private func batasGrafik(_ nilai: [Int]) -> ClosedRange<Int> {
        let (bawah, atas) = (nilai.min() ?? 0, nilai.max() ?? 0)
        // Satu titik atau semua sama: digambar di tengah.
        return bawah < atas ? bawah...atas : (bawah - 1)...(atas + 1)
    }

    private var kartuTren: some View {
        // Enam Periode sampai yang dipilih, tidak lebih awal dari Transaksi pertama.
        var daftar = [periode]
        let paling = transaksi.map(\.tanggal).min() ?? periode.mulai
        while daftar.count < 6, paling < daftar[0].mulai {
            daftar.insert(Periode(tanggalMulai: tanggalMulai, memuat: daftar[0].mulai.addingTimeInterval(-1)), at: 0)
        }
        let titik = daftar.map { (periode: $0, nilai: tren.jumlah(transaksi, di: $0)) }
        let rata = titik.reduce(0) { $0 + $1.nilai } / titik.count
        return kartu("Tren") {
            SegmentedControl(Arus.allCases, terpilih: $tren)
            let dipilih = titik.first { $0.periode == titikDipilih }
            angkaKecil(dipilih?.periode.pendek ?? "Rata-Rata per Periode", Rupiah.teks(dipilih?.nilai ?? rata))
            let dasar = batasGrafik(titik.map(\.nilai))
            Tumbuh("tren") { tumbuh in
                Chart(Array(titik.enumerated()), id: \.offset) { i, t in
                    let nilai = tumbuh ? t.nilai : dasar.lowerBound
                    LineMark(x: .value("Periode", i), y: .value("Nilai", nilai))
                        .foregroundStyle(Warna.teksPrimary)
                    PointMark(x: .value("Periode", i), y: .value("Nilai", nilai))
                        .foregroundStyle(t.periode == periode ? tren.warna : Warna.teksPrimary)
                        .symbolSize(t.periode == titikDipilih ? 120 : 40)
                }
                .chartGesture { grafik in
                    SpatialTapGesture().onEnded { ketuk in
                        guard let x = grafik.value(atX: ketuk.location.x, as: Double.self) else { return }
                        let p = titik[min(max(Int(x.rounded()), 0), titik.count - 1)].periode
                        titikDipilih = p == titikDipilih ? nil : p
                        Getar.pilih()
                    }
                }
                .chartXScale(domain: -0.5...(Double(titik.count) - 0.5))
                .chartYScale(domain: dasar, range: .plotDimension(padding: 4))
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .animation(diam ? nil : Gerak.pindah, value: titik.map(\.nilai))
            }
            .frame(height: 72)
            .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 0) {
                ForEach(titik, id: \.periode) { t in
                    VStack(spacing: Spasi.s2) {
                        Text(Rupiah.ringkas(t.nilai)).gaya(.kecil, t.periode == periode ? tren.warna : Warna.teksPrimary)
                        Text(Tanggal.bulan(t.periode.selesai)).gaya(.kecil, Warna.teksSecondary)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
            // Batas yang sama dengan kisi Calendar, supaya label antarbulan tidak berdempetan.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            Tumpuk(sejajar: .top) {
                if titik.count > 1 { angkaKecil("Periode lalu", Rupiah.teks(titik[titik.count - 2].nilai)) }
                angkaKecil("Periode Ini", Rupiah.teks(titik.last!.nilai), tren.warna)
            }
        }
        .onChange(of: periode) { titikDipilih = nil }
    }

    /// Semua Kategori, terbesar dulu; "Lainnya" lalu yang sudah dihapus di bawah.
    private var bagianKategori: [(kategori: Kategori, nilai: Int)] {
        let per = Hitung.perKategori(transaksi, jenis: kategori == .pemasukan ? .pemasukan : .pengeluaran, di: periode)
        func posisi(_ k: Kategori) -> Int { k.dihapus ? 2 : k.bawaan ? 1 : 0 }
        return per.enumerated()
            .sorted { (posisi($0.element.kategori), $0.offset) < (posisi($1.element.kategori), $1.offset) }
            .map { ($0.element.kategori, $0.element.total) }
    }

    private var kartuKategori: some View {
        let bagian = bagianKategori
        let jumlah = bagian.reduce(0) { $0 + $1.nilai }
        let persen = { (nilai: Int) in Int((Double(nilai) / Double(max(1, jumlah)) * 100).rounded()) }
        let perPocket = kategori.perPocket(transaksi, di: periode)
        let jumlahPocket = perPocket.reduce(0) { $0 + $1.nilai }
        let dipilih = bagian.first { $0.kategori.id == irisanDipilih }
        return kartu("Kategori") {
            // Transfer tidak punya Kategori.
            SegmentedControl([Arus.pengeluaran, .pemasukan], terpilih: $kategori)
            if bagian.isEmpty {
                Text("Belum Ada Transaksi").gaya(.body, Warna.teksSecondary).frame(maxWidth: .infinity, minHeight: 62)
            } else {
                HStack(spacing: Spasi.s16) {
                    Tumbuh("donat", pudarSaja: true) { _ in
                        Chart(Array(bagian.enumerated()), id: \.offset) { i, b in
                            SectorMark(angle: .value(b.kategori.nama, b.nilai), innerRadius: .ratio(0.62), angularInset: 1)
                                .foregroundStyle(warnaBagian[min(i, 5)])
                                .opacity(dipilih == nil || dipilih?.kategori === b.kategori ? 1 : 0.35)
                        }
                        .animation(diam ? nil : Gerak.pindah, value: bagian.map(\.nilai))
                    }
                    .frame(width: 120, height: 120)
                    .contentShape(.circle)
                    .onTapGesture { titik in
                        let id = irisan(di: titik, sisi: 120, nilai: bagian.map(\.nilai)).map { bagian[$0].kategori.id }
                        irisanDipilih = id == irisanDipilih ? nil : id
                        Getar.pilih()
                    }
                    .accessibilityHidden(true)
                    angkaBesar(
                        dipilih.map { "\($0.kategori.nama)\($0.kategori.dihapus ? " · Dihapus" : "") · \(persen($0.nilai))%" }
                            ?? "Total \(kategori.rawValue)",
                        Rupiah.teks(dipilih?.nilai ?? jumlah))
                }
                LazyVStack(spacing: 0) {
                    ForEach(Array(bagian.enumerated()), id: \.element.kategori.id) { i, b in
                        Button {
                            rincian = b.kategori
                            rincianTampil = true
                        } label: {
                            HStack(spacing: Spasi.s8) {
                                Circle().fill(warnaBagian[min(i, 5)]).frame(width: 8, height: 8)
                                    .accessibilityHidden(true)
                                barisAngka(b.kategori, b.nilai, persen(b.nilai))
                            }
                            .frame(minHeight: 44)
                            .overlay(alignment: .bottom) { if i < bagian.count - 1 { Warna.pemisah.frame(height: 1) } }
                            .contentShape(.rect)
                            .accessibilityElement(children: .combine)
                        }
                        .buttonStyle(.baris)
                    }
                }
                Text("Per Pocket").gaya(.body).accessibilityAddTraits(.isHeader)
                batang(perPocket.map(\.nilai), jumlahPocket)
                LazyVStack(spacing: 0) {
                    ForEach(perPocket, id: \.pocket.id) { p in
                        Button { dilihat = p.pocket } label: {
                            barisPocket(p.pocket, p.nilai, persen: Int((Double(p.nilai) / Double(max(1, jumlahPocket)) * 100).rounded()))
                        }
                        .buttonStyle(.baris)
                        .overlay(alignment: .bottom) {
                            if p.pocket !== perPocket.last?.pocket { Warna.pemisah.frame(height: 1) }
                        }
                    }
                }
            }
        }
        .onChange(of: periode) { irisanDipilih = nil }
        .navigationDestination(item: $cari) { Cari(kategori: $0, periode: periode) }
        .lembar(tampil: $rincianTampil, selesai: { (cari, dituju) = (dituju, nil) }) {
            if let rincian { rincianSub(rincian) }
        }
    }

    private func barisAngka(_ k: Kategori, _ nilai: Int, _ persen: Int) -> some View {
        Tumpuk {
            Text("\(k.nama)\(Text(k.dihapus ? " · Dihapus" : "").foregroundStyle(Warna.teksSecondary))")
                .gaya(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Spasi.s8) {
                Text(Rupiah.teks(nilai)).gaya(.body).nominalUtuh()
                Text("\(persen)%").gaya(.label, Warna.teksSecondary).frame(minWidth: 36, alignment: .trailing)
                Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary).accessibilityHidden(true)
            }
            // Nominal dapat lebarnya dulu; nama yang turun baris, bukan angkanya.
            .layoutPriority(1)
        }
    }

    private func rincianSub(_ induk: Kategori) -> some View {
        let per = Hitung.perSub(transaksi, di: induk, periode: periode)
        let jumlah = per.reduce(0) { $0 + $1.total }
        func buka(_ k: Kategori) {
            dituju = k
            rincianTampil = false
        }
        return VStack(spacing: Spasi.s12) {
            LembarDaftar(judul: "\(induk.nama) · \(Rupiah.teks(jumlah))") {
                ForEach(per, id: \.kategori.id) { s in
                    BarisLembar(terakhir: s.kategori === per.last?.kategori) { buka(s.kategori) } isi: {
                        barisAngka(s.kategori, s.total, Int((Double(s.total) / Double(max(1, jumlah)) * 100).rounded()))
                    }
                }
            }
            Button("Lihat Transaksi \(induk.nama)") { buka(induk) }.buttonStyle(.kedua)
        }
    }

    private func angkaBesar(_ label: String, _ nilai: String) -> some View {
        VStack(alignment: .leading, spacing: Spasi.s2) {
            Text(label).gaya(.label, Warna.teksSecondary)
            Text(nilai).gaya(.title).lineLimit(1).minimumScaleFactor(0.5).angkaBergerak(nilai)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func batang(_ nilai: [Int], _ jumlah: Int) -> some View {
        GeometryReader { ruang in
            HStack(spacing: 0) {
                ForEach(Array(nilai.enumerated()), id: \.offset) { i, n in
                    warnaBagian[min(i, 5)].frame(width: ruang.size.width * CGFloat(n) / CGFloat(max(1, jumlah)))
                }
            }
        }
        .frame(height: 8)
        .clipShape(.capsule)
        .accessibilityHidden(true)
    }

    private func barisPocket(_ pocket: Pocket, _ nilai: Int, persen: Int) -> some View {
        HStack(spacing: Spasi.s12) {
            Ubin(ikon: "pocket", ukuran: .baris)
            Tumpuk(jarak: Spasi.s12) {
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(pocket.nama).gaya(.body).lineLimit(ukuranHuruf.isAccessibilitySize ? nil : 1)
                    Text(pocket.jenis.label).gaya(.label, Warna.teksSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: ukuranHuruf.isAccessibilitySize ? .leading : .trailing, spacing: Spasi.s2) {
                    Text(Rupiah.teks(nilai)).gaya(.body).nominalUtuh()
                    Text("\(persen)%").gaya(.label, Warna.teksSecondary)
                }
            }
        }
        .padding(.vertical, Spasi.s8)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var kalender: some View {
        let hari = RiwayatHari.susun(transaksi, perluDicek, di: periode)
        let bulan = "\(Tanggal.bulan(periode.selesai)) \(Calendar.renzo.component(.year, from: periode.selesai))"
        return kartu("Kalender", keterangan: bulan, tepi: Spasi.s16, jarak: Spasi.s8) {
            KisiKalender(
                periode: periode, perHari: Dictionary(uniqueKeysWithValues: hari.map { ($0.id, $0) }),
                terpilih: periode.memuat(hariIni) ? Calendar.renzo.startOfDay(for: hariIni) : nil, pilih: bukaKalender)
        }
    }
}
