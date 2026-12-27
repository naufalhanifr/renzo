import SwiftUI

/// Kotak ikon abu-abu dengan cahaya di sudut kiri atas.
struct Ubin: View {
    enum Ukuran { case baris, pintasan, kosong }

    let ikon: String
    let ukuran: Ukuran
    var warna = Warna.ikonPrimary

    var body: some View {
        let sisi: CGFloat = switch ukuran {
        case .baris: 36
        case .pintasan: 48
        case .kosong: 64
        }
        let radius = ukuran == .baris ? Radius.isi : Radius.kartu
        Image(ikon: ikon)
            .foregroundStyle(warna)
            .frame(width: sisi, height: sisi)
            .background {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    Ellipse()
                        .fill(.white.opacity(0.8))
                        .frame(width: 28, height: 16)
                        .blur(radius: 4)
                        .offset(x: -6, y: -8)
                    if ukuran == .baris {
                        Ellipse()
                            .fill(Warna.inverse.opacity(0.08))
                            .frame(width: 32, height: 18)
                            .blur(radius: 4)
                            .offset(x: 4, y: 25)
                    }
                }
                .clipShape(.rect(cornerRadius: radius))
            }
            .permukaan(Warna.subtle, radius: radius, elevasi: .duaTerang)
    }
}

/// `Badge` di Figma: teks kecil di dalam pil.
struct Lencana: View {
    let teks: String
    let nada: Nada
    var ikon: String?
    /// Dibaca VoiceOver sebagai ganti `teks` yang disingkat.
    var baca: String?

    var body: some View {
        HStack(spacing: Spasi.s4) {
            if let ikon { Image(ikon: ikon).resizable().frame(width: 16, height: 16) }
            Text(teks).gaya(.label, nada.warna).accessibilityLabel(baca ?? teks)
        }
        .foregroundStyle(nada.warna)
        .padding(.leading, Spasi.s8)
        .padding(.trailing, Spasi.s12)
        .frame(minHeight: 28)
        .background(nada.latar, in: .capsule)
    }
}
