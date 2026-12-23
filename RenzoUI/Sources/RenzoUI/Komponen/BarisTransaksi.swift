import SwiftUI

public struct BarisTransaksi: View {
    let ikon: String
    let judul: String
    let subjudul: String
    let nominal: String
    let warna: Color
    var perluDicek = false
    var pemisah = true
    /// Tetap utuh di ujung subjudul; yang dipotong "…" adalah nama di depannya.
    var jam: String?
    /// Status Bills di bawah nominal.
    var lencana: Lencana?

    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    public init(
        ikon: String, judul: String, subjudul: String, nominal: String, warna: Color,
        perluDicek: Bool = false, pemisah: Bool = true, jam: String? = nil
    ) {
        self.ikon = ikon
        self.judul = judul
        self.subjudul = subjudul
        self.nominal = nominal
        self.warna = warna
        self.perluDicek = perluDicek
        self.pemisah = pemisah
        self.jam = jam
    }

    public var body: some View {
        let bertumpuk = ukuranHuruf.isAccessibilitySize
        let susunan = bertumpuk
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spasi.s4))
            : AnyLayout(HStackLayout(spacing: Spasi.s12))
        HStack(spacing: Spasi.s12) {
            Ubin(ikon: ikon, ukuran: .baris)
            susunan {
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(judul).gaya(.body)
                    // Huruf sangat besar: subjudul turun baris di batas kata, tidak dipotong "…".
                    if let jam, !bertumpuk {
                        HStack(spacing: 0) {
                            Text(subjudul).lineLimit(1)
                            Text(subjudul.isEmpty ? jam : " · \(jam)").fixedSize()
                        }
                        .gaya(.label, Warna.teksSecondary)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(subjudul.isEmpty ? jam : "\(subjudul), \(jam)")
                    } else {
                        Text([subjudul, jam ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .gaya(.label, Warna.teksSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: bertumpuk ? .leading : .trailing, spacing: Spasi.s4) {
                    Text(nominal).gaya(.bodyMedium, warna).nominalUtuh()
                    if perluDicek { Lencana(teks: "Perlu dicek", nada: .peringatan, ikon: "warning16") }
                    lencana
                }
                .fixedSize(horizontal: !bertumpuk, vertical: false)
            }
        }
        .padding(Spasi.s12)
        .overlay(alignment: .bottom) {
            if pemisah { Garis() }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Tanggal dan total satu hari, di atas baris Transaksi hari itu.
public struct HeaderHari: View {
    let hari: String
    let masuk: String?
    let keluar: String?

    public init(hari: String, masuk: String?, keluar: String?) {
        self.hari = hari
        self.masuk = masuk
        self.keluar = keluar
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spasi.s8) {
                teksHari
                Spacer(minLength: 0)
                nominal
            }
            VStack(alignment: .leading, spacing: Spasi.s4) {
                teksHari
                nominal
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spasi.s12)
        .overlay(alignment: .bottom) { Garis() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var teksHari: some View { Text(hari).gaya(.bodyMedium) }

    @ViewBuilder private var nominal: some View {
        if let masuk { Text(masuk).gaya(.body, Warna.pemasukan) }
        if let keluar { Text(keluar).gaya(.body, Warna.pengeluaran) }
    }
}
