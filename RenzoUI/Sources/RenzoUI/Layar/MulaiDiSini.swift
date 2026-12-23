import RenzoCore
import SwiftData
import SwiftUI

/// Dua langkah setup di Home. Hilang selamanya lewat "Hilangkan" atau begitu keduanya selesai.
struct MulaiDiSini: View {
    static let kunci = "mulaiDiSiniSelesai"

    @Query private var aplikasi: [AplikasiNotifikasi]
    @AppStorage(MulaiDiSini.kunci) private var selesai = false
    /// Dibaca supaya `StatusSambungan`, yang tidak observable, diperiksa lagi saat app kembali aktif.
    @Environment(\.scenePhase) private var fase
    let adaPocket: Bool
    /// Ada Transaksi dari notifikasi: pemilik lama sudah tersambung walau waktunya belum tercatat.
    let adaNotifikasi: Bool
    let buatPocket: () -> Void
    let sambungkan: () -> Void
    let hilangkan: () -> Void

    private var tersambung: Bool {
        _ = fase
        return adaNotifikasi
            || (AplikasiDidukung.semua + aplikasi.map(\.app)).contains { StatusSambungan.terakhir(app: $0) != nil }
    }

    var body: some View {
        let tersambung = tersambung
        VStack(spacing: 0) {
            Tumpuk {
                Text("Mulai di Sini").gaya(.bodyMedium).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                Button(action: hilangkan) {
                    Text("Hilangkan").gaya(.body, Warna.teksSecondary).frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            baris("Buat Pocket", selesai: adaPocket, aksi: buatPocket)
            Warna.pemisah.frame(height: 1)
            baris("Sambungkan Bank", selesai: tersambung, aksi: sambungkan)
        }
        .padding(.horizontal, Spasi.s12)
        .permukaan(Warna.card, elevasi: .satu)
        .onChange(of: adaPocket && tersambung, initial: true) { if $1 { selesai = true } }
    }

    /// Yang sudah selesai bukan tombol lagi.
    @ViewBuilder private func baris(_ judul: String, selesai: Bool, aksi: @escaping () -> Void) -> some View {
        let isi = HStack(spacing: Spasi.s12) {
            Ubin(ikon: selesai ? "check" : "pocket", ukuran: .baris)
            Tumpuk(jarak: Spasi.s12) {
                Text(judul).gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
                if selesai { Text("Selesai").gaya(.label, Warna.teksSecondary) }
            }
        }
        .padding(.vertical, Spasi.s12)
        .contentShape(.rect)
        if selesai {
            isi.accessibilityElement(children: .combine)
        } else {
            Button(action: aksi) { isi }.buttonStyle(.baris)
        }
    }
}
