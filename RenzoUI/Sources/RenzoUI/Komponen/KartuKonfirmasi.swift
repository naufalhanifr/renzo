import RenzoCore
import SwiftUI
import UIKit

public enum AksiKartu {
    case nominal, judul, kategori, subKategori, pocket, pocketTujuan, pengeluaranAsal, tanggal
    /// Baris "Orang" dan "Split Bill" pada uang masuk yang membayar Split Bill.
    case orang
    case nanti, konfirmasi
    case samaLewati, bedaSimpan, samaGanti
    /// Hanya kartu iOS.
    case jenis, ubahDiRenzo
}

/// Kartu yang sama dipakai di dalam app dan sebagai snippet App Intents.
///
/// `tombol` membungkus label dengan `Button` biasa di app, atau `Button(intent:)` di snippet.
/// Kembalikan `label` saja untuk aksi yang tidak didukung.
public struct KartuKonfirmasi<Tombol: View>: View {
    public typealias Mirip = (judul: String, nominal: Int, tanggal: Date)
    public typealias PengeluaranAsal = (tanggal: Date, nominal: Int)

    let nominal: Int?
    let jenis: JenisTransaksi
    let judul: String
    let kategori: String?
    let pocket: String?
    let tanggal: Date
    let pocketTujuan: String?
    let pengeluaranAsal: PengeluaranAsal?
    let mirip: Mirip?
    /// Judul Transaksi tercatat yang akan terhapus bila kartu ini dikonfirmasi.
    let menggantikan: String?
    let ringkas: Bool
    let tombolSistem: Bool
    @Environment(\.dynamicTypeSize) private var ukuranHuruf
    /// Hanya kartu di app: ada baris "Jenis" di paling atas.
    let ubahJenis: (() -> Void)?
    /// Arah uang tidak terbaca, jadi jenis harus dipilih dulu.
    let belumPasti: Bool
    /// Hanya kartu di app: ikon hapus untuk yang ternyata bukan transaksi.
    let hapus: (() -> Void)?
    /// Kartu di app: menempel ke tepi layar, hanya sudut atas yang membulat.
    let menempel: Bool
    let subKategori: String?
    /// Ada baris "Sub Kategori", juga selagi `subKategori` kosong.
    let adaSub: Bool
    /// Nama app pengirim notifikasi; kepalanya menjadi "Dari {dariApp}".
    let dariApp: String?
    let biaya: Int?
    /// Nominal Bills yang sudah tercatat sebelum berubah. Diisi: "Sama, ganti" dari sistem, "Beda, simpan" di kartu.
    let nominalLama: Int?
    /// Kembarannya masih menunggu, belum tercatat.
    let miripMenunggu: Bool
    /// Mirip dengan lebih dari satu catatan "Sudah": banner tanpa catatan, `mirip` kosong.
    let miripLebihDariSatu: Bool
    /// Hanya kartu di app: catatan pasangannya punya Refund atau Bills, jadi Transfer tidak bisa disimpan.
    let transferTerikat: Bool
    /// Nominalnya jauh di atas biasanya untuk nama itu. Hanya tanda.
    let lebihBesar: Bool
    /// Hanya kartu di app: digeser ke bawah untuk menutup.
    let tutup: (() -> Void)?
    /// `nil`: kartu tanpa baris "Orang".
    let orang: SplitBill.BarisOrang?
    /// Judul Pengeluaran yang ditagih; baris "Split Bill" menggantikan "Pengeluaran Asal".
    let splitBill: String?
    let tombol: (AksiKartu, AnyView) -> Tombol

    public init(
        nominal: Int?, jenis: JenisTransaksi, judul: String, kategori: String?, pocket: String?, tanggal: Date,
        pocketTujuan: String? = nil, pengeluaranAsal: PengeluaranAsal? = nil, mirip: Mirip? = nil,
        menggantikan: String? = nil, ringkas: Bool = false, tombolSistem: Bool = false, belumPasti: Bool = false, ubahJenis: (() -> Void)? = nil,
        hapus: (() -> Void)? = nil, menempel: Bool = false,
        subKategori: String? = nil, adaSub: Bool = false, dariApp: String? = nil, biaya: Int? = nil, nominalLama: Int? = nil,
        miripMenunggu: Bool = false, miripLebihDariSatu: Bool = false, transferTerikat: Bool = false, lebihBesar: Bool = false, orang: SplitBill.BarisOrang? = nil, splitBill: String? = nil, tutup: (() -> Void)? = nil,
        @ViewBuilder tombol: @escaping (AksiKartu, AnyView) -> Tombol
    ) {
        self.nominal = nominal
        self.jenis = jenis
        self.judul = judul
        self.kategori = kategori
        self.pocket = pocket
        self.tanggal = tanggal
        self.pocketTujuan = pocketTujuan
        self.pengeluaranAsal = pengeluaranAsal
        self.mirip = mirip
        self.menggantikan = menggantikan
        self.ringkas = ringkas
        self.tombolSistem = tombolSistem
        self.belumPasti = belumPasti
        self.ubahJenis = ubahJenis
        self.hapus = hapus
        self.menempel = menempel
        self.subKategori = subKategori
        self.adaSub = adaSub
        self.dariApp = dariApp
        // Satu aturan untuk popup dan kartu app: biaya hanya ikut tercatat pada Pengeluaran dan Transfer.
        self.biaya = jenis == .pengeluaran || jenis == .transfer ? biaya : nil
        self.nominalLama = nominalLama
        self.miripMenunggu = miripMenunggu
        self.miripLebihDariSatu = miripLebihDariSatu
        self.transferTerikat = transferTerikat
        self.lebihBesar = lebihBesar
        self.tutup = tutup
        self.orang = orang
        self.splitBill = splitBill
        self.tombol = tombol
    }

    public var body: some View {
        VStack(spacing: jarak) {
            if tombolSistem {
                rincian
            } else {
                // Huruf sangat besar: isian digulir, tidak dipadatkan sampai saling menimpa. Tombolnya tetap.
                ViewThatFits(in: .vertical) {
                    VStack(spacing: jarak) { rincian }
                    ScrollView { VStack(spacing: jarak) { rincian }.fixedSize(horizontal: false, vertical: true) }
                        .preference(key: DaftarTergulir.self, value: true)
                }
            }
            if !tombolSistem {
                if menempel {
                    AreaBawah(luber: tepi) { pasanganTombol }
                } else {
                    BarisTombol { pasanganTombol }
                }
            } else {
                HStack(spacing: Spasi.s8) {
                    // "Beda, simpan" (atau "Konfirmasi") dan "Nanti" sudah dari tombol bawaan sistem.
                    if nominalLama != nil {
                        tombolPopup(.bedaSimpan, "Beda, simpan")
                    } else if adaMirip {
                        tombolPopup(.samaLewati, "Sama, lewati")
                    } else {
                        // Aksinya sama dengan "Sama, lewati": tidak dicatat dan hilang dari Perlu Dicek.
                        tombolPopup(.samaLewati, "Jangan Dicatat", warna: Warna.peringatan)
                    }
                    tombolPopup(.ubahDiRenzo, "Ubah di Renzo")
                }
            }
        }
        .padding(.horizontal, tepi)
        // Ruang untuk garis geser.
        .padding(.top, tutup == nil ? tegak : Spasi.s24)
        .padding(.bottom, menempel && !tombolSistem ? 0 : tegak)
        .modifier(AlasKartu(menempel: menempel, bayangan: tombolSistem ? nil : .tiga, tutup: tutup))
        // shortcut: kartu iOS dibatasi tingginya oleh sistem, jadi hurufnya dibatasi; ukur ulang di SE bila isinya bertambah.
        .dynamicTypeSize(...batasHuruf)
    }

    /// Biaya di samping nominal. Di popup selalu, karena baris sendiri melewati tinggi yang diberi iOS; di app
    /// turun ke barisnya sendiri pada huruf aksesibilitas, supaya nominalnya tidak terjepit.
    private var biayaSebaris: Bool { tombolSistem || !ukuranHuruf.isAccessibilitySize }
    /// Hari ini: `sudah tercatat jam 12.00` / `jam 12.00, belum tercatat`.
    /// Hari lain: `sudah tercatat 26 Des 12.00` / `26 Des 12.00, belum tercatat`, tanggal dan bulan tidak dipisah baris.
    private func teksMirip(_ tanggal: Date) -> String {
        let jam = Tanggal.jam(tanggal)
        let waktu = Calendar.renzo.isDateInToday(tanggal)
            ? "jam \(jam)" : Tanggal.pendek(tanggal).replacingOccurrences(of: " ", with: "\u{00a0}") + " " + jam
        return miripMenunggu ? "\(waktu), belum tercatat" : "sudah tercatat \(waktu)"
    }

    private var adaMirip: Bool { mirip != nil || miripLebihDariSatu }
    private var adaBanner: Bool { adaMirip || nominalLama != nil }
    /// Popup dengan baris "Nama". Selagi "Mirip", baris itu menggantikan baris "Jenis" (Jenis lewat "Ubah di Renzo").
    /// Tanpa nominal tidak muat, jadi judulnya tetap di bawah "Rp –".
    private var barisNama: Bool {
        // Dengan baris "Orang", Nama dan Jenis tidak muat: keduanya lewat "Ubah di Renzo".
        tombolSistem && orang == nil && nominalLama == nil && nominal != nil && jenis != .transfer && !judul.isEmpty
            && !(adaMirip && belumPasti)
    }
    /// Popup berbanner tanpa baris "Nama" ("Sama, ganti"): nama app naik ke baris nama transaksi, supaya muat.
    private var namaSebaris: String? {
        tombolSistem && adaBanner && !barisNama && jenis != .transfer && !judul.isEmpty ? dariApp : nil
    }
    private var batasHuruf: DynamicTypeSize { !tombolSistem ? .accessibility5 : adaBanner ? .xLarge : .xxLarge }
    private var jarak: CGFloat { tombolSistem || ringkas ? Spasi.s4 : Spasi.s8 }
    private var tegak: CGFloat { !tombolSistem ? tepi : adaBanner || barisNama || orang != nil ? Spasi.s4 : Spasi.s12 }

    @ViewBuilder private var rincian: some View {
        if let app = namaSebaris {
            // Nama transaksinya yang dipotong bila tidak muat; nama app selalu utuh.
            HStack(spacing: Spasi.s4) {
                Text(judul).lineLimit(1).minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                Text("· \(app)").lineLimit(1).fixedSize()
            }
            .gaya(.bodyMedium)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        } else {
            judulKartu
        }
        HStack(alignment: .firstTextBaseline, spacing: Spasi.s8) {
            isian(.nominal) {
                Text(nominal.map(belumPasti ? Rupiah.teks : jenis.teks) ?? "Rp –")
                    .gaya(.display, nominal == nil ? Warna.teksTertiary : belumPasti ? Warna.teksPrimary : jenis.warna)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
            // Di popup ajakannya di samping "Rp –"; di baris sendiri melewati tinggi yang diberi iOS.
            if nominal == nil, tombolSistem { isiNominal }
            // Di popup tanda "lebih besar" ikut di samping, supaya tidak menambah tinggi.
            if biayaSebaris && biaya != nil || tombolSistem && lebihBesar {
                VStack(alignment: .leading, spacing: 0) {
                    if let biaya, biayaSebaris {
                        Text("Biaya admin \(Rupiah.teks(biaya))").gaya(.label).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    if lebihBesar && tombolSistem {
                        Text("Lebih besar dari biasanya")
                            .gaya(.label, Warna.peringatan).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
        }
        if jenis != .transfer, !judul.isEmpty, namaSebaris == nil, !barisNama {
            isian(.judul) { Text(judul).gaya(.body).multilineTextAlignment(.center) }
        }
        if nominal == nil, !tombolSistem { isiNominal }
        if let biaya, !biayaSebaris {
            Text("Biaya admin \(Rupiah.teks(biaya))".rpUtuh).gaya(.bodyMedium)
        }
        if lebihBesar, !tombolSistem {
            Text("Lebih besar dari biasanya").gaya(.label, Warna.peringatan).multilineTextAlignment(.center)
        }
        if transferTerikat {
            Banner(
                "Transfer tidak bisa disimpan",
                pesan: "Catatan pasangannya sudah punya Refund atau terhubung ke Bills. Ubah Jenis jadi Pemasukan atau Pengeluaran.",
                nada: .peringatan, radius: Radius.isi)
        } else if let nominalLama, let nominal {
            Banner("", pesan: "Mirip: \(Rupiah.teks(nominalLama)) jadi \(Rupiah.teks(nominal))".rpUtuh, nada: .peringatan, radius: Radius.isi, jarak: Spasi.s8)
        } else if miripLebihDariSatu, tombolSistem {
            Banner("", pesan: "Mirip: lebih dari satu catatan", nada: .peringatan, radius: Radius.isi, jarak: Spasi.s8)
        } else if miripLebihDariSatu {
            Banner(
                "Mirip Transaksi Lain", pesan: "Uang masuk ini mirip dengan lebih dari satu catatan yang sudah tercatat.",
                nada: .peringatan, radius: Radius.isi, jarak: ringkas ? Spasi.s8 : 13)
        } else if let mirip, tombolSistem {
            Banner("", pesan: "Mirip: \(teksMirip(mirip.tanggal))", nada: .peringatan, radius: Radius.isi, jarak: Spasi.s8)
        } else if let mirip {
            Banner(
                "Mirip Transaksi Lain",
                pesan: "\(ringkas ? "" : mirip.judul + " ")\(Rupiah.teks(mirip.nominal)) \(teksMirip(mirip.tanggal)).".rpUtuh,
                nada: .peringatan, radius: Radius.isi, jarak: ringkas ? Spasi.s8 : 13)
        }
        if transferTerikat { barisMenggantikan }
        if let ubahJenis {
            Button(action: ubahJenis) {
                BarisIsian(
                    "Jenis", nilai: belumPasti ? "Pilih Jenis" : jenis.nama, pemisah: true, ringkas: barisRingkas,
                    kosong: belumPasti)
            }
            .buttonStyle(.plain)
        } else if tombolSistem {
            if barisNama { baris(.judul, "Nama", judul) }
            if orang == nil, !barisNama || !adaMirip { baris(.jenis, "Jenis", belumPasti ? "Pilih Jenis" : jenis.nama, kosong: belumPasti) }
        }
        if !transferTerikat { barisMenggantikan }
        if let orang {
            baris(.orang, "Orang", namaOrang(orang), kosong: orang == .kosong)
        }
        switch jenis {
        case _ where belumPasti:
            baris(.pocket, "Pocket", pocket ?? "Pilih Pocket", kosong: pocket == nil)
        case .transfer:
            baris(.pocket, "Dari", pocket ?? "Pilih Pocket", kosong: pocket == nil)
            baris(.pocketTujuan, "Ke", pocketTujuan ?? "Pilih Pocket", kosong: pocketTujuan == nil)
        case .refund where splitBill != nil:
            baris(.orang, "Split Bill", splitBill ?? "")
            baris(.pocket, "Pocket", pocket ?? "Pilih Pocket", kosong: pocket == nil)
        case .refund:
            // Di kartu sistem baris ini tidak bisa diketuk, jadi tanpa panah.
            baris(
                .pengeluaranAsal, "Pengeluaran Asal", asal ?? (tombolSistem ? "–" : "Pilih Pengeluaran"),
                panah: !tombolSistem, kosong: asal == nil && !tombolSistem)
            baris(.pocket, "Pocket", pocket ?? "Pilih Pocket", kosong: pocket == nil)
        case .pengeluaran, .pemasukan, .penyesuaian:
            baris(.kategori, "Kategori", kategori ?? "Pilih Kategori", kosong: kategori == nil)
            if adaSub {
                if kategori == nil {
                    // Belum bisa diketuk sebelum Kategori dipilih.
                    BarisIsian("Sub Kategori", nilai: "Pilih Sub Kategori", pemisah: true, panah: false, ringkas: barisRingkas, kosong: true, satuBaris: tombolSistem)
                } else {
                    baris(.subKategori, "Sub Kategori", subKategori ?? "Pilih Sub Kategori", kosong: subKategori == nil)
                }
            }
            baris(.pocket, "Pocket", pocket ?? "Pilih Pocket", kosong: pocket == nil)
        }
        // Kartu iOS tanpa Tanggal: tidak bisa diubah dari sana.
        if !tombolSistem {
            isian(.tanggal) { BarisIsian("Tanggal", nilai: Tanggal.lengkap(tanggal), ringkas: ringkas) }
        }
    }

    private func namaOrang(_ baris: SplitBill.BarisOrang) -> String {
        if case .terpilih(let nama) = baris { nama } else { "Pilih" }
    }

    private var isiNominal: some View {
        isian(.nominal) {
            Text("Isi nominal").gaya(.body, tombolSistem ? Warna.teksSecondary : Warna.info).underline(!tombolSistem)
        }
    }

    private var judulKartu: some View {
        Text(dariApp.map { "Dari \($0)" } ?? kepala)
            .gaya(tombolSistem ? .bodyMedium : .label, tombolSistem ? Warna.teksPrimary : Warna.teksSecondary)
            .accessibilityAddTraits(.isHeader)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.5)
            // Selebar ikon hapus di kedua sisi, supaya judul tidak menimpanya.
            .padding(.horizontal, hapus == nil ? 0 : 48)
            .frame(maxWidth: .infinity, minHeight: hapus == nil ? nil : 44)
            .overlay(alignment: .trailing) {
                if let hapus {
                    Button(action: hapus) {
                        Image(ikon: "trash").foregroundStyle(Warna.ikonPrimary)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hapus")
                }
            }
    }

    @ViewBuilder private var barisMenggantikan: some View {
        if let menggantikan {
            BarisIsian("Menggantikan", nilai: menggantikan, pemisah: true, panah: false, ringkas: barisRingkas, satuBaris: tombolSistem)
                .lineLimit(1)
        }
    }

    private var tepi: CGFloat { tombolSistem ? Spasi.s12 : ringkas ? Spasi.s8 : 13 }
    /// Popup iOS juga rapat: baris "Jenis" dan "Ubah di Renzo" harus muat di batas tingginya.
    private var barisRingkas: Bool { ringkas || tombolSistem }

    /// `warna`: hanya "Jangan Dicatat", senada dengan tombolnya di pilihan Pocket.
    private func tombolPopup(_ aksi: AksiKartu, _ label: String, warna: Color? = nil) -> some View {
        let teks = Text(label).lineLimit(1).minimumScaleFactor(0.7)
        return tombol(aksi, warna.map { AnyView(teks.foregroundStyle($0)) } ?? AnyView(teks))
            .buttonStyle(GayaTombol(tipe: .secondary, tinggi: 44))
    }

    @ViewBuilder private var pasanganTombol: some View {
        if nominalLama != nil {
            tombol(.bedaSimpan, AnyView(Text("Beda, simpan"))).buttonStyle(.kedua).disabled(!lengkap)
            tombol(.samaGanti, AnyView(Text("Sama, ganti"))).buttonStyle(.utama)
        } else {
            pasanganBiasa
        }
    }

    @ViewBuilder private var pasanganBiasa: some View {
        tombol(adaMirip ? .samaLewati : .nanti, AnyView(Text(adaMirip ? "Sama, lewati" : "Nanti")))
            .buttonStyle(.kedua)
        tombol(adaMirip ? .bedaSimpan : .konfirmasi, AnyView(Text(adaMirip ? "Beda, simpan" : "Konfirmasi")))
            .buttonStyle(.utama)
            .disabled(!lengkap)
    }

    private var lengkap: Bool {
        let golongan = switch jenis {
        case .transfer: pocketTujuan
        case .refund: asal
        case .pengeluaran, .pemasukan, .penyesuaian: adaSub ? subKategori : kategori
        }
        return !transferTerikat && !belumPasti && nominal != nil && pocket != nil && golongan != nil
    }

    private var asal: String? {
        pengeluaranAsal.map { "\(Tanggal.pendek($0.tanggal)) · \(Rupiah.teks($0.nominal))".rpUtuh }
    }

    private var kepala: String { jenis.kepalaKonfirmasi }

    private func baris(_ aksi: AksiKartu, _ label: String, _ nilai: String, panah: Bool = true, kosong: Bool = false) -> some View {
        isian(aksi) {
            BarisIsian(label, nilai: nilai, pemisah: true, panah: panah, ringkas: barisRingkas, kosong: kosong, satuBaris: tombolSistem)
        }
    }

    private func isian(_ aksi: AksiKartu, @ViewBuilder label: () -> some View) -> some View {
        tombol(aksi, AnyView(label())).buttonStyle(.plain)
    }
}

extension View {
    /// Popup iOS digambar di ukuran huruf bawaan, bukan ukuran pemilik, jadi dipasang sendiri: sebesar ukuran
    /// pemilik selama isinya masih muat di batas tinggi popup.
    @MainActor public func pasPopup() -> some View {
        let diminta = DynamicTypeSize(UIApplication.shared.preferredContentSizeCategory) ?? .large
        return environment(\.dynamicTypeSize, hurufPopup(self, diminta: diminta))
    }
}

/// Yang terbesar sampai `diminta` yang tingginya paling banyak 340 pt. Lebar diukur sempit (layar SE), supaya tidak
/// terlalu optimis. Tidak pernah dikecilkan di bawah ukuran bawaan.
@MainActor func hurufPopup(_ isi: some View, diminta: DynamicTypeSize) -> DynamicTypeSize {
    DynamicTypeSize.allCases.reversed().first { ukuran in
        ukuran <= diminta
            && (ukuran <= .large
                || UIHostingController(rootView: isi.environment(\.dynamicTypeSize, ukuran))
                    .sizeThatFits(in: CGSize(width: 320, height: 2000)).height <= 340)
    } ?? diminta
}

extension JenisTransaksi {
    var nama: String {
        switch self {
        case .pengeluaran: "Pengeluaran"
        case .pemasukan: "Pemasukan"
        case .transfer: "Transfer"
        case .refund: "Refund"
        case .penyesuaian: "Penyesuaian"
        }
    }
}

private struct Geser: ViewModifier {
    let tutup: (() -> Void)?

    @ViewBuilder func body(content: Content) -> some View {
        if let tutup { content.tarikTutup(latar: Warna.card, tutup: tutup) } else { content }
    }
}

private struct AlasKartu: ViewModifier {
    let menempel: Bool
    /// `nil` di kartu iOS: sistem memotong bayangannya jadi sudut abu-abu tajam di bawah kartu.
    let bayangan: Elevasi?
    let tutup: (() -> Void)?

    @ViewBuilder func body(content: Content) -> some View {
        if menempel {
            content
                .background {
                    UnevenRoundedRectangle(topLeadingRadius: Radius.lembar, topTrailingRadius: Radius.lembar)
                        .fill(Warna.card).ignoresSafeArea()
                }
                // Sebelum `sampaiDasar`, supaya garisnya menempel di tepi atas kartu.
                .modifier(Geser(tutup: tutup))
                .sampaiDasar()
        } else {
            content.permukaan(Warna.card, garis: Warna.garisSubtle, elevasi: bayangan)
        }
    }
}

extension JenisTransaksi {
    /// Judul kepala kartu. Selama Jenis belum pasti, nilainya hanya pengisi (Pengeluaran).
    var kepalaKonfirmasi: String {
        switch self {
        case .pengeluaran, .penyesuaian: "Konfirmasi Transaksi"
        case .pemasukan: "Konfirmasi Pemasukan"
        case .transfer: "Konfirmasi Transfer"
        case .refund: "Konfirmasi Refund"
        }
    }
}
