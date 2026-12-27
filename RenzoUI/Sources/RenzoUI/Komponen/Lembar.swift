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
    /// shortcut: batas tetap (lembar ±70% layar 844); hitung dari tinggi layar bila ada layar yang lebih pendek.
    var batas: CGFloat = 480
    /// Judul panjang di huruf sangat besar menghabiskan lembar bila diam; digulir bersama daftarnya.
    var judulIkutGulir = false
    @ViewBuilder let isi: Isi
    @State private var tinggi: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Spasi.s12) {
            if !judulIkutGulir { kepala }
            ScrollViewReader { gulir in
                ScrollView {
                    VStack(spacing: 0) {
                        if judulIkutGulir {
                            kepala.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, Spasi.s12)
                        }
                        isi
                    }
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

    private var kepala: some View { Text(judul).gaya(.subtitle).accessibilityAddTraits(.isHeader) }
}

struct DaftarTergulir: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// Lembar berisian: tombolnya selalu utuh di atas keyboard, isian di atasnya yang mengalah dan digulir.
/// Di huruf sangat besar tombolnya ikut digulir, supaya kolom yang diketik tetap terlihat.
struct LembarIsian<Isi: View, Aksi: View>: View {
    @ViewBuilder let isi: Isi
    @ViewBuilder let aksi: Aksi
    @Environment(\.tinggiLayarLembar) private var tinggiLayar
    @Environment(\.dynamicTypeSize) private var ukuranHuruf
    @State private var tinggi: CGFloat = 0
    @State private var tinggiAksi: CGFloat = 0
    @State private var fokus: String?

    var body: some View {
        let besar = ukuranHuruf.isAccessibilitySize
        // 56: celah di atas lembar 16, garis atas 24, tepi bawah 16.
        let batas = max(0, tinggiLayar - 56 - (besar ? 0 : tinggiAksi + Spasi.s12))
        VStack(spacing: Spasi.s12) {
            ScrollViewReader { gulir in
                ScrollView {
                    VStack(alignment: .leading, spacing: Spasi.s12) {
                        isi
                        if besar { aksi }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { tinggi = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: tinggi == 0 ? nil : min(tinggi, batas))
                // Juga saat keyboard muncul dan ruangnya menyempit.
                .task(id: "\(fokus ?? "") \(batas)") {
                    try? await Task.sleep(for: .milliseconds(300))
                    if let fokus, !Task.isCancelled { withAnimation { gulir.scrollTo(IsianFokus.Id(label: fokus)) } }
                }
            }
            if !besar {
                aksi.onGeometryChange(for: CGFloat.self, of: \.size.height) { tinggiAksi = $0 }
            }
        }
        .onPreferenceChange(IsianFokus.self) { fokus = $0 }
        .preference(key: DaftarTergulir.self, value: tinggi > batas)
        .preference(key: LembarPenuh.self, value: true)
    }
}
