import SwiftUI

/// Kartu berisi baris-baris. Pemisah diatur tiap baris.
public struct KartuBaris<Isi: View>: View {
    let isi: Isi

    public init(@ViewBuilder isi: () -> Isi) { self.isi = isi() }

    public var body: some View {
        VStack(spacing: 0) { isi }.permukaan(Warna.card, elevasi: .satu)
    }
}

/// `Header Layar` tipe Halaman: tombol kembali, judul, dan paling banyak dua ikon.
public struct HeaderHalaman<Kanan: View>: View {
    let judul: String
    let kembali: () -> Void
    let kanan: Kanan

    public init(_ judul: String, kembali: @escaping () -> Void, @ViewBuilder kanan: () -> Kanan = { EmptyView() }) {
        self.judul = judul
        self.kembali = kembali
        self.kanan = kanan()
    }

    public var body: some View {
        HStack(spacing: Spasi.s8) {
            TombolIkon(ikon: "back", label: "Kembali", aksi: kembali)
            Text(judul)
                .gaya(.title)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) { kanan }.frame(minWidth: 44, alignment: .trailing)
        }
        .padding(.horizontal, Spasi.s12)
        .padding(.vertical, Spasi.s8)
        .frame(minHeight: 60)
        // Layar turunan memakai header ini, bukan bar bawaan.
        .toolbarVisibility(.hidden, for: .navigationBar)
        .background { GeserKembali() }
    }
}

/// `Judul Section` di luar kartu, dengan keterangan di kanan bila ada.
public struct JudulBagian: View {
    let judul: String
    var keterangan: String?

    public init(_ judul: String, keterangan: String? = nil) {
        self.judul = judul
        self.keterangan = keterangan
    }

    public var body: some View {
        Tumpuk {
            Text(judul).gaya(.bodyMedium, Warna.teksSecondary).kataUtuh(judul)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let keterangan {
                Text(keterangan).gaya(.bodyMedium, Warna.teksSecondary).nominalUtuh().angkaBergerak(keterangan)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// `Checkbox dan Radio` tipe Checkbox, dengan keterangan opsional di kanan.
public struct BarisCentang: View {
    let judul: String
    let terpilih: Bool
    var keterangan: String?
    let ketuk: () -> Void
    @Environment(\.isEnabled) private var aktif

    public init(_ judul: String, terpilih: Bool, keterangan: String? = nil, ketuk: @escaping () -> Void) {
        self.judul = judul
        self.terpilih = terpilih
        self.keterangan = keterangan
        self.ketuk = ketuk
    }

    public var body: some View {
        Button(action: ketuk) {
            HStack(spacing: Spasi.s12) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(terpilih ? Warna.aksi : Warna.card)
                    .strokeBorder(terpilih ? Warna.aksi : aktif ? Warna.garisStrong : Warna.garisSubtle, lineWidth: 2)
                    .overlay {
                        if terpilih {
                            Image(ikon: "check").foregroundStyle(Warna.teksOnPrimary).transition(.muncul(dari: 0.5))
                        }
                    }
                    .animation(Gerak.pudar, value: terpilih)
                    .frame(width: 24, height: 24)
                Tumpuk(jarak: Spasi.s12) {
                    Text(judul)
                        .gaya(.body, aktif ? Warna.teksPrimary : Warna.teksDisabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let keterangan { Text(keterangan).gaya(.body, Warna.teksSecondary).nominalUtuh() }
                }
            }
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.baris)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(terpilih ? [.isButton, .isSelected] : .isButton)
    }
}

/// `Titik Langkah`: posisi di antara empat langkah pembukaan.
struct TitikLangkah: View {
    let aktif: Int

    var body: some View {
        HStack(spacing: Spasi.s8) {
            ForEach(1...4, id: \.self) { nomor in
                Capsule()
                    .fill(nomor == aktif ? Warna.aksi : Warna.garisStrong)
                    .frame(width: nomor == aktif ? 24 : 8, height: 8)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Langkah \(aktif) dari 4")
    }
}

/// `Checkbox dan Radio` tipe Radio.
public struct BarisRadio: View {
    let judul: String
    let terpilih: Bool
    let ketuk: () -> Void

    public init(_ judul: String, terpilih: Bool, ketuk: @escaping () -> Void) {
        self.judul = judul
        self.terpilih = terpilih
        self.ketuk = ketuk
    }

    public var body: some View {
        Button(action: ketuk) {
            HStack(spacing: Spasi.s12) {
                Circle()
                    .strokeBorder(terpilih ? Warna.aksi : Warna.garisStrong, lineWidth: 2)
                    .overlay {
                        if terpilih { Circle().fill(Warna.aksi).frame(width: 12, height: 12).transition(.muncul(dari: 0.5)) }
                    }
                    .animation(Gerak.pudar, value: terpilih)
                    .frame(width: 24, height: 24)
                Text(judul).gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.baris)
        .accessibilityAddTraits(terpilih ? .isSelected : [])
    }
}
