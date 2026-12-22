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
    let ringkas: Bool
    let tombolSistem: Bool
    let tombol: (AksiKartu, AnyView) -> Tombol

    public init(
        nominal: Int?, jenis: JenisTransaksi, judul: String, kategori: String?, pocket: String?, tanggal: Date,
        pocketTujuan: String? = nil, pengeluaranAsal: PengeluaranAsal? = nil, mirip: Mirip? = nil,
        ringkas: Bool = false, tombolSistem: Bool = false, @ViewBuilder tombol: @escaping (AksiKartu, AnyView) -> Tombol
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
        self.ringkas = ringkas
        self.tombolSistem = tombolSistem
        self.tombol = tombol
    }

    public var body: some View {
        VStack(spacing: ringkas ? Spasi.s4 : Spasi.s8) {
            Text(kepala).gaya(.label, Warna.teksSecondary).accessibilityAddTraits(.isHeader)
            isian(.nominal) {
                Text(nominal.map(jenis.teks) ?? "Rp –")
                    .gaya(.display, nominal == nil ? Warna.teksTertiary : jenis.warna)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
            if jenis != .transfer {
                isian(.judul) { Text(judul).gaya(.body).multilineTextAlignment(.center) }
            }
            if nominal == nil {
                isian(.nominal) {
                    Text("Isi nominal").gaya(.body, tombolSistem ? Warna.teksSecondary : Warna.info).underline(!tombolSistem)
                }
            }
            if let mirip {
                Banner(
                    "Mirip transaksi lain",
                    pesan: ringkas
                        ? "\(Rupiah.teks(mirip.nominal)) sudah tercatat jam \(Tanggal.jam(mirip.tanggal))."
                        : "\(mirip.judul) \(Rupiah.teks(mirip.nominal)) sudah tercatat jam \(Tanggal.jam(mirip.tanggal)).",
                    nada: .peringatan, radius: Radius.isi, jarak: ringkas ? Spasi.s8 : 13)
            }
            switch jenis {
            case .transfer:
                isian(.pocket) { BarisIsian("Dari", nilai: pocket ?? "Pilih Pocket", menonjol: true, ringkas: ringkas) }
                isian(.pocketTujuan) { BarisIsian("Ke", nilai: pocketTujuan ?? "Pilih Pocket", pemisah: true, ringkas: ringkas) }
            case .refund:
                isian(.pengeluaranAsal) {
                    // Di kartu sistem baris ini tidak bisa diketuk, jadi tidak menonjol dan tanpa panah.
                    BarisIsian(
                        "Pengeluaran asal", nilai: asal ?? (tombolSistem ? "–" : "Pilih Pengeluaran"),
                        menonjol: !tombolSistem, panah: !tombolSistem, ringkas: ringkas)
                }
                isian(.pocket) { BarisIsian("Pocket", nilai: pocket ?? "Pilih Pocket", pemisah: true, ringkas: ringkas) }
            case .pengeluaran, .pemasukan, .penyesuaian:
                isian(.kategori) { BarisIsian("Kategori", nilai: kategori ?? "–", menonjol: true, ringkas: ringkas) }
                isian(.pocket) { BarisIsian("Pocket", nilai: pocket ?? "Pilih Pocket", pemisah: true, ringkas: ringkas) }
            }
            isian(.tanggal) { BarisIsian("Tanggal", nilai: Tanggal.lengkap(tanggal), panah: !tombolSistem, ringkas: ringkas) }
            if !tombolSistem {
                HStack(spacing: Spasi.s12) {
                    tombol(mirip == nil ? .nanti : .samaLewati, AnyView(Text(mirip == nil ? "Nanti" : "Sama, lewati")))
                        .buttonStyle(.kedua)
                    tombol(mirip == nil ? .konfirmasi : .bedaSimpan, AnyView(Text(mirip == nil ? "Konfirmasi" : "Beda, simpan")))
                        .buttonStyle(.utama)
                        .disabled(!lengkap)
                }
            } else if mirip != nil {
                // "Beda, simpan" dan "Nanti" sudah dari tombol bawaan sistem.
                tombol(.samaLewati, AnyView(Text("Sama, lewati"))).buttonStyle(.kedua)
            }
        }
        .padding(ringkas ? Spasi.s8 : 13)
        .permukaan(Warna.card, garis: Warna.garisSubtle, elevasi: .tiga)
    }

    private var lengkap: Bool {
        let golongan = switch jenis {
        case .transfer: pocketTujuan
        case .refund: asal
        case .pengeluaran, .pemasukan, .penyesuaian: kategori
        }
        return nominal != nil && pocket != nil && golongan != nil
    }

    private var asal: String? {
        pengeluaranAsal.map { "\(Tanggal.pendek($0.tanggal)) · \(Rupiah.teks($0.nominal))" }
    }

    private var kepala: String {
        switch jenis {
        case .pengeluaran, .penyesuaian: "Konfirmasi transaksi"
        case .pemasukan: "Konfirmasi Pemasukan"
        case .transfer: "Konfirmasi Transfer"
        case .refund: "Konfirmasi Refund"
        }
    }

    private func isian(_ aksi: AksiKartu, @ViewBuilder label: () -> some View) -> some View {
        tombol(aksi, AnyView(label())).buttonStyle(.plain)
    }
}
