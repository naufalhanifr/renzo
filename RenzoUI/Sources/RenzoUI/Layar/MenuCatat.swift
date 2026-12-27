import PhotosUI
import RenzoCore
import SwiftUI

extension View {
    /// Lembar "Catat transaksi" dari tombol +, beserta layar yang dibukanya.
    public func menuCatat(tampil: Binding<Bool>, kartu: Binding<PerluDicek?>) -> some View {
        modifier(AlurCatat(tampil: tampil, kartu: kartu))
    }
}

private struct AlurCatat: ViewModifier {
    private enum Pilihan { case manual, struk, screenshot }

    @Binding var tampil: Bool
    @Binding var kartu: PerluDicek?
    @State private var mau: Pilihan?
    @State private var manual: Manual?
    @State private var baca: Baca?
    @State private var galeri = false
    @State private var item: PhotosPickerItem?
    @State private var hasil: HasilGambar?
    @State private var pesan: PesanToast?

    private struct Manual: Identifiable, Hashable {
        let id = UUID()
        var isi: IsiManual?

        static func == (a: Self, b: Self) -> Bool { a.id == b.id }
        func hash(into h: inout Hasher) { h.combine(id) }
    }

    private struct Baca: Identifiable, Hashable {
        let id = UUID()
        let sumber: Sumber
        var item: PhotosPickerItem?

        static func == (a: Self, b: Self) -> Bool { a.id == b.id }
        func hash(into h: inout Hasher) { h.combine(id) }
    }

    func body(content: Content) -> some View {
        content
            // Layar berikutnya baru dibuka setelah lembarnya selesai menutup.
            .lembar(tampil: $tampil, selesai: lanjut) { menu }
            .navigationDestination(item: $manual) { m in CatatManual(isi: m.isi) { pesan = $0 } }
            .photosPicker(isPresented: $galeri, selection: $item, matching: .images)
            .onChange(of: item) {
                guard let item else { return }
                baca = Baca(sumber: .screenshot, item: item)
                self.item = nil
            }
            .navigationDestination(item: $baca) { b in
                BacaGambar(b.sumber, item: b.item) { hasil = $0 }
                    .onDisappear(perform: terima)
            }
            .toast($pesan)
    }

    private func lanjut() {
        switch mau {
        case .manual: manual = Manual()
        case .struk: baca = Baca(sumber: .struk)
        case .screenshot: galeri = true
        case nil: break
        }
        mau = nil
    }

    private func terima() {
        switch hasil {
        case .kartu(let p): kartu = p
        case .manual(let isi): manual = Manual(isi: isi)
        case .sudahTercatat: pesan = PesanToast("Transaksi ini sudah tercatat.", nada: .info)
        case nil: break
        }
        hasil = nil
    }

    private var menu: some View {
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("Catat Transaksi").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            BarisMenu("edit", "Catat Manual", "Isi sendiri nominal dan Kategori") {
                mau = .manual
                tampil = false
            }
            BarisMenu("camera", "Scan Struk", "Foto struk, angka terisi sendiri") {
                mau = .struk
                tampil = false
            }
            BarisMenu("screenshot", "Dari Screenshot", "Baca bukti transfer atau bayar") {
                mau = .screenshot
                tampil = false
            }
        }
    }
}

/// Baris pilihan bergambar di lembar. `terpilih`: centang menggantikan panah.
struct BarisMenu: View {
    let ikon: String
    let judul: String
    let isi: String
    var terpilih = false
    let aksi: () -> Void

    init(_ ikon: String, _ judul: String, _ isi: String, terpilih: Bool = false, aksi: @escaping () -> Void) {
        (self.ikon, self.judul, self.isi, self.terpilih, self.aksi) = (ikon, judul, isi, terpilih, aksi)
    }

    var body: some View {
        Button(action: aksi) {
            HStack(spacing: Spasi.s12) {
                Ubin(ikon: ikon, ukuran: .pintasan)
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(judul).gaya(.bodyMedium)
                    Text(isi).gaya(.label, Warna.teksSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(ikon: terpilih ? "check" : "chevronRight")
                    .foregroundStyle(terpilih ? Warna.ikonPrimary : Warna.ikonSecondary)
            }
            .padding(Spasi.s12)
            .permukaan(Warna.card, elevasi: .satu)
            .contentShape(.rect)
        }
        .buttonStyle(.kartu)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(terpilih ? .isSelected : [])
    }
}
