import SwiftUI

/// Ikon Kategori per kelompok, dari `daftar-ikon.json`. Gambarnya dari Lucide (LICENSE-Lucide.txt di bundle).
struct KelompokIkon: Decodable {
    struct Ikon: Decodable {
        let nama: String
        let aset: String
    }
    let kelompok: String
    let isi: [Ikon]

    static let semua: [KelompokIkon] = Bundle.module.url(forResource: "daftar-ikon", withExtension: "json")
        .flatMap { try? JSONDecoder().decode([KelompokIkon].self, from: Data(contentsOf: $0)) } ?? []
}

/// "Pilih Ikon": terbuka di ikon terpilih, memilih langsung kembali.
struct PilihIkon: View {
    @Binding var terpilih: String
    @Environment(\.dismiss) private var tutup
    @State private var cari = ""

    var body: some View {
        let kata = cari.trimmingCharacters(in: .whitespaces)
        let hasil = KelompokIkon.semua.compactMap { k in
            let isi = k.isi.filter { kata.isEmpty || $0.nama.localizedStandardContains(kata) }
            return isi.isEmpty ? nil : KelompokIkon(kelompok: k.kelompok, isi: isi)
        }
        ScrollViewReader { gulir in
            HalamanIsian("Pilih Ikon", kembali: { tutup() }) {
                Input("Cari Ikon", contoh: "Nama ikon", nilai: $cari)
                if hasil.isEmpty {
                    EmptyState(ikon: "search32", judul: "Ikon Tidak Ditemukan", isi: "Coba kata lain.")
                } else {
                    // 6 kolom pada layar 390: 6 × 48 + 5 × 14.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 14)], spacing: Spasi.s12) {
                        ForEach(hasil, id: \.kelompok) { k in
                            Section {
                                ForEach(k.isi, id: \.aset, content: ubin)
                            } header: {
                                JudulBagian(k.kelompok)
                            }
                        }
                    }
                }
            }
            .task { gulir.scrollTo(terpilih, anchor: .center) }
        }
    }

    private func ubin(_ ikon: KelompokIkon.Ikon) -> some View {
        let dipilih = terpilih == ikon.aset
        return Button {
            Getar.pilih()
            terpilih = ikon.aset
            tutup()
        } label: {
            BulatIkon(aset: ikon.aset, dipilih: dipilih, sisi: 48)
        }
        .buttonStyle(.baris)
        .accessibilityLabel(ikon.nama)
        .accessibilityAddTraits(dipilih ? .isSelected : [])
        .id(ikon.aset)
    }
}

/// Ikon di dalam lingkaran; yang terpilih hitam.
struct BulatIkon: View {
    let aset: String
    let dipilih: Bool
    let sisi: CGFloat

    var body: some View {
        Image(ikon: aset)
            .foregroundStyle(dipilih ? Warna.teksOnPrimary : Warna.ikonPrimary)
            .frame(width: sisi, height: sisi)
            .background(dipilih ? Warna.aksi : Warna.card, in: .circle)
    }
}
