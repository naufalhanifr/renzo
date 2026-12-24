import RenzoCore
import SwiftUI

/// Pilihan Kategori atau Sub Kategori di dalam snippet, yang tidak punya lembar dan gulir. Pemanggil memotong
/// daftarnya (lima pilihan lalu `lain`), karena daftar yang harus digulir membuat baris terpilih sendiri.
///
/// `tombol` membungkus label dengan `Button(intent:)`; `id` bernilai `nil` untuk "Kembali".
public struct KartuPilihan<Tombol: View>: View {
    public typealias Pilihan = (id: UUID, nama: String, ikon: String?)
    public typealias Lain = (label: String, tombol: (AnyView) -> AnyView)

    let judul: String
    let pilihan: [Pilihan]
    let terpilih: UUID?
    /// Keterangan paling banyak dua baris, misalnya bila daftarnya dibatasi.
    let catatan: String?
    /// Baris teratas, "{Judul} · {nominal}".
    let ringkasan: String?
    /// `judul` berisi permintaan yang belum dipenuhi, misalnya "Pilih Sub Kategori dulu".
    let peringatan: Bool
    let lain: Lain?
    let tombol: (UUID?, AnyView) -> Tombol

    public init(
        judul: String, pilihan: [Pilihan], terpilih: UUID?, catatan: String? = nil, ringkasan: String? = nil,
        peringatan: Bool = false, lain: Lain? = nil, @ViewBuilder tombol: @escaping (UUID?, AnyView) -> Tombol
    ) {
        self.judul = judul
        self.pilihan = pilihan
        self.terpilih = terpilih
        self.catatan = catatan
        self.ringkasan = ringkasan
        self.peringatan = peringatan
        self.lain = lain
        self.tombol = tombol
    }

    public var body: some View {
        DaftarKartu(
            ringkasan: ringkasan, judul: judul, peringatan: peringatan, catatan: catatan, pilihan: pilihan,
            terpilih: terpilih, lain: lain, kembali: true, tombol: tombol)
    }
}

/// Pilihan Pocket di kartu iOS. Tanpa saldo: kartu ini tampil di luar app, tanpa Face ID, juga di layar kunci.
public struct KartuPilihPocket<Tombol: View>: View {
    public typealias Pilihan = (id: UUID, nama: String)
    public typealias Lain = (label: String, tombol: (AnyView) -> AnyView)

    let nominal: Int?
    let jenis: JenisTransaksi
    let judul: String
    let pilihan: [Pilihan]
    let terpilih: UUID?
    let catatan: String?
    /// Salah bila pilihannya terbuka sendiri: tidak ada kartu sebelumnya untuk dikembalikan.
    let kembali: Bool
    /// Sisi yang sedang dipilih, untuk Transfer.
    let tujuan: Bool
    let lain: Lain?
    /// Nama kantong dari notifikasi untuk sisi ini.
    let pengenal: String?
    let tombol: (UUID?, AnyView) -> Tombol

    public init(
        nominal: Int?, jenis: JenisTransaksi, judul: String, pilihan: [Pilihan], terpilih: UUID?,
        catatan: String? = nil, kembali: Bool, tujuan: Bool = false, lain: Lain? = nil, pengenal: String? = nil,
        @ViewBuilder tombol: @escaping (UUID?, AnyView) -> Tombol
    ) {
        self.nominal = nominal
        self.jenis = jenis
        self.judul = judul
        self.pilihan = pilihan
        self.terpilih = terpilih
        self.catatan = catatan
        self.kembali = kembali
        self.tujuan = tujuan
        self.lain = lain
        self.pengenal = pengenal
        self.tombol = tombol
    }

    public var body: some View {
        DaftarKartu(
            ringkasan: [judul, nominal.map(jenis.teks) ?? ""].filter { !$0.isEmpty }.joined(separator: " · "),
            judul: [jenis != .transfer ? "Pilih Pocket" : tujuan ? "Ke" : "Dari", pengenal ?? ""]
                .filter { !$0.isEmpty }.joined(separator: " · "), peringatan: false, catatan: catatan,
            pilihan: pilihan.map { ($0.id, $0.nama, nil) }, terpilih: terpilih, lain: lain, kembali: kembali,
            tombol: tombol)
    }
}

/// Daftar satu kolom di kartu iOS, baris 44 pt.
private struct DaftarKartu<Tombol: View>: View {
    let ringkasan: String?
    let judul: String
    let peringatan: Bool
    let catatan: String?
    let pilihan: [(id: UUID, nama: String, ikon: String?)]
    let terpilih: UUID?
    let lain: (label: String, tombol: (AnyView) -> AnyView)?
    let kembali: Bool
    let tombol: (UUID?, AnyView) -> Tombol
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    var body: some View {
        VStack(spacing: 0) {
            if let ringkasan, !ringkasan.isEmpty {
                Text(ringkasan).gaya(.bodyMedium).lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.8)
            }
            HStack(alignment: .bottom) {
                Text(judul).gaya(.bodyMedium, peringatan ? Nada.peringatan.warna : Warna.teksSecondary)
                    // Nama kantong yang panjang tidak boleh meninggikan popup.
                    .lineLimit(1).truncationMode(.middle)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if kembali {
                    tombol(nil, AnyView(
                        Text("Kembali").gaya(.bodyMedium)
                            .frame(minWidth: 44, minHeight: 44, alignment: .bottomTrailing)
                            .contentShape(.rect)))
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Spasi.s8)
            .padding(.bottom, Spasi.s4)
            .frame(minHeight: 44, alignment: .bottom)
            if let catatan {
                Text(catatan).gaya(.label, Warna.teksSecondary).lineLimit(2).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Spasi.s8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(pilihan, id: \.id) { item in
                let dipilih = item.id == terpilih
                tombol(item.id, AnyView(baris(item.nama, ikon: item.ikon, ekor: dipilih ? "check" : nil,
                    garis: lain != nil || item.id != pilihan.last?.id)))
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(dipilih ? .isSelected : [])
            }
            if let lain {
                lain.tombol(AnyView(baris(lain.label, ikon: nil, ekor: "chevronRight", garis: false)))
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Spasi.s8)
        // Huruf besar: jarak atas dilepas supaya enam baris tetap di bawah 340 pt, batas tinggi popup iOS.
        .padding(.top, ukuranHuruf > .large ? 0 : Spasi.s4)
        // Tanpa bayangan: di kartu iOS sistem memotongnya jadi sudut abu-abu tajam.
        .permukaan(Warna.card, garis: Warna.garisSubtle)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func baris(_ nama: String, ikon: String?, ekor: String?, garis: Bool) -> some View {
        HStack(spacing: 0) {
            // Ruang ikon tetap ada di baris tanpa ikon, supaya namanya sejajar.
            if pilihan.contains(where: { $0.ikon != nil }) {
                Group {
                    if let ikon { Image(ikon: ikon).resizable().scaledToFit() } else { Color.clear }
                }
                .frame(width: 20, height: 20)
                .padding(.leading, Spasi.s12)
                .foregroundStyle(Warna.ikonPrimary)
                .accessibilityHidden(true)
            }
            HStack(spacing: Spasi.s12) {
                Text(nama).gaya(.body).lineLimit(1)
                    .truncationMode(.middle) // nama yang awalannya sama tetap terbedakan dari akhirnya
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let ekor {
                    Image(ikon: ekor).foregroundStyle(Warna.ikonSecondary).accessibilityHidden(true)
                }
            }
            .padding(.horizontal, Spasi.s12)
            .frame(minHeight: 44)
            .overlay(alignment: .bottom) { if garis { Garis() } }
        }
        .contentShape(.rect)
    }
}
