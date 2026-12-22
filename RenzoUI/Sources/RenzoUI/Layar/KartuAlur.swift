import RenzoCore
import SwiftData
import SwiftUI

/// Kartu Konfirmasi di dalam app beserta lembar-lembar untuk mengubah isinya.
private struct KartuAlur: ViewModifier {
    private enum Ubah: String, Identifiable {
        case nominal, judul, kategori, pocket, pocketTujuan, pengeluaranAsal, tanggal
        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var context
    @Binding var kartu: PerluDicek?
    @Query private var antrean: [PerluDicek]
    @State private var ubah: Ubah?
    @State private var pesan: PesanToast?

    func body(content: Content) -> some View {
        content
            .lapisan(kartu != nil, letak: .bottom) {
                if let kartu, !kartu.isDeleted {
                    tampilan(kartu)
                        .padding(.bottom, Spasi.s8)
                        .sheet(item: $ubah) { bagian in
                            LembarUbah(isi: lembar(bagian, kartu))
                        }
                }
            }
            .toast($pesan)
            // Sudah dikonfirmasi atau dilewati dari kartu iOS: kartu di app ikut tertutup.
            .onChange(of: antrean.map(\.persistentModelID)) { _, masih in
                if let id = kartu?.persistentModelID, !masih.contains(id) {
                    ubah = nil
                    kartu = nil
                }
            }
    }

    private func tampilan(_ p: PerluDicek) -> some View {
        let mirip = (try? Pencatat.mirip(p, context)) ?? nil
        return KartuKonfirmasi(
            nominal: p.nominal, jenis: p.jenis, judul: p.judul, kategori: p.kategori?.nama, pocket: p.pocket?.nama,
            tanggal: p.tanggal, pocketTujuan: p.pocketTujuan?.nama,
            pengeluaranAsal: p.refundDari.map { ($0.tanggal, $0.nominal) },
            mirip: mirip.map { ($0.judul, $0.nominal, $0.tanggal) }
        ) { aksi, label in
            Button {
                switch aksi {
                case .nominal: ubah = .nominal
                case .judul: ubah = .judul
                case .kategori: ubah = .kategori
                case .pocket: ubah = .pocket
                case .pocketTujuan: ubah = .pocketTujuan
                case .pengeluaranAsal: ubah = .pengeluaranAsal
                case .tanggal: ubah = .tanggal
                case .nanti: kartu = nil
                case .konfirmasi, .bedaSimpan: konfirmasi(p)
                case .samaLewati: lewati(p)
                }
            } label: {
                label
            }
        }
    }

    @ViewBuilder private func lembar(_ bagian: Ubah, _ p: PerluDicek) -> some View {
        switch bagian {
        case .nominal:
            UbahNominal(jenis: p.jenis, nominal: p.nominal) { jenis, nominal in
                if jenis != p.jenis { p.kategori = nil }
                p.jenis = jenis
                p.nominal = nominal
                tersimpan()
            }
        case .judul:
            UbahJudul(judul: p.judul) { p.judul = $0; tersimpan() }
        case .kategori:
            LembarKategori(jenis: p.jenis == .pemasukan ? .pemasukan : .pengeluaran, terpilih: p.kategori) {
                p.kategori = $0
                tersimpan()
            }
        case .pocket:
            LembarPocket(kecuali: p.jenis == .transfer ? p.pocketTujuan : nil) { p.pocket = $0; tersimpan() }
        case .pocketTujuan:
            LembarPocket(kecuali: p.pocket) { p.pocketTujuan = $0; tersimpan() }
        case .pengeluaranAsal:
            LembarPengeluaranAsal { p.refundDari = $0; tersimpan() }
        case .tanggal:
            LembarTanggal(p.tanggal) { p.tanggal = $0; tersimpan() }
        }
    }

    private func tersimpan() {
        try? context.save()
        ubah = nil
    }

    private func konfirmasi(_ p: PerluDicek) {
        do {
            try Pencatat.konfirmasi(p, context)
            kartu = nil
            pesan = PesanToast("Transaksi tersimpan")
        } catch GalatCatat.pocketTujuanKosong {
            pesan = PesanToast("Pilih Pocket tujuan yang berbeda.", nada: .bahaya)
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }

    private func lewati(_ p: PerluDicek) {
        kartu = nil
        do { try Pencatat.lewati(p, context) } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}

extension View {
    /// Menampilkan Kartu Konfirmasi untuk `kartu` di atas layar ini.
    public func kartuKonfirmasi(_ kartu: Binding<PerluDicek?>) -> some View {
        modifier(KartuAlur(kartu: kartu))
    }
}

private struct UbahNominal: View {
    @State var jenis: JenisTransaksi
    @State var nominal: Int?
    let simpan: (JenisTransaksi, Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("Ubah jenis dan nominal").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach([JenisTransaksi.pengeluaran, .pemasukan, .transfer, .refund], id: \.self) { item in
                    BarisRadio(nama(item), terpilih: item == jenis) { jenis = item }
                }
            }
            NominalBesar(nilai: nominal)
            Keypad(nilai: $nominal)
            Button("Simpan") { simpan(jenis, nominal ?? 0) }
                .buttonStyle(.utama)
                .disabled((nominal ?? 0) == 0)
        }
    }

    private func nama(_ jenis: JenisTransaksi) -> String {
        switch jenis {
        case .pengeluaran: "Pengeluaran"
        case .pemasukan: "Pemasukan"
        case .transfer: "Transfer"
        case .refund: "Refund"
        case .penyesuaian: "Penyesuaian"
        }
    }
}

private struct UbahJudul: View {
    @State var judul: String
    let simpan: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("Ubah Judul").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            Input("Judul", nilai: $judul)
            Button("Simpan") { simpan(judul.trimmingCharacters(in: .whitespacesAndNewlines)) }
                .buttonStyle(.utama)
                .disabled(judul.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}
