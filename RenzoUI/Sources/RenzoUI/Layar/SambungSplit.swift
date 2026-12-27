import RenzoCore
import SwiftData
import SwiftUI

/// "Sambungkan": satu Pemasukan jadi pembayaran satu orang atau lebih.
struct SambungSplit: View {
    @Environment(\.dismiss) private var tutup
    @Environment(\.modelContext) private var context
    @Query private var transaksi: [Transaksi]
    @Query private var bagian: [BagianSplit]
    let pemasukan: Transaksi
    let tersimpan: @MainActor (PesanToast?) -> Void
    @State private var dipilih: Set<UUID> = []
    @State private var pesan: PesanToast?
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    private struct Calon: Identifiable {
        let split: Transaksi
        let orang: OrangSplit
        var id: UUID { orang.id }
    }

    /// Urutannya sama dengan `rencanaSambungan`: split terlama dulu.
    private var calon: [Calon] {
        SplitBill.daftar(transaksi, bagian)
            .sorted {
                ($0.transaksi.tanggal, $0.transaksi.dibuat, $0.transaksi.id.uuidString)
                    < ($1.transaksi.tanggal, $1.transaksi.dibuat, $1.transaksi.id.uuidString)
            }
            .flatMap { s in s.orang.filter { $0.sisa > 0 }.map { Calon(split: s.transaksi, orang: $0) } }
    }

    private func rencana(_ orang: Set<UUID>) -> [SplitBill.Potong] {
        (try? SplitBill.rencanaSambungan(pemasukan.nominal, orang: Array(orang), context)) ?? []
    }

    var body: some View { SelamaAda(data: pemasukan) { layar } }

    private var layar: some View {
        let semua = calon
        let potong = rencana(dipilih)
        let lebih = potong.reduce(0) { jumlah, p in
            jumlah + max(0, p.nominal - (semua.first { $0.id == p.bagian }?.orang.sisa ?? 0))
        }
        return HalamanIsian("Sambungkan", kembali: { tutup() }) {
            KartuBaris {
                Tumpuk(jarak: Spasi.s12) {
                    VStack(alignment: .leading, spacing: Spasi.s2) {
                        Text(pemasukan.judul).gaya(.bodyMedium)
                        Text([Tanggal.tanpaHari(pemasukan.tanggal), pemasukan.pocket?.nama].compactMap { $0 }.joined(separator: " · "))
                            .gaya(.label, Warna.teksSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(pemasukan.jenis.teks(pemasukan.nominal)).gaya(.subtitle, pemasukan.jenis.warna).nominalUtuh()
                }
                .padding(Spasi.s12)
                .accessibilityElement(children: .combine)
            }
            JudulBagian("Belum lunas, terlama di atas")
            KartuBaris {
                ForEach(semua) { c in
                    let terpilih = dipilih.contains(c.id)
                    // Yang tidak akan kebagian sama sekali tidak bisa dipilih.
                    let bisa = terpilih || rencana(dipilih.union([c.id])).count == dipilih.count + 1
                    baris(c, terpilih: terpilih, bisa: bisa, pemisah: c.id != semua.last?.id)
                }
            }
            if !potong.isEmpty {
                JudulBagian("Pembagian")
                KartuBaris {
                    ForEach(potong, id: \.bagian) { p in
                        if let c = semua.first(where: { $0.id == p.bagian }) {
                            hasil(c, p.nominal, pemisah: p.bagian != potong.last?.bagian)
                        }
                    }
                }
            }
            if lebih > 0, let pocket = pemasukan.pocket {
                Text("Kelebihan \(Rupiah.teks(lebih)) masuk Saldo \(pocket.nama), tidak mengurangi pengeluaran.".rpUtuh)
                    .gaya(.body, Warna.teksSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } aksi: {
            Button("Simpan", action: simpan).buttonStyle(.utama).tunggu(potong.isEmpty ? "Pilih orang dulu." : nil)
        }
        .toast($pesan)
    }

    private func baris(_ c: Calon, terpilih: Bool, bisa: Bool, pemisah: Bool) -> some View {
        Button {
            Getar.pilih()
            dipilih.formSymmetricDifference([c.id])
        } label: {
            HStack(spacing: Spasi.s12) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(terpilih ? Warna.aksi : Warna.card)
                    .strokeBorder(terpilih ? Warna.aksi : Warna.garisStrong, lineWidth: 2)
                    .overlay { if terpilih { Image(ikon: "check").foregroundStyle(Warna.teksOnPrimary) } }
                    .frame(width: 24, height: 24)
                Tumpuk(jarak: Spasi.s8) {
                    VStack(alignment: .leading, spacing: Spasi.s2) {
                        Text(c.orang.nama).gaya(.bodyMedium)
                        Text("\(c.split.judul) · \(Tanggal.pendek(c.split.tanggal))").gaya(.label, Warna.teksSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(Rupiah.teks(c.orang.sisa)).gaya(.bodyMedium).nominalUtuh()
                }
            }
            .padding(Spasi.s12)
            .opacity(bisa ? 1 : 0.4)
            .overlay(alignment: .bottom) { if pemisah { Garis() } }
            .contentShape(.rect)
        }
        .buttonStyle(.baris)
        .disabled(!bisa)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(terpilih ? [.isButton, .isSelected] : .isButton)
    }

    private func hasil(_ c: Calon, _ uang: Int, pemisah: Bool) -> some View {
        let sisa = c.orang.sisa
        return HStack(spacing: Spasi.s12) {
            Inisial(nama: c.orang.nama)
            Tumpuk(jarak: Spasi.s8) {
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(c.orang.nama).gaya(.bodyMedium)
                    Text(c.split.judul).gaya(.label, Warna.teksSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: ukuranHuruf.isAccessibilitySize ? .leading : .trailing, spacing: Spasi.s4) {
                    Text(Rupiah.teks(uang)).gaya(.bodyMedium).nominalUtuh()
                    if uang == sisa {
                        Lencana(teks: "Lunas", nada: .sukses).modifier(LencanaUtuh())
                    } else if uang < sisa {
                        Lencana(teks: "Kurang \(Rupiah.teks(sisa - uang))".rpUtuh, nada: .peringatan).modifier(LencanaUtuh())
                    } else {
                        Lencana(teks: "Lebih \(Rupiah.teks(uang - sisa))".rpUtuh, nada: .sukses).modifier(LencanaUtuh())
                    }
                }
            }
        }
        .padding(Spasi.s12)
        .overlay(alignment: .bottom) { if pemisah { Garis() } }
        .accessibilityElement(children: .combine)
    }

    private func simpan() {
        if pemasukan.terhapus { return }
        do {
            try SplitBill.sambungkan(pemasukan, orang: Array(dipilih), context)
        } catch {
            Getar.galat()
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
            return
        }
        Getar.tersimpan()
        tersimpan(toastHapus("Uang masuk tersambung", context, tampil: tersimpan))
        tutup()
    }
}
