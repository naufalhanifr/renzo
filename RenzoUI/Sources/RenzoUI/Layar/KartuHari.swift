import RenzoCore
import SwiftUI

/// Kartu satu hari di riwayat. `buka`: baris Perlu dicek diketuk.
struct KartuHari: View {
    let hari: RiwayatHari
    var buka: (PerluDicek) -> Void = { _ in }
    let lihat: (Transaksi) -> Void
    @Environment(\.lencanaSplit) private var lencanaSplit
    var body: some View {
        VStack(spacing: 0) {
            HeaderHari(
                hari: Tanggal.hari(hari.id),
                masuk: hari.masuk == 0 ? nil : JenisTransaksi.pemasukan.teks(hari.masuk),
                keluar: hari.keluar == 0 ? nil : JenisTransaksi.pengeluaran.teks(hari.keluar))
            ForEach(hari.baris) { item in
                let terakhir = item.id == hari.baris.last?.id
                switch item {
                case .transaksi(let t) where !t.terhapus:
                    Button { lihat(t) } label: { baris(t, pemisah: !terakhir).contentShape(.rect) }
                        .buttonStyle(.baris)
                case .perluDicek(let p) where !p.terhapus:
                    Button { buka(p) } label: { BarisTransaksi(p, pemisah: !terakhir) }.buttonStyle(.baris)
                case .transaksi, .perluDicek:
                    EmptyView()
                }
            }
        }
        .permukaan(Warna.card, elevasi: .satu)
    }

    private func baris(_ t: Transaksi, pemisah: Bool) -> BarisTransaksi {
        var baris = BarisTransaksi(t, pemisah: pemisah)
        baris.lencana = lencanaSplit[t.id].map { Lencana(teks: $0.teks, nada: .peringatan, baca: $0.baca) }
        return baris
    }
}

extension EnvironmentValues {
    /// Id Transaksi ke "1/3 bayar" beserta bacaan VoiceOver-nya, diisi Home.
    @Entry var lencanaSplit: [UUID: (teks: String, baca: String)] = [:]
}
