import RenzoCore
import SwiftUI

public enum AksiKartu {
    case nominal, judul, kategori, pocket, pocketTujuan, pengeluaranAsal, tanggal
    case nanti, konfirmasi
    case samaLewati, bedaSimpan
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
    /// Hanya kartu di app: ada baris "Jenis" di paling atas.
    let ubahJenis: (() -> Void)?
    /// Arah uang tidak terbaca, jadi jenis harus dipilih dulu.
    let belumPasti: Bool
    /// Hanya kartu di app: ikon hapus untuk yang ternyata bukan transaksi.
    let hapus: (() -> Void)?
    /// Kartu di app: menempel ke tepi layar, hanya sudut atas yang membulat.
    let menempel: Bool
    let tombol: (AksiKartu, AnyView) -> Tombol

    public init(
        nominal: Int?, jenis: JenisTransaksi, judul: String, kategori: String?, pocket: String?, tanggal: Date,
        pocketTujuan: String? = nil, pengeluaranAsal: PengeluaranAsal? = nil, mirip: Mirip? = nil,
        menggantikan: String? = nil, ringkas: Bool = false, tombolSistem: Bool = false, belumPasti: Bool = false, ubahJenis: (() -> Void)? = nil,
        hapus: (() -> Void)? = nil, menempel: Bool = false,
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
            } else if mirip != nil {
                // "Beda, simpan" dan "Nanti" sudah dari tombol bawaan sistem.
                tombol(.samaLewati, AnyView(Text("Sama, lewati"))).buttonStyle(.kedua)
            }
        }
        .padding([.horizontal, .top], tepi)
        .padding(.bottom, menempel && !tombolSistem ? 0 : tepi)
        .modifier(AlasKartu(menempel: menempel, bayangan: tombolSistem ? nil : .tiga))
    }

    private var jarak: CGFloat { ringkas ? Spasi.s4 : Spasi.s8 }

    @ViewBuilder private var rincian: some View {
        Text(kepala).gaya(.label, Warna.teksSecondary).accessibilityAddTraits(.isHeader)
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
        isian(.nominal) {
            Text(nominal.map(belumPasti ? Rupiah.teks : jenis.teks) ?? "Rp –")
                .gaya(.display, nominal == nil ? Warna.teksTertiary : belumPasti ? Warna.teksPrimary : jenis.warna)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
        }
        if jenis != .transfer, !judul.isEmpty {
            isian(.judul) { Text(judul).gaya(.body).multilineTextAlignment(.center) }
        }
        if nominal == nil {
            isian(.nominal) {
                Text("Isi nominal").gaya(.body, tombolSistem ? Warna.teksSecondary : Warna.info).underline(!tombolSistem)
            }
        }
        if let mirip {
            Banner(
                "Mirip Transaksi Lain",
                pesan: ringkas
                    ? "\(Rupiah.teks(mirip.nominal)) sudah tercatat jam \(Tanggal.jam(mirip.tanggal))."
                    : "\(mirip.judul) \(Rupiah.teks(mirip.nominal)) sudah tercatat jam \(Tanggal.jam(mirip.tanggal)).",
                nada: .peringatan, radius: Radius.isi, jarak: ringkas ? Spasi.s8 : 13)
        }
        if let ubahJenis {
            Button(action: ubahJenis) {
                BarisIsian(
                    "Jenis", nilai: belumPasti ? "Pilih Jenis" : jenis.nama, menonjol: belumPasti,
                    pemisah: !belumPasti, ringkas: ringkas)
            }
            .buttonStyle(.plain)
        }
        if let menggantikan {
            BarisIsian("Menggantikan", nilai: menggantikan, pemisah: true, panah: false, ringkas: ringkas)
                .lineLimit(1)
        }
        // Hanya satu baris yang menonjol, supaya tinggi kartu iOS tidak bertambah: isian wajib pertama yang
        // masih kosong, atau baris utamanya bila semua sudah terisi.
        switch jenis {
        case _ where belumPasti:
            baris(.pocket, "Pocket", pocket ?? "Pilih Pocket", menonjol: false)
        case .transfer:
            let keKosong = pocket != nil && pocketTujuan == nil
            baris(.pocket, "Dari", pocket ?? "Pilih Pocket", menonjol: !keKosong)
            baris(.pocketTujuan, "Ke", pocketTujuan ?? "Pilih Pocket", menonjol: keKosong)
        case .refund:
            let pocketKosong = pengeluaranAsal != nil && pocket == nil
            // Di kartu sistem baris ini tidak bisa diketuk, jadi tidak menonjol dan tanpa panah.
            baris(
                .pengeluaranAsal, "Pengeluaran asal", asal ?? (tombolSistem ? "–" : "Pilih Pengeluaran"),
                menonjol: !tombolSistem && !pocketKosong, panah: !tombolSistem)
            baris(.pocket, "Pocket", pocket ?? "Pilih Pocket", menonjol: pocketKosong)
        case .pengeluaran, .pemasukan, .penyesuaian:
            baris(.kategori, "Kategori", kategori ?? "–", menonjol: pocket != nil)
            baris(.pocket, "Pocket", pocket ?? "Pilih Pocket", menonjol: pocket == nil)
        }
        // Kartu iOS dengan banner Mirip dan baris Menggantikan melewati tinggi yang muat. Tanggal dilepas di sana:
        // tidak bisa diubah dari kartu iOS, dan jamnya sudah disebut banner.
        if !(tombolSistem && mirip != nil && menggantikan != nil) {
            isian(.tanggal) {
                BarisIsian("Tanggal", nilai: Tanggal.lengkap(tanggal), panah: !tombolSistem, ringkas: ringkas)
            }
        }
    }

    private var tepi: CGFloat { ringkas ? Spasi.s8 : 13 }

    @ViewBuilder private var pasanganTombol: some View {
        tombol(mirip == nil ? .nanti : .samaLewati, AnyView(Text(mirip == nil ? "Nanti" : "Sama, lewati")))
            .buttonStyle(.kedua)
        tombol(mirip == nil ? .konfirmasi : .bedaSimpan, AnyView(Text(mirip == nil ? "Konfirmasi" : "Beda, simpan")))
            .buttonStyle(.utama)
            .disabled(!lengkap)
    }

    private var lengkap: Bool {
        let golongan = switch jenis {
        case .transfer: pocketTujuan
        case .refund: asal
        case .pengeluaran, .pemasukan, .penyesuaian: kategori
        }
        return !belumPasti && nominal != nil && pocket != nil && golongan != nil
    }

    private var asal: String? {
        pengeluaranAsal.map { "\(Tanggal.pendek($0.tanggal)) · \(Rupiah.teks($0.nominal))" }
    }

    private var kepala: String { jenis.kepalaKonfirmasi }

    private func baris(
        _ aksi: AksiKartu, _ label: String, _ nilai: String, menonjol: Bool, panah: Bool = true
    ) -> some View {
        isian(aksi) {
            BarisIsian(label, nilai: nilai, menonjol: menonjol, pemisah: !menonjol, panah: panah, ringkas: ringkas)
        }
    }

    private func isian(_ aksi: AksiKartu, @ViewBuilder label: () -> some View) -> some View {
        tombol(aksi, AnyView(label())).buttonStyle(.plain)
    }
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

private struct AlasKartu: ViewModifier {
    let menempel: Bool
    /// `nil` di kartu iOS: sistem memotong bayangannya jadi sudut abu-abu tajam di bawah kartu.
    let bayangan: Elevasi?

    @ViewBuilder func body(content: Content) -> some View {
        if menempel {
            content
                .background {
                    UnevenRoundedRectangle(topLeadingRadius: Radius.lembar, topTrailingRadius: Radius.lembar)
                        .fill(Warna.card).ignoresSafeArea()
                }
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
