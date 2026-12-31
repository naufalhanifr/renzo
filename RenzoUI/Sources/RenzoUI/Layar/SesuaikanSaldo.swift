import RenzoCore
import SwiftData
import SwiftUI

/// Menyamakan saldo di Renzo dengan saldo sebenarnya.
struct SesuaikanSaldo: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @State private var pocket: Pocket
    @State private var sebenarnya: Int?
    @State private var pilih = false
    @State private var galat: String?
    @State private var pesan: PesanToast?
    let tersimpan: (PesanToast) -> Void

    init(_ pocket: Pocket, tersimpan: @escaping (PesanToast) -> Void) {
        _pocket = State(initialValue: pocket)
        self.tersimpan = tersimpan
    }

    var body: some View {
        let saldo = Hitung.saldo(pocket)
        let selisih = sebenarnya.map { $0 - saldo }
        VStack(spacing: 0) {
            HeaderHalaman("Sesuaikan Saldo", kembali: { tutup() }) { EmptyView() }
            ScrollView {
                VStack(spacing: Spasi.s12) {
                    NominalBesar("Saldo Sebenarnya", nilai: sebenarnya, galat: galat)
                    KartuBaris {
                        Button { pilih = true } label: { BarisIsian("Pocket", nilai: pocket.nama, pemisah: true) }
                            .buttonStyle(.baris)
                        BarisIsian("Saldo di Renzo", nilai: Rupiah.teks(saldo), pemisah: true, panah: false)
                        BarisIsian(
                            "Penyesuaian", nilai: selisih.map { ($0 > 0 ? "+" : "") + Rupiah.teks($0) } ?? "–",
                            panah: false)
                    }
                }
                .padding(.horizontal, Spasi.s16)
                .padding(.vertical, Spasi.s12)
            }
            .scrollBounceBehavior(.basedOnSize)
            Keypad(nilai: $sebenarnya)
                .padding(.horizontal, Spasi.s16)
                .padding(.bottom, Spasi.s12)
            AreaBawah { Button("Simpan", action: simpan).buttonStyle(.utama).tunggu(sebenarnya == nil ? "Isi Nominal dulu." : nil) }
        }
        .sampaiDasar()
        .background(Warna.page)
        .onChange(of: sebenarnya) { galat = nil }
        .onChange(of: galat) { if galat != nil { Getar.galat() } }
        .bottomSheet(tampil: $pilih) {
            LembarPocket(terpilih: pocket) {
                pocket = $0
                pilih = false
            }
        }
        .toast($pesan)
    }

    private func simpan() {
        guard let sebenarnya else {
            galat = "Isi nominal dulu."
            return
        }
        do {
            // Tanpa selisih tidak ada yang dicatat.
            if try KelolaPocket.sesuaikanSaldo(pocket, menjadi: sebenarnya, context) != nil {
                tersimpan(PesanToast("Saldo disesuaikan"))
            }
            tutup()
        } catch GalatCatat.pocketKosong {
            pesan = PesanToast("Pilih Pocket dulu.", nada: .bahaya)
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}
