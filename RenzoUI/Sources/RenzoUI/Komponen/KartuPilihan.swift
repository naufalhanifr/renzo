import SwiftUI

/// Pilihan Kategori atau Pocket di dalam snippet, yang tidak punya lembar dan gulir.
///
/// `tombol` membungkus label dengan `Button(intent:)`; `id` bernilai `nil` untuk "Kembali".
public struct KartuPilihan<Tombol: View>: View {
    public typealias Pilihan = (id: UUID, nama: String, ikon: String?)

    let judul: String
    let pilihan: [Pilihan]
    let terpilih: UUID?
    /// Satu baris keterangan, misalnya bila daftarnya dibatasi.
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
                Text(catatan).gaya(.label, Warna.teksSecondary).lineLimit(1).minimumScaleFactor(0.7)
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
