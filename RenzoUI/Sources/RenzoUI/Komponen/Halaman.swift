import SwiftUI

/// Kerangka layar turunan: header dengan tombol kembali, isi yang bisa digulir, dan tombol di bawah.
struct HalamanIsian<Isi: View, Kanan: View, Aksi: View, Atas: View>: View {
    let judul: String
    let kembali: () -> Void
    let isi: Isi
    let kanan: Kanan
    let aksi: Aksi
    /// Di bawah header, tidak ikut digulir.
    let atas: Atas

    init(
        _ judul: String, kembali: @escaping () -> Void,
        @ViewBuilder isi: () -> Isi,
        @ViewBuilder kanan: () -> Kanan = { EmptyView() },
        @ViewBuilder aksi: () -> Aksi = { EmptyView() },
        @ViewBuilder atas: () -> Atas = { EmptyView() }
    ) {
        self.atas = atas()
        self.judul = judul
        self.kembali = kembali
        self.isi = isi()
        self.kanan = kanan()
        self.aksi = aksi()
    }

    var body: some View {
        VStack(spacing: 0) {
            HeaderHalaman(judul, kembali: kembali) { kanan }
            atas
            ScrollView {
                VStack(spacing: Spasi.s12) { isi }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, Spasi.s16)
                    .padding(.top, Spasi.s12)
                    .padding(.bottom, Spasi.s24)
            }
            .scrollDismissesKeyboard(.interactively)
            .ikutKetikan()
            AreaBawah { aksi }
        }
        .sampaiDasar()
        .background(Warna.page)
    }
}
