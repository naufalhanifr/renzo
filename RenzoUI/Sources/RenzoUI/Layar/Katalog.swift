#if DEBUG
import RenzoCore
import SwiftUI

/// Semua komponen dan variannya untuk dibandingkan dengan Figma. Tidak ikut rilis.
public struct Katalog: View {
    public enum Bagian: String, CaseIterable { case komponen, lapisan, kartu, mirip, belum, transfer, refund, dialog, sheet, ringkas, terkunci, gagal, pilihan, jenis }

    let bagian: Bagian
    @State private var teks = ""
    @State private var terisi = "Bayar Warung Sederhana"
    @State private var tampil = true
    @State private var pilihan = Home.Tampilan.daily

    public init(_ bagian: Bagian) { self.bagian = bagian }

    public var body: some View {
        switch bagian {
        case .komponen: komponen
        case .lapisan: pesan
        case .kartu: latar { kartu() }
        case .mirip: latar { kartu(mirip: ("Bayar Warung Sederhana", 45_000, waktu.addingTimeInterval(-300))) }
        case .belum: latar { kartu(nominal: nil) }
        case .transfer: latar { kartu(nominal: 500_000, jenis: .transfer) }
        case .refund: latar { kartu(nominal: 27_000, jenis: .refund) }
        case .dialog:
            Warna.page.ignoresSafeArea().lapisan(true) {
                Dialog("Judul dialog", isi: "Isi dialog yang cukup panjang sampai dua baris teks.") {
                    Button("Batal") {}.buttonStyle(.kedua)
                    Button("Hapus") {}.buttonStyle(.utama)
                }
            }
        case .terkunci: Terkunci(gagal: false) { _ in }
        case .gagal: Terkunci(gagal: true) { _ in }
        case .pilihan:
            VStack(spacing: Spasi.s4) {
                Diukur {
                    KartuPilihan(
                        judul: "Pilih Kategori",
                        pilihan: ["Makan", "Transport", "Belanja Harian", "Tagihan", "Belanja"].map {
                            (UUID(), $0, "katLainnya")
                        }, terpilih: nil, ringkasan: "Bayar Warung Sederhana · −Rp 45.000",
                        lain: ("Kategori Lain", { label in AnyView(Button {} label: { label }) })
                    ) { _, label in Button {} label: { label } }
                }
                Diukur {
                    KartuKonfirmasi(
                        nominal: 45_000, jenis: .pengeluaran, judul: "Bayar Warung Sederhana", kategori: "Makan",
                        pocket: "GoPay", tanggal: waktu, mirip: ("Bayar Warung Sederhana", 45_000, waktu),
                        ringkas: true, tombolSistem: true
                    ) { _, label in Button {} label: { label } }
                }
            }
            .padding(.horizontal, Spasi.s16)
        case .jenis:
            VStack(spacing: Spasi.s12) {
                ForEach([false, true], id: \.self) { belum in
                    KartuKonfirmasi(
                        nominal: 45_000, jenis: .pengeluaran, judul: belum ? "" : "Bayar Warung Sederhana",
                        kategori: "Makan", pocket: "GoPay", tanggal: waktu, belumPasti: belum, ubahJenis: {}
                    ) { _, label in Button {} label: { label } }
                }
            }
            .padding(.horizontal, Spasi.s16)
        case .ringkas:
            ScrollView {
                VStack(spacing: Spasi.s4) {
                    // "Pilih tiap kali": Pocket belum dipilih.
                    Diukur {
                        KartuKonfirmasi(
                            nominal: 45_000, jenis: .pengeluaran, judul: "Bayar Warung Sederhana", kategori: "Makan",
                            pocket: nil, tanggal: waktu, ringkas: true
                        ) { _, label in Button {} label: { label } }
                    }
                    // Popup dengan baris "Nama": nama panjang, biaya, dan "Lebih besar dari biasanya".
                    Diukur {
                        KartuKonfirmasi(
                            nominal: 250_000, jenis: .pengeluaran,
                            judul: "Bayar Warung Contoh Cabang Pasar Baru Sebelah Toko Karangan", kategori: "Makan",
                            pocket: "GoPay", tanggal: waktu, ringkas: true, tombolSistem: true, subKategori: "Jajan",
                            adaSub: true, dariApp: "GoPay", biaya: 2_500, lebihBesar: true
                        ) { _, label in Button {} label: { label } }
                    }
                    // Kartu iOS tertinggi: Mirip dan Menggantikan bersamaan.
                    Diukur {
                        KartuKonfirmasi(
                            nominal: 125_000_000, jenis: .transfer, judul: "Transfer", kategori: nil, pocket: "BCA",
                            tanggal: waktu, pocketTujuan: "GoPay", mirip: ("Bayar Lainnya", 500_000, waktu),
                            menggantikan: "Bayar Lainnya", ringkas: true, tombolSistem: true,
                            dariApp: "Livin' by Mandiri dan Jago", biaya: 25_000
                        ) { _, label in Button {} label: { label } }
                    }
                    Diukur { kartu(mirip: ("Bayar Warung Sederhana", 45_000, waktu), ringkas: true) }
                    Diukur { kartu(nominal: 500_000, jenis: .transfer, ringkas: true) }
                    Diukur { kartu(nominal: 500_000, jenis: .transfer, ringkas: true, menggantikan: "Transfer ke Toko Uji") }
                    Diukur { kartu(nominal: 27_000, jenis: .refund, ringkas: true) }
                    KartuKonfirmasi(
                        nominal: 500_000, jenis: .transfer, judul: "Transfer", kategori: nil, pocket: "Mandiri",
                        tanggal: waktu, ringkas: true, tombolSistem: true
                    ) { _, label in Button {} label: { label } }
                }
                .padding(.horizontal, Spasi.s16)
            }
            .background(Warna.page)
        case .sheet:
            Warna.page.ignoresSafeArea().bottomSheet(tampil: $tampil) {
                VStack(alignment: .leading, spacing: Spasi.s12) {
                    Text("Ubah Judul").gaya(.subtitle)
                    Input("Judul", nilai: $terisi)
                    Button("Simpan") {}.buttonStyle(.utama)
                }
            }
        }
    }

    private let waktu = ContohData.hariIni.addingTimeInterval(-90 * 60)

    private func latar(@ViewBuilder _ isi: () -> some View) -> some View {
        Warna.page.ignoresSafeArea().lapisan(true, letak: .bottom, isi: isi)
    }

    private func kartu(
        nominal: Int? = 45_000, jenis: JenisTransaksi = .pengeluaran, mirip: KartuKonfirmasi<Button<AnyView>>.Mirip? = nil,
        ringkas: Bool = false, menggantikan: String? = nil
    ) -> some View {
        KartuKonfirmasi(
            nominal: nominal, jenis: jenis, judul: jenis == .refund ? "Refund Minimarket Harapan" : "Bayar Warung Sederhana",
            kategori: "Makan", pocket: jenis == .transfer ? "Mandiri" : "GoPay", tanggal: waktu, pocketTujuan: "Jago",
            pengeluaranAsal: (waktu, 127_000), mirip: mirip, menggantikan: menggantikan, ringkas: ringkas
        ) { _, label in Button {} label: { label } }
    }

    private var komponen: some View {
        ScrollView {
            VStack(spacing: Spasi.s12) {
                HStack(spacing: Spasi.s12) {
                    Button("Nanti") {}.buttonStyle(.kedua)
                    Button("Konfirmasi") {}.buttonStyle(.utama)
                }
                HStack(spacing: Spasi.s12) {
                    Button("Nanti") {}.buttonStyle(.kedua)
                    Button("Konfirmasi") {}.buttonStyle(.utama)
                }
                .disabled(true)
                Input("Judul", contoh: "Boleh kosong", nilai: $teks)
                Input("Judul", nilai: $terisi)
                Input("Judul", nilai: $terisi, galat: "Judul terlalu panjang")
                Input("Judul", nilai: $terisi).disabled(true)
                SegmentedControl(Home.Tampilan.allCases, terpilih: $pilihan)
                BarisIsian("Kategori", nilai: "Makan", menonjol: true)
                BarisIsian("Pocket", nilai: "GoPay", pemisah: true)
                EmptyState(ikon: "receipt", judul: "Belum ada transaksi", isi: "Transaksi Periode ini akan muncul di sini.")
            }
            .padding(Spasi.s16)
        }
        .background(Warna.page)
    }

    private var pesan: some View {
        VStack(spacing: Spasi.s12) {
            Toast("Transaksi tersimpan", nada: .sukses)
            Toast("Saldo disembunyikan", nada: .info)
            Toast("Gagal menyimpan", nada: .bahaya)
            Toast("Bills dihapus", nada: .info, aksi: AksiToast("Undo") {})
            Toast("Tidak bisa dikembalikan, datanya sudah berubah sejak dihapus.", nada: .info, aksi: AksiToast("Undo") {})
            Banner("Sukses", pesan: "Pesan satu baris.", nada: .sukses)
            Banner("Mirip transaksi lain", pesan: "Pesan yang panjang sampai turun ke baris kedua di dalam banner.", nada: .peringatan)
            Banner("Bahaya", pesan: "Pesan satu baris.", nada: .bahaya)
            Banner("Info", pesan: "Pesan satu baris.", nada: .info)
        }
        .padding(Spasi.s16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Warna.page)
    }
}

/// Menulis tinggi isinya, untuk batas tinggi snippet.
private struct Diukur<Isi: View>: View {
    @ViewBuilder let isi: Isi
    @State private var tinggi: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            Text("\(Int(tinggi)) pt").gaya(.label)
            isi.onGeometryChange(for: CGFloat.self, of: \.size.height) { tinggi = $0 }
        }
    }
}

#Preview("Komponen") { Katalog(.komponen) }
#Preview("Toast dan Banner") { Katalog(.lapisan) }
#Preview("Kartu Konfirmasi") { Katalog(.kartu) }
#Preview("Mirip transaksi") { Katalog(.mirip) }
#Preview("Isian belum lengkap") { Katalog(.belum) }
#endif
