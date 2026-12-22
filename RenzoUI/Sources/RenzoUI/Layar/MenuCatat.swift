import SwiftUI

extension View {
    /// Lembar "Catat transaksi" dari tombol +, beserta layar yang dibukanya.
    public func menuCatat(tampil: Binding<Bool>) -> some View {
        modifier(AlurCatat(tampil: tampil))
    }
}

private struct AlurCatat: ViewModifier {
    @Binding var tampil: Bool
    @State private var mauManual = false
    @State private var manual = false
    @State private var pesan: PesanToast?

    func body(content: Content) -> some View {
        content
            // Layar berikutnya baru dibuka setelah lembarnya selesai menutup.
            .sheet(isPresented: $tampil, onDismiss: { (manual, mauManual) = (mauManual, false) }) {
                LembarUbah(isi: menu)
            }
            .fullScreenCover(isPresented: $manual) { CatatManual { pesan = $0 } }
            .toast($pesan)
    }

    private var menu: some View {
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("Catat transaksi").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            baris("edit", "Catat manual", "Isi sendiri nominal dan Kategori") {
                mauManual = true
                tampil = false
            }
            // Dua jalur ini disambungkan di M4.
            baris("camera", "Scan struk", "Foto struk, angka terisi sendiri") {}
            baris("screenshot", "Dari screenshot", "Baca bukti transfer atau bayar") {}
        }
    }

    private func baris(_ ikon: String, _ judul: String, _ isi: String, aksi: @escaping () -> Void) -> some View {
        Button(action: aksi) {
            HStack(spacing: Spasi.s12) {
                Ubin(ikon: ikon, ukuran: .pintasan)
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(judul).gaya(.subtitleMedium)
                    Text(isi).gaya(.label, Warna.teksSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary)
            }
            .padding(Spasi.s12)
            .permukaan(Warna.card, elevasi: .satu)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
