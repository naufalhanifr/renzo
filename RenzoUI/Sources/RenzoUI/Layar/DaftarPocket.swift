import RenzoCore
import SwiftData
import SwiftUI

/// Tab Pocket: Saldo total dan Pocket per jenis.
public struct DaftarPocket: View {
    @Environment(\.modelContext) private var context
    /// Termasuk yang dihapus: Saldo-nya tetap di Total Saldo (PRD §2 Hapus Pocket).
    @Query(filter: #Predicate<Pocket> { !$0.disembunyikan }, sort: \Pocket.urutan) private var dihitung: [Pocket]
    @Query(filter: #Predicate<Pocket> { $0.disembunyikan && !$0.dihapus }) private var tersembunyi: [Pocket]
    @Query private var pengaturan: [Pengaturan]
    @State private var lihatTersembunyi = false
    @State private var dibuka: Pocket?
    @State private var tambah = false

    public init() {}

    public var body: some View {
        let sembunyi = pengaturan.first?.saldoDisembunyikan ?? false
        let teks = { (nilai: Int) in sembunyi ? "Rp ••••••" : Rupiah.teks(nilai) }
        let pocket = dihitung.filter { !$0.dihapus }
        VStack(spacing: 0) {
            HeaderLayar(sub: sembunyi ? "Saldo disembunyikan" : "\(pocket.count) Pocket", judul: "Pocket", kanan: {
                TombolIkon(ikon: sembunyi ? "eyeOff" : "eye", label: sembunyi ? "Tampilkan saldo" : "Sembunyikan saldo") {
                    (try? RenzoStore.pengaturan(context))?.saldoDisembunyikan = !sembunyi
                    try? context.save()
                }
                TombolNotifikasi()
            })
            ScrollView {
                VStack(spacing: Spasi.s12) {
                    KartuRingkasan(label: "Total Saldo", nilai: teks(Hitung.saldoTotal(dihitung)), keterangan: "Semua Pocket")
                    ForEach([JenisPocket.tunai, .bank, .ewallet], id: \.self) { jenis in
                        let kelompok = pocket.filter { $0.jenis == jenis }
                        if !kelompok.isEmpty {
                            VStack(spacing: Spasi.s8) {
                                JudulBagian(jenis.label, keterangan: teks(Hitung.saldoTotal(kelompok)))
                                ForEach(kelompok) { p in
                                    if !p.terhapus {
                                        Button { dibuka = p } label: { kartu(p, teks(Hitung.saldo(p))) }
                                            .buttonStyle(.kartu)
                                    }
                                }
                            }
                        }
                    }
                    if !tersembunyi.isEmpty {
                        KartuBaris {
                            Button { lihatTersembunyi = true } label: {
                                BarisIsian("Pocket Disembunyikan", nilai: "\(tersembunyi.count)")
                            }
                            .buttonStyle(.baris)
                        }
                    }
                    Button("Tambah Pocket") { tambah = true }.buttonStyle(.kedua)
                }
                .padding(.horizontal, Spasi.s16)
                .padding(.top, Spasi.s12)
                .padding(.bottom, Spasi.s24)
            }
            .keAtasSaatDiketuk()
            .geserTab()
        }
        .background(Warna.page)
        .detailPocket($dibuka)
        .navigationDestination(isPresented: $lihatTersembunyi) { PocketSembunyi() }
        .navigationDestination(isPresented: $tambah) { TambahPocket() }
    }

    private func kartu(_ p: Pocket, _ saldo: String) -> some View {
        let gambar = p.jenis == .tunai ? "pocketTunai" : p.jenis == .bank ? "pocketBank" : "pocketEwallet"
        return HStack(spacing: Spasi.s12) {
            VStack(alignment: .leading, spacing: Spasi.s2) {
                Text(p.nama).gaya(.label)
                Text(saldo).gaya(.title).lineLimit(1).minimumScaleFactor(0.3).angkaBergerak(saldo)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(decorative: gambar, bundle: .module).resizable().frame(width: 64, height: 64)
        }
        .padding(.leading, Spasi.s16)
        .padding([.vertical, .trailing], Spasi.s12)
        .permukaan(Warna.card, elevasi: .satu)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Membuka detail Pocket. Menyembunyikan atau menghapus dilakukan setelah layarnya tertutup.
    func detailPocket(_ dibuka: Binding<Pocket?>) -> some View {
        modifier(AlurPocket(dibuka: dibuka))
    }
}

private struct AlurPocket: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(\.billsBerubah) private var billsBerubah
    @Binding var dibuka: Pocket?
    @State private var dibuang: (pocket: Pocket, cara: CaraBuang)?
    @State private var pesan: PesanToast?

    func body(content: Content) -> some View {
        content
            .navigationDestination(item: $dibuka) { p in
                DetailPocket(pocket: p) {
                    dibuang = (p, $0)
                    dibuka = nil
                }
                // Baru dihapus setelah layarnya benar-benar tertutup.
                .onDisappear(perform: buang)
            }
            .toast($pesan)
    }

    private func buang() {
        guard let d = dibuang else { return }
        let (p, cara) = (d.pocket, d.cara)
        dibuang = nil
        do {
            if cara == .hapus { try KelolaPocket.hapus(p, context) } else { try KelolaPocket.sembunyikan(p, context) }
            pesan = toastHapus(
                cara == .hapus ? "Pocket dihapus" : "Pocket disembunyikan", context, tampil: { pesan = $0 },
                sesudah: billsBerubah)
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}
