import SwiftUI

/// Tipe Beranda bila `sub` diisi, tipe Tab bila tidak.
public struct HeaderLayar<Kanan: View>: View {
    let sub: String?
    let judul: String
    let ketukJudul: (() -> Void)?
    let kanan: Kanan

    public init(
        sub: String? = nil, judul: String, ketukJudul: (() -> Void)? = nil,
        @ViewBuilder kanan: () -> Kanan = { EmptyView() }
    ) {
        self.sub = sub
        self.judul = judul
        self.ketukJudul = ketukJudul
        self.kanan = kanan()
    }

    public var body: some View {
        HStack(spacing: Spasi.s12) {
            if let ketukJudul {
                Button(action: ketukJudul) { teks.contentShape(.rect) }.buttonStyle(.baris)
            } else {
                teks.accessibilityAddTraits(.isHeader)
            }
            HStack(spacing: 0) { kanan }
        }
        .padding(.vertical, Spasi.s8)
        .padding(.leading, Spasi.s16)
        .padding(.trailing, Spasi.s12)
        .frame(minHeight: 60)
    }

    private var teks: some View {
        VStack(alignment: .leading, spacing: Spasi.s2) {
            if let sub { Text(sub).gaya(.label, Warna.teksSecondary) }
            HStack(spacing: Spasi.s4) {
                Text(judul).gaya(.title).lineLimit(1).minimumScaleFactor(0.5)
                if ketukJudul != nil { Image(ikon: "chevronDown").foregroundStyle(Warna.ikonPrimary) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
