import Charts
import RenzoCore
import SwiftData
import SwiftUI

public enum BagianStats: String, CaseIterable, Sendable { case ringkasan = "Ringkasan", bills = "Jadwal" }

/// Pilihan di kartu Tren dan Kategori.
private enum Arus: String, CaseIterable {
    case pengeluaran = "Pengeluaran", pemasukan = "Pemasukan"

    var warna: Color { self == .pengeluaran ? Warna.pengeluaran : Warna.pemasukan }

    func jumlah(_ transaksi: [Transaksi], di periode: Periode) -> Int {
        let total = Hitung.total(transaksi, di: periode)
        return self == .pengeluaran ? total.pengeluaran : total.pemasukan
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

/// Warna bagian ke-`i` dari `jumlah` bagian, untuk donat, titik, dan batang.
func warnaBagian(_ i: Int, dari jumlah: Int) -> Color {
    let semua = [
        Warna.teksPrimary, Warna.teksSecondary, Color(hex: 0x50545F), Warna.teksTertiary, Warna.teksDisabled,
        Warna.garisStrong,
    ]
    // Warna yang bersebelahan hampir sama: bila cukup tiga, dipakai yang berjauhan.
    return semua[jumlah <= 3 ? [0, 3, 5][min(i, 2)] : min(i, semua.count - 1)]
}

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

private let sisiDonat: CGFloat = 220
/// Jari-jari lubang dibanding jari-jari donat.
private let lubangDonat = 0.8

/// Irisan donat di bawah ketukan; `nil` di lubang tengah. Irisan mulai dari jam 12, searah jarum jam.
func irisan(di titik: CGPoint, sisi: CGFloat, nilai: [Int]) -> Int? {
    let (x, y) = (titik.x - sisi / 2, titik.y - sisi / 2)
    // Sedikit ke dalam lubang masih dihitung: cincinnya tipis untuk jari.
    guard hypot(x, y) > sisi / 2 * lubangDonat - 8 else { return nil }
    let sudut = atan2(x, -y)
    var sisa = (sudut < 0 ? sudut + 2 * .pi : sudut) / (2 * .pi) * Double(nilai.reduce(0, +))
    return nilai.firstIndex { sisa -= Double($0); return sisa < 0 }
}

/// Batang pembagian tipis, warna menurut urutan. Yang tidak `terpilih` diredupkan.
struct BatangBagian: View {
    let nilai: [Int]
    var terpilih: Int?

    var body: some View {
        let jumlah = CGFloat(max(1, nilai.reduce(0, +)))
        GeometryReader { ruang in
            HStack(spacing: 0) {
                ForEach(Array(nilai.enumerated()), id: \.offset) { i, n in
                    warnaBagian(i, dari: nilai.count).frame(width: ruang.size.width * CGFloat(n) / jumlah)
                        .opacity(terpilih == nil || terpilih == i ? 1 : 0.35)
                }
            }
        }
        .frame(height: 8)
        .clipShape(.capsule)
        .accessibilityHidden(true)
    }
}

private struct RingkasanStats: View {
    @Environment(\.dynamicTypeSize) private var ukuranHuruf
    @Query private var transaksi: [Transaksi]
    @Query private var bills: [Bills]
    @Query private var perluDicek: [PerluDicek]
    @State private var tren = Arus.pengeluaran
    /// Hari, Minggu, Bulan, atau Tahun; pilihan terakhir diingat.
    @AppStorage("satuanTren") private var satuan = SatuanTren.periode
    /// Titik Tren dan irisan donat yang sedang diketuk.
    @State private var titikDipilih: TitikTren?
    @State private var irisanDipilih: Kategori.ID?
    @State private var kategori = Arus.pengeluaran
    /// Kategori yang Detail-nya terbuka.
    @State private var rincian: Kategori?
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
            // Huruf sangat besar: nominalnya sebaris sendiri supaya bisa mengecil utuh.
            keterangan: ukuranHuruf.isAccessibilitySize
                ? "\(angka.sisaHari) hari lagi\n\(Rupiah.teks(terpakai))\nterpakai"
                : "\(angka.sisaHari) hari lagi · \(Rupiah.teks(terpakai).rpUtuh) terpakai")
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
            Tumpuk {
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
        let hasil = Hitung.tren(
            transaksi, pemasukan: tren == .pemasukan, satuan: satuan, periode: periode, hariIni: hariIni)
        let titik = hasil.titik
        let dipilih = titik.first { $0 == titikDipilih }
        // Hari: titiknya rapat, jadi hanya yang terakhir dan yang diketuk yang bertitik.
        let bertitik = { (t: TitikTren) in satuan != .hari || t == hasil.ini || t == dipilih }
        // Ketuk lagi untuk kembali ke rata-rata.
        let pilih = { (t: TitikTren) in
            titikDipilih = t == titikDipilih ? nil : t
            Getar.pilih()
        }
        return kartu("Tren") {
            SegmentedControl(Arus.allCases, terpilih: $tren)
            Alir(jarak: Spasi.s8) {
                ForEach(SatuanTren.allCases, id: \.self) { s in
                    Button {
                        if s != satuan { Getar.pilih() }
                        satuan = s
                    } label: {
                        LabelChip(nama: s.nama, ikon: nil, terpilih: s == satuan).animation(Gerak.pudar, value: satuan)
                    }
                    .buttonStyle(.kartu)
                    .accessibilityAddTraits(s == satuan ? .isSelected : [])
                }
            }
            angkaKecil(
                dipilih.map { satuan.tanggal($0) } ?? "Rata-Rata per \(satuan.per)",
                Rupiah.teks(dipilih?.nilai ?? hasil.rataRata))
            let dasar = batasGrafik(titik.map(\.nilai))
            Tumbuh("tren") { tumbuh in
                Chart(Array(titik.enumerated()), id: \.offset) { i, t in
                    let nilai = tumbuh ? t.nilai : dasar.lowerBound
                    LineMark(x: .value("Titik", i), y: .value("Nilai", nilai))
                        .foregroundStyle(Warna.teksPrimary)
                    if bertitik(t) {
                        PointMark(x: .value("Titik", i), y: .value("Nilai", nilai))
                            .foregroundStyle(t == hasil.ini ? tren.warna : Warna.teksPrimary)
                            .symbolSize(t == dipilih ? 120 : 40)
                    }
                }
                .chartGesture { grafik in
                    SpatialTapGesture().onEnded { ketuk in
                        guard let x = grafik.value(atX: ketuk.location.x, as: Double.self) else { return }
                        pilih(titik[min(max(Int(x.rounded()), 0), titik.count - 1)])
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
                ForEach(Array(titik.enumerated()), id: \.offset) { i, t in
                    VStack(spacing: Spasi.s2) {
                        if satuan != .hari {
                            Text(Rupiah.ringkas(t.nilai)).gaya(.kecil, t == hasil.ini ? tren.warna : Warna.teksPrimary)
                                .lineLimit(1).minimumScaleFactor(0.5)
                        }
                        // Hari: hanya tiap 7 hari, dan labelnya boleh lebih lebar dari kolomnya.
                        if satuan != .hari || i % 7 == 0 {
                            Text(satuan.label(t, tanggalMulai: tanggalMulai)).gaya(.kecil, Warna.teksSecondary)
                                .lineLimit(1).minimumScaleFactor(satuan == .hari ? 1 : 0.5)
                                .fixedSize(horizontal: satuan == .hari, vertical: false)
                        }
                    }
                    // Setinggi baris: sel Hari tanpa label tetap punya luas, supaya bisa diketuk dan dibaca VoiceOver.
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    // Label di bawah titik ikut bisa diketuk, juga lewat VoiceOver; grafiknya tersembunyi dari VoiceOver.
                    .contentShape(.rect)
                    .onTapGesture { pilih(t) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(satuan.tanggal(t))
                    .accessibilityValue(Rupiah.teks(t.nilai))
                    .accessibilityAddTraits(t == dipilih ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { pilih(t) }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            // Batas yang sama dengan kisi Calendar, supaya label antarbulan tidak berdempetan.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            // Periode yang sudah lewat: bukan "Hari Ini" atau "Periode Ini", tapi nama titiknya. Tahun tidak dipotong chip.
            let lewat = satuan != .tahun && hariIni >= periode.batas
            Tumpuk(sejajar: .top) {
                angkaKecil(
                    lewat ? hasil.lalu.map { satuan.namaTitik($0, tanggalMulai: tanggalMulai) } ?? satuan.lalu : satuan.lalu,
                    hasil.lalu.map { Rupiah.teks($0.nilai) } ?? "–")
                angkaKecil(
                    lewat ? satuan.namaTitik(hasil.ini, tanggalMulai: tanggalMulai) : satuan.ini,
                    Rupiah.teks(hasil.ini.nilai), tren.warna)
            }
        }
        .onChange(of: periode) { titikDipilih = nil }
        .onChange(of: satuan) { titikDipilih = nil }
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
            SegmentedControl(Arus.allCases, terpilih: $kategori)
            if bagian.isEmpty {
                Text("Belum Ada Transaksi").gaya(.body, Warna.teksSecondary).frame(maxWidth: .infinity, minHeight: 62)
            } else {
                let angka = angkaTengah(
                    dipilih?.kategori.nama ?? "Total \(kategori.rawValue)",
                    akhiran: dipilih.map { "\($0.kategori.dihapus ? " · Dihapus" : "") · \(persen($0.nilai))%" } ?? "",
                    Rupiah.teks(dipilih?.nilai ?? jumlah))
                let donat = Tumbuh("donat", pudarSaja: true) { _ in
                    Chart(Array(bagian.enumerated()), id: \.offset) { i, b in
                        SectorMark(
                            angle: .value(b.kategori.nama, b.nilai), innerRadius: .ratio(lubangDonat), angularInset: 1
                        )
                        .foregroundStyle(warnaBagian(i, dari: bagian.count))
                        .opacity(dipilih == nil || dipilih?.kategori === b.kategori ? 1 : 0.35)
                    }
                    .animation(diam ? nil : Gerak.pindah, value: bagian.map(\.nilai))
                }
                .frame(width: sisiDonat, height: sisiDonat)
                .accessibilityHidden(true)
                // Huruf aksesibilitas tidak muat di lubang: teksnya di bawah donat.
                VStack(spacing: Spasi.s12) {
                    donat
                        .overlay {
                            if !ukuranHuruf.isAccessibilitySize {
                                angka.frame(width: sisiDonat * lubangDonat - Spasi.s16)
                            }
                        }
                        .contentShape(.circle)
                        .onTapGesture { titik in
                            let id = irisan(di: titik, sisi: sisiDonat, nilai: bagian.map(\.nilai))
                                .map { bagian[$0].kategori.id }
                            irisanDipilih = id == irisanDipilih ? nil : id
                            Getar.pilih()
                        }
                    if ukuranHuruf.isAccessibilitySize { angka }
                }
                .frame(maxWidth: .infinity)
                LazyVStack(spacing: 0) {
                    ForEach(Array(bagian.enumerated()), id: \.element.kategori.id) { i, b in
                        Button {
                            rincian = b.kategori
                        } label: {
                            HStack(spacing: Spasi.s8) {
                                Circle().fill(warnaBagian(i, dari: bagian.count)).frame(width: 8, height: 8)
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
                // Sampai ke tepi kartu; jarak bawahnya menyamai ruang di dalam baris Kategori di atasnya.
                Warna.pemisah.frame(height: 1).padding(.horizontal, -Spasi.s12).padding(.bottom, Spasi.s12)
                Text("Per Pocket").gaya(.body).accessibilityAddTraits(.isHeader)
                BatangBagian(nilai: perPocket.map(\.nilai))
                LazyVStack(spacing: 0) {
                    ForEach(perPocket, id: \.pocket.id) { p in
                        let baris = barisPocket(p.pocket, p.nilai, persen: Int((Double(p.nilai) / Double(max(1, jumlahPocket)) * 100).rounded()))
                        Group {
                            // Pocket dihapus tidak punya Detail Pocket lagi.
                            if p.pocket.dihapus { baris } else { Button { dilihat = p.pocket } label: { baris }.buttonStyle(.baris) }
                        }
                        .overlay(alignment: .bottom) {
                            if p.pocket !== perPocket.last?.pocket { Warna.pemisah.frame(height: 1) }
                        }
                    }
                }
            }
        }
        .onChange(of: periode) { irisanDipilih = nil }
        .navigationDestination(item: $rincian) { DetailKategori(induk: $0, periode: periode) }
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

    /// `akhiran` tidak ikut terpotong bila nama Kategorinya panjang.
    private func angkaTengah(_ label: String, akhiran: String, _ nilai: String) -> some View {
        VStack(spacing: Spasi.s2) {
            if ukuranHuruf.isAccessibilitySize {
                Text(label + akhiran).gaya(.label, Warna.teksSecondary)
            } else {
                HStack(spacing: 0) {
                    Text(label).gaya(.label, Warna.teksSecondary)
                    Text(akhiran).gaya(.label, Warna.teksSecondary).fixedSize()
                }
                .lineLimit(1)
            }
            Text(nilai).gaya(.title).nominalUtuh().angkaBergerak(nilai)
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
    }

    private func barisPocket(_ pocket: Pocket, _ nilai: Int, persen: Int) -> some View {
        HStack(spacing: Spasi.s12) {
            Ubin(ikon: "pocket", ukuran: .baris)
            Tumpuk(jarak: Spasi.s12) {
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text("\(pocket.nama)\(Text(pocket.dihapus ? " · Dihapus" : "").foregroundStyle(Warna.teksSecondary))")
                        .gaya(.body).lineLimit(ukuranHuruf.isAccessibilitySize ? nil : 1)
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

extension SatuanTren {
    /// Di chip.
    fileprivate var nama: String {
        switch self {
        case .hari: "Hari"
        case .minggu: "Minggu"
        case .periode: "Bulan"
        case .tahun: "Tahun"
        }
    }

    /// "Rata-Rata per …".
    fileprivate var per: String { self == .periode ? "Periode" : nama }

    fileprivate var lalu: String {
        switch self {
        case .hari: "Kemarin"
        case .minggu: "Minggu Lalu"
        case .periode: "Periode Lalu"
        case .tahun: "Tahun Lalu"
        }
    }

    fileprivate var ini: String { "\(per) Ini" }

    /// Di bawah grafik: "8", "7–13", "Des", "2026".
    fileprivate func label(_ t: TitikTren, tanggalMulai: Int) -> String {
        let kalender = Calendar.renzo
        let hari = { (d: Date) in kalender.component(.day, from: d) }
        switch self {
        case .hari: return "\(hari(t.mulai))"
        case .minggu where t.akhir == t.mulai: return "\(hari(t.mulai))"
        case .minggu: return "\(hari(t.mulai))–\(hari(t.akhir))"
        case .periode: return Tanggal.bulan(Periode(tanggalMulai: tanggalMulai, memuat: t.mulai).selesai)
        case .tahun: return "\(kalender.component(.year, from: t.mulai))"
        }
    }

    /// Angka di bawah grafik untuk Periode yang sudah lewat: "27 Des", "21–27 Des", "Des".
    fileprivate func namaTitik(_ t: TitikTren, tanggalMulai: Int) -> String {
        let kalender = Calendar.renzo
        switch self {
        // Minggu yang terpotong tinggal satu hari: "30 Nov", bukan "30–30 Nov".
        case .hari, .minggu where t.akhir == t.mulai: return Tanggal.pendek(t.mulai)
        case .minggu where kalender.isDate(t.mulai, equalTo: t.akhir, toGranularity: .month):
            return "\(kalender.component(.day, from: t.mulai))–\(Tanggal.pendek(t.akhir))"
        case .minggu: return "\(Tanggal.pendek(t.mulai)) – \(Tanggal.pendek(t.akhir))"
        case .periode, .tahun: return label(t, tanggalMulai: tanggalMulai)
        }
    }

    /// Titik yang diketuk: "Rab, 30 Des 2026", "21–27 Des 2026", "1 Des – 31 Des 2026", "2026".
    fileprivate func tanggal(_ t: TitikTren) -> String {
        let kalender = Calendar.renzo
        switch self {
        case .hari:
            return Tanggal.hariPendek(t.mulai)
        case .minggu where t.akhir == t.mulai:
            return Tanggal.tanpaHari(t.mulai)
        case .minggu where kalender.isDate(t.mulai, equalTo: t.akhir, toGranularity: .month):
            return "\(kalender.component(.day, from: t.mulai))–\(Tanggal.tanpaHari(t.akhir))"
        case .minggu, .periode:
            return "\(Tanggal.pendek(t.mulai)) – \(Tanggal.tanpaHari(t.akhir))"
        case .tahun:
            return "\(kalender.component(.year, from: t.mulai))"
        }
    }
}

extension TitikTren {
    /// Hari terakhir titik ini.
    fileprivate var akhir: Date { Calendar.renzo.date(byAdding: .day, value: -1, to: batas)! }
}
