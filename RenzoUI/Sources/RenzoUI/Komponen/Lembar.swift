import SwiftUI

/// "Baris Pilih" di Figma: baris pilihan di dalam lembar. Tanpa panah; yang terpilih berlatar abu.
struct BarisLembar<Isi: View>: View {
    var terpilih = false
    var terakhir = false
    let aksi: () -> Void
    @ViewBuilder let isi: Isi

    var body: some View {
        Button { Getar.pilih(); aksi() } label: {
            isi
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spasi.s12)
                .padding(.vertical, Spasi.s8)
                .frame(minHeight: 56)
                .background(terpilih ? Warna.subtle : .clear, in: .rect(cornerRadius: Radius.isi))
                .padding(.vertical, Spasi.s4)
                .overlay(alignment: .bottom) {
                    if !terakhir { Garis() }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.baris)
        .accessibilityAddTraits(terpilih ? .isSelected : [])
    }
}

/// Lembar daftar: judul tetap, daftarnya digulir bila panjang dan terbuka di posisi `sasaran`.
struct LembarDaftar<Isi: View>: View {
    let judul: String
    var sasaran: AnyHashable?
    @ViewBuilder let isi: Isi
    @State private var tinggi: CGFloat = 0

    /// shortcut: batas tetap (lembar ±70% layar 844); hitung dari tinggi layar bila ada layar yang lebih pendek.
    private let batas: CGFloat = 480

    var body: some View {
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text(judul).gaya(.subtitle).accessibilityAddTraits(.isHeader)
            ScrollViewReader { gulir in
                ScrollView {
                    VStack(spacing: 0) { isi }
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { tinggi = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: tinggi == 0 ? batas : min(tinggi, batas))
                .task {
                    if let sasaran { gulir.scrollTo(sasaran, anchor: .center) }
                }
            }
        }
        // Daftar yang digulir tidak boleh berebut geseran dengan tutup-lembar.
        .preference(key: DaftarTergulir.self, value: tinggi > batas)
    }
}

struct DaftarTergulir: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}
