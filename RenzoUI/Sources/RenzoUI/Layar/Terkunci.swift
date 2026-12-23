import SwiftUI

/// "Terkunci" dan "Face ID gagal".
public struct Terkunci: View {
    let gagal: Bool
    /// `true`: passcode iPhone boleh dipakai.
    let buka: (Bool) -> Void

    public init(gagal: Bool, buka: @escaping (Bool) -> Void) {
        self.gagal = gagal
        self.buka = buka
    }

    public var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            EmptyState(
                ikon: "faceid32", judul: "Renzo terkunci",
                isi: gagal
                    ? "Face ID belum berhasil. Kamu bisa mencoba lagi."
                    : "Buka dengan Face ID untuk melihat uangmu.")
            Spacer(minLength: 0)
            AreaBawah(luber: Spasi.s16) {
                if gagal {
                    Button("Pakai passcode iPhone") { buka(true) }.buttonStyle(.ketiga)
                    Button("Coba lagi") { buka(false) }.buttonStyle(.utama)
                } else {
                    Button("Buka dengan Face ID") { buka(false) }.buttonStyle(.utama)
                }
            }
        }
        .padding(.horizontal, Spasi.s16)
        .padding(.top, Spasi.s12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sampaiDasar()
        .background(Warna.page)
    }
}
