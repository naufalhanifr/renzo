import RenzoCore
import SwiftUI

/// `Keypad` angka untuk nominal.
public struct Keypad: View {
    @Binding var nilai: Int?

    public init(nilai: Binding<Int?>) { _nilai = nilai }

    public var body: some View {
        VStack(spacing: Spasi.s8) {
            ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["000", "0", ""]], id: \.self) { baris in
                HStack(spacing: Spasi.s8) {
                    ForEach(baris, id: \.self) { tombol($0) }
                }
            }
        }
        .padding(.vertical, Spasi.s8)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func tombol(_ angka: String) -> some View {
        Button { tekan(angka) } label: {
            Group {
                if angka.isEmpty { Image(ikon: "close") } else { Text(angka).gaya(.title) }
            }
            .foregroundStyle(Warna.ikonPrimary)
            .frame(maxWidth: .infinity, minHeight: 48)
            .permukaan(Warna.card, elevasi: .satu)
            .contentShape(.rect)
        }
        .buttonStyle(.kartu)
        .accessibilityLabel(angka.isEmpty ? "Hapus angka" : angka)
    }

    private func tekan(_ angka: String) {
        // Keypad yang tertutup sebagian oleh keyboard tidak boleh mengubah nominal.
        if PenutupKeyboard.bersama.telanKetukan() { return }
        let lama = nilai ?? 0
        if angka.isEmpty {
            nilai = lama < 10 ? nil : lama / 10
        } else {
            let teks = (lama == 0 ? "" : String(lama)) + angka
            // Batas 12 angka supaya tidak meluap.
            if teks.count <= 12 { nilai = Int(teks) }
        }
    }
}

/// Nominal besar di atas keypad.
public struct NominalBesar: View {
    let label: String
    let nilai: Int?
    var galat: String?

    public init(_ label: String = "Nominal", nilai: Int?, galat: String? = nil) {
        self.label = label
        self.nilai = nilai
        self.galat = galat
    }

    public var body: some View {
        VStack(spacing: Spasi.s2) {
            Text(label).gaya(.label, galat == nil ? Warna.teksSecondary : Warna.bahaya)
            Text(Rupiah.teks(nilai ?? 0))
                .gaya(.display, galat == nil ? Warna.teksPrimary : Warna.bahaya)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            if let galat {
                Text(galat).gaya(.label, Warna.bahaya).multilineTextAlignment(.center)
                    .transition(.opacity.animation(Gerak.pudar))
            }
        }
        // Di luar gulir (huruf sangat besar) angka mengecil dan galat terpotong sebaris tanpa fixedSize.
        .fixedSize(horizontal: false, vertical: true)
        .geserGalat(galat)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
