import RenzoCore
import SwiftUI

/// Pilihan Kategori atau Pocket di dalam snippet, yang tidak punya lembar dan gulir.
///
/// `tombol` membungkus label dengan `Button(intent:)`; `id` bernilai `nil` untuk "Kembali".
public struct KartuPilihan<Tombol: View>: View {
    public typealias Pilihan = (id: UUID, nama: String, ikon: String?)

    let judul: String
    let pilihan: [Pilihan]
    let terpilih: UUID?
    /// Keterangan paling banyak dua baris, misalnya bila daftarnya dibatasi.
    let catatan: String?
    let tombol: (UUID?, AnyView) -> Tombol

    public init(
        judul: String, pilihan: [Pilihan], terpilih: UUID?, catatan: String? = nil,
        @ViewBuilder tombol: @escaping (UUID?, AnyView) -> Tombol
    ) {
        self.judul = judul
        self.pilihan = pilihan
        self.terpilih = terpilih
        self.catatan = catatan
        self.tombol = tombol
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spasi.s8) {
            Text(judul).gaya(.subtitle).accessibilityAddTraits(.isHeader)
            // Di atas daftar, supaya tidak terpotong bila pilihannya banyak.
            tombol(nil, AnyView(Text("Kembali"))).buttonStyle(.kedua)
            if let catatan {
                Text(catatan).gaya(.label, Warna.teksSecondary).lineLimit(2).minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Alir(jarak: Spasi.s6) {
                ForEach(pilihan, id: \.id) { item in
                    let dipilih = item.id == terpilih
                    tombol(item.id, AnyView(LabelChip(nama: item.nama, ikon: item.ikon, terpilih: dipilih)))
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(dipilih ? .isSelected : [])
                }
            }
        }
        .padding(Spasi.s8)
        // Tanpa bayangan: di kartu iOS sistem memotongnya jadi sudut abu-abu tajam.
        .permukaan(Warna.card, garis: Warna.garisSubtle)
    }
}

/// Pilihan Pocket di kartu iOS: transaksinya tetap terlihat di atas baris Pocket. Tanpa saldo: kartu ini tampil
/// di luar app, tanpa Face ID, juga di layar kunci.
/// Sampai tiga Pocket satu per baris, lebih dari itu dua kolom; kartunya digulir bila tetap tidak muat.
public struct KartuPilihPocket<Tombol: View>: View {
    public typealias Pilihan = (id: UUID, nama: String)

    let nominal: Int?
    let jenis: JenisTransaksi
    let judul: String
    let pilihan: [Pilihan]
    let terpilih: UUID?
    let catatan: String?
    /// Salah bila pilihannya terbuka sendiri: tidak ada kartu sebelumnya untuk dikembalikan.
    let kembali: Bool
    /// Sisi yang sedang dipilih, untuk Transfer.
    let tujuan: Bool
    let tombol: (UUID?, AnyView) -> Tombol

    public init(
        nominal: Int?, jenis: JenisTransaksi, judul: String, pilihan: [Pilihan], terpilih: UUID?,
        catatan: String? = nil, kembali: Bool, tujuan: Bool = false, @ViewBuilder tombol: @escaping (UUID?, AnyView) -> Tombol
    ) {
        self.nominal = nominal
        self.jenis = jenis
        self.judul = judul
        self.pilihan = pilihan
        self.terpilih = terpilih
        self.catatan = catatan
        self.kembali = kembali
        self.tujuan = tujuan
        self.tombol = tombol
    }

    @Environment(\.dynamicTypeSize) private var ukuranHuruf
    // Sistem memilih baris saat daftar diseret untuk menggulir, jadi daftar panjang dipadatkan agar tidak perlu digulir.
    // shortcut: muat tanpa gulir hanya sampai 12 Pocket di ukuran huruf biasa; ubah bila sistem mengizinkan gestur.
    private var padat: Bool { pilihan.count > 6 && !ukuranHuruf.isAccessibilitySize }

    public var body: some View {
        let kolom = ukuranHuruf.isAccessibilitySize || pilihan.count <= 3 ? 1 : padat ? 3 : 2
        VStack(spacing: padat ? 0 : Spasi.s4) {
            Text(jenis.kepalaKonfirmasi).gaya(.label, Warna.teksSecondary).accessibilityAddTraits(.isHeader)
            Text(nominal.map(jenis.teks) ?? "Rp –")
                .gaya(.display, nominal == nil ? Warna.teksTertiary : jenis.warna)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            if jenis != .transfer, !judul.isEmpty {
                Text(judul).gaya(.bodyMedium).lineLimit(padat ? 1 : 2).multilineTextAlignment(.center)
            }
            HStack {
                Text(jenis != .transfer ? "Pilih Pocket" : tujuan ? "Ke" : "Dari").gaya(.bodyMedium, Warna.teksSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // Di daftar padat "Kembali" naik ke baris judul supaya kartu tidak perlu digulir.
                if kembali, padat {
                    tombol(nil, AnyView(Text("Kembali").gaya(.bodyMedium).frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(.rect)))
                        .buttonStyle(.plain)
                        .padding(.vertical, -6) // area ketuk tetap 44 pt, baris judulnya tidak setinggi itu
                }
            }
            .padding(.top, padat ? 0 : Spasi.s4)
            if let catatan {
                Text(catatan).gaya(.label, Warna.teksSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            LazyVGrid(columns: Array(repeating: GridItem(spacing: Spasi.s12), count: kolom), spacing: 0) {
                ForEach(pilihan, id: \.id) { baris($0) }
            }
            if kembali, !padat { tombol(nil, AnyView(Text("Kembali"))).buttonStyle(.kedua) }
        }
        .padding(padat ? Spasi.s8 : Spasi.s12)
        .permukaan(Warna.card, garis: Warna.garisSubtle)
    }

    private func baris(_ item: Pilihan) -> some View {
        let dipilih = item.id == terpilih
        let isi = Text(item.nama).gaya(dipilih ? .bodyMedium : .body).lineLimit(padat || ukuranHuruf.isAccessibilitySize ? 2 : 1)
            .truncationMode(.middle) // nama yang awalannya sama tetap terbedakan dari akhirnya
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, Spasi.s8)
            .background(dipilih ? Warna.subtle : .clear, in: .rect(cornerRadius: Radius.isi))
            .overlay(alignment: .bottom) { Garis() }
            .contentShape(.rect)
        return tombol(item.id, AnyView(isi))
            .buttonStyle(.plain)
            .accessibilityAddTraits(dipilih ? .isSelected : [])
    }
}
