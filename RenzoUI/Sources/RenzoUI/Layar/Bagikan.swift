import RenzoCore
import SwiftData
import SwiftUI

/// "Bagikan": tujuan transfer (opsional), yang akan terlihat, lalu menu Bagikan iOS.
struct Bagikan: View {
    @Environment(\.dismiss) private var tutup
    @Query private var bagian: [BagianSplit]
    let transaksi: Transaksi
    @State private var tujuan = TujuanTransfer.tersimpan()
    @State private var isi = false

    var body: some View { SelamaAda(data: transaksi) { layar } }

    private var layar: some View {
        let split = SplitBill.ringkasan(transaksi, bagian)
        let link = split.flatMap { SplitBill.tautan($0, tujuan: tujuan) }
        let teks = split.map(SplitBill.teksBagikan) ?? ""
        return HalamanIsian("Bagikan", kembali: { tutup() }) {
            JudulBagian("Tujuan transfer (opsional)")
            KartuBaris {
                baris("Bank atau e-wallet", tujuan?.bank, pemisah: true)
                baris("Nomor", tujuan?.nomor, pemisah: true)
                baris("Atas nama", tujuan?.atasNama, pemisah: false)
            }
            JudulBagian("Yang akan terlihat")
            KartuBaris {
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(teks.rpUtuh).gaya(.body)
                    if link != nil {
                        // Isinya panjang dan tidak terbaca; yang ditampilkan alamatnya.
                        Text("renzo.evora-studio.com/s#…").gaya(.body, Warna.info)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Spasi.s12)
                .accessibilityElement(children: .combine)
            }
            Text(
                tujuan == nil
                    ? "Halaman link juga menampilkan tanggal, bagian saya, dan jumlah yang sudah dibayar tiap orang. Semua yang punya link bisa melihatnya, dan link yang sudah dikirim tidak bisa ditarik."
                    : "Halaman link juga menampilkan tanggal, bagian saya, jumlah yang sudah dibayar tiap orang, dan tujuan transfer di atas. Semua yang punya link bisa melihatnya, dan link yang sudah dikirim tidak bisa ditarik."
            )
            .gaya(.label, Warna.teksSecondary)
            if link == nil {
                Banner("", pesan: "Link hanya muat \(SplitBill.orangLinkMaksimum) orang.", nada: .peringatan)
            }
        } aksi: {
            if let link {
                ShareLink(item: "\(teks)\n\(link.absoluteString)") { Text("Bagikan") }.buttonStyle(.utama)
            } else {
                Button("Bagikan") {}.buttonStyle(.utama).disabled(true)
            }
        }
        .lembar(tampil: $isi) {
            LembarTujuan(awal: tujuan) {
                TujuanTransfer.simpan($0)
                tujuan = $0
                isi = false
            }
        }
    }

    private func baris(_ label: String, _ nilai: String?, pemisah: Bool) -> some View {
        Button { isi = true } label: {
            BarisIsian(label, nilai: nilai.flatMap { $0.isEmpty ? nil : $0 } ?? "Isi", pemisah: pemisah)
        }
        .buttonStyle(.baris)
    }
}

private struct LembarTujuan: View {
    let awal: TujuanTransfer?
    /// `nil` bila semuanya dikosongkan.
    let simpan: (TujuanTransfer?) -> Void
    @State private var bank = ""
    @State private var nomor = ""
    @State private var atasNama = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("Tujuan Transfer").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            Input("Bank atau e-wallet", nilai: $bank)
            Input("Nomor", nilai: $nomor).keyboardType(.numbersAndPunctuation)
            Input("Atas nama", nilai: $atasNama)
            Button("Simpan") {
                let isi = [bank, nomor, atasNama].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                simpan(isi.allSatisfy(\.isEmpty) ? nil : TujuanTransfer(bank: isi[0], nomor: isi[1], atasNama: isi[2]))
            }
            .buttonStyle(.utama)
        }
        .preference(
            key: IsianBelumDisimpan.self,
            value: bank != (awal?.bank ?? "") || nomor != (awal?.nomor ?? "") || atasNama != (awal?.atasNama ?? ""))
        .onAppear { (bank, nomor, atasNama) = (awal?.bank ?? "", awal?.nomor ?? "", awal?.atasNama ?? "") }
    }
}
