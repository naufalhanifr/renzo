import SwiftUI

/// `Dialog` Normal, atau dengan ikon bahaya. Hanya ditutup lewat tombolnya.
public struct Dialog<Aksi: View>: View {
    let judul: String
    let isi: String
    let aksi: Aksi
    var bahaya = false

    /// `aksi`: paling banyak dua tombol, tombol utama di kanan.
    public init(_ judul: String, isi: String, bahaya: Bool = false, @ViewBuilder aksi: () -> Aksi) {
        self.bahaya = bahaya
        self.judul = judul
        self.isi = isi
        self.aksi = aksi()
    }

    public var body: some View {
        VStack(spacing: Spasi.s12) {
            if bahaya {
                Image(ikon: "danger")
                    .foregroundStyle(Warna.bahaya)
                    .frame(width: 48, height: 48)
                    .background(Warna.latarBahaya, in: .circle)
                    .accessibilityHidden(true)
            }
            VStack(spacing: Spasi.s8) {
                Text(judul).gaya(.subtitle).accessibilityAddTraits(.isHeader)
                Text(isi).gaya(.body, Warna.teksSecondary)
            }
            .multilineTextAlignment(.center)
            BarisTombol { aksi }
        }
        .padding(Spasi.s16)
        .frame(maxWidth: 320)
        .permukaan(Warna.card, radius: Radius.lembar, elevasi: .tiga)
    }
}

extension View {
    /// Menaruh Dialog atau Kartu Konfirmasi di atas layar dengan latar gelap yang tidak bisa diketuk.
    public func lapisan<Isi: View>(
        _ tampil: Bool, letak: Alignment = .center, @ViewBuilder isi: () -> Isi
    ) -> some View {
        accessibilityHidden(tampil).overlay {
            ZStack(alignment: letak) {
                if tampil {
                    Warna.tirai.ignoresSafeArea().accessibilityHidden(true).transition(.opacity)
                        .onAppear { PenjagaGeser.bersama.tertutup += 1 }
                        .onDisappear { PenjagaGeser.bersama.tertutup -= 1 }
                    isi().padding(.horizontal, Spasi.s16).transition(.muncul(dari: 0.97))
                }
            }
            .accessibilityAddTraits(tampil ? .isModal : [])
            .animation(Gerak.pudar, value: tampil)
        }
    }

    /// Lembar bawah setinggi isinya, dengan garis di tengah atas. Digeser atau diketuk di luar untuk menutup.
    public func bottomSheet<Isi: View>(tampil: Binding<Bool>, @ViewBuilder isi: @escaping () -> Isi) -> some View {
        sheet(isPresented: tampil) { LembarUbah(isi: isi()) }
    }
}

/// Lembar bawah setinggi isinya.
struct LembarUbah<Isi: View>: View {
    let isi: Isi
    @State private var tinggi: CGFloat = 0

    var body: some View {
        ScrollView {
            isi
                .padding([.horizontal, .bottom], Spasi.s16)
                .padding(.top, Spasi.s24)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { tinggi = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .top) {
            Capsule().fill(Warna.garisStrong).frame(width: 40, height: 4).padding(.top, Spasi.s8)
                .accessibilityHidden(true)
        }
        .presentationDetents([.height(max(tinggi, 1))])
        .background(TinggiLembar(tinggi: tinggi))
        .presentationCornerRadius(Radius.lembar)
        .presentationBackground(Warna.card)
    }
}

/// Di atas dua layar penuh, SwiftUI tidak meneruskan tinggi baru ke lembar, jadi dipasang lewat UIKit juga.
private struct TinggiLembar: UIViewControllerRepresentable {
    let tinggi: CGFloat

    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ layar: UIViewController, context: Context) {
        guard tinggi > 0 else { return }
        Task {
            guard let lembar = layar.sheetPresentationController else { return }
            lembar.animateChanges { lembar.detents = [.custom { _ in tinggi }] }
        }
    }
}
