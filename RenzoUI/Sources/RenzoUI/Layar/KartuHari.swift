import RenzoCore
import SwiftUI

/// Kartu satu hari di riwayat. `buka`: baris Perlu dicek diketuk.
struct KartuHari: View {
    let hari: RiwayatHari
    var buka: (PerluDicek) -> Void = { _ in }
    let lihat: (Transaksi) -> Void
    @Environment(\.accessibilityReduceMotion) private var diam

    var body: some View {
        VStack(spacing: 0) {
            HeaderHari(
                hari: Tanggal.hari(hari.id),
                masuk: hari.masuk == 0 ? nil : JenisTransaksi.pemasukan.teks(hari.masuk),
                keluar: hari.keluar == 0 ? nil : JenisTransaksi.pengeluaran.teks(hari.keluar))
            ForEach(hari.baris) { item in
                let terakhir = item.id == hari.baris.last?.id
                switch item {
                case .transaksi(let t):
                    Button { lihat(t) } label: { BarisTransaksi(t, pemisah: !terakhir).contentShape(.rect) }
                        .buttonStyle(.baris)
                        .transition(.opacity.animation(Gerak.pudar))
                case .perluDicek(let p):
                    Button { buka(p) } label: { BarisTransaksi(p, pemisah: !terakhir) }.buttonStyle(.baris)
                        .transition(.opacity.animation(Gerak.pudar))
                }
            }
        }
        .permukaan(Warna.card, elevasi: .satu)
        // Sisa baris menutup celah; Reduce Motion: langsung.
        .animation(diam ? nil : Gerak.pindah, value: hari.baris.map(\.id))
    }
}
