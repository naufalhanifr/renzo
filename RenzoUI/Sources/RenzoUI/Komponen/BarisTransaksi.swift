import SwiftUI

public struct BarisTransaksi: View {
    let ikon: String
    let judul: String
    let subjudul: String
    let nominal: String
    let warna: Color
    var perluDicek = false
    var pemisah = true
    /// Awal subjudul; bila sebaris tidak muat, dia yang dipotong lebih dulu.
    var pocket: String?
    /// Ujung subjudul; tidak pernah dipotong.
    var jam: String?
    var ringkas = true
    /// Keterangan yang tidak muat sebaris turun: "Pocket · Kategori", lalu tanggalnya.
    var turun = false
    /// Status Bills di bawah nominal.
    var lencana: Lencana?

    @Environment(\.dynamicTypeSize) private var ukuranHuruf
    /// Nama Pocket yang tinggal selebar ini sudah tidak terbaca.
    @ScaledMetric(relativeTo: .footnote) private var pocketTerpendek: CGFloat = 40

    public init(
        ikon: String, judul: String, subjudul: String, nominal: String, warna: Color,
        perluDicek: Bool = false, pemisah: Bool = true, jam: String? = nil, pocket: String? = nil
    ) {
        self.ikon = ikon
        self.judul = judul
        self.subjudul = subjudul
        self.nominal = nominal
        self.warna = warna
        self.perluDicek = perluDicek
        self.pemisah = pemisah
        self.jam = jam
        self.pocket = pocket
    }

    /// Untuk baris yang tidak membuka halaman berisi Judul lengkap: teksnya turun baris, tidak dipotong.
    func utuh() -> Self {
        var baris = self
        baris.ringkas = false
        return baris
    }

    /// Untuk daftar bertanggal panjang (Cari): tidak ada bagian keterangan yang dipotong sebelum turun baris.
    func keteranganTurun() -> Self {
        var baris = self
        baris.turun = true
        return baris
    }

    public var body: some View {
        let bertumpuk = ukuranHuruf.isAccessibilitySize
        let susunan = bertumpuk
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spasi.s4))
            : AnyLayout(HStackLayout(spacing: Spasi.s12))
        let satuBaris = ringkas && !bertumpuk
        HStack(spacing: Spasi.s12) {
            Ubin(ikon: ikon, ukuran: .baris)
            susunan {
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    // Tanpa fixedSize judul kadang dipotong padahal tinggi dua barisnya sudah disediakan.
                    Text(judul).gaya(.bodyMedium).lineLimit(satuBaris ? 1 : nil)
                        .fixedSize(horizontal: false, vertical: true)
                    keterangan(satuBaris).gaya(.label, Warna.teksSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: bertumpuk ? .leading : .trailing, spacing: Spasi.s4) {
                    Text(nominal).gaya(.bodyMedium, warna).nominalUtuh()
                    if perluDicek { Lencana(teks: "Perlu dicek", nada: .peringatan, ikon: "warning16") }
                    lencana
                }
                .fixedSize(horizontal: !bertumpuk, vertical: false)
            }
        }
        .padding(Spasi.s12)
        .overlay(alignment: .bottom) {
            if pemisah { Garis() }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func keterangan(_ satuBaris: Bool) -> some View {
        if subjudul.contains("\n") {
            // Jadwal menulis dua baris sendiri ("28 Des", "12 dari 36"): sebaris-terpotong menghilangkan yang kedua.
            Text(subjudul)
        } else if satuBaris && !turun {
            // Nominal yang lebar menyisakan "M…": di situ saja keterangannya turun. Nama pendek tidak pernah sesempit itu.
            if let pocket, pocket.count > 5 {
                ViewThatFits(in: .horizontal) {
                    sebaris(idealPocket: pocketTerpendek)
                    bertingkat(pocketSatuBagian: true)
                }
            } else {
                sebaris(idealPocket: nil)
            }
        } else {
            // Tidak muat sebaris: jam turun utuh, tanpa titik pemisah menggantung di ujung baris.
            ViewThatFits(in: .horizontal) {
                Text(bagian(pocketSatuBagian: turun).joined(separator: " · ")).lineLimit(1)
                bertingkat(pocketSatuBagian: turun)
            }
        }
    }

    /// `idealPocket` hanya dipakai ViewThatFits untuk menilai muat tidaknya; lebar yang digambar tidak berubah.
    private func sebaris(idealPocket: CGFloat?) -> some View {
        let jam = jam ?? ""
        return HStack(spacing: 0) {
            if let pocket { Text(pocket).lineLimit(1).frame(idealWidth: idealPocket, alignment: .leading) }
            if !subjudul.isEmpty {
                Text(pocket == nil ? subjudul : " · \(subjudul)").lineLimit(1).layoutPriority(1)
            }
            if !jam.isEmpty {
                Text(pocket == nil && subjudul.isEmpty ? jam : " · \(jam)").lineLimit(1).fixedSize()
            }
        }
        // VoiceOver: tanpa ini titik pemisahnya ikut dibacakan sebagai segmen kosong (No 265).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bagian(pocketSatuBagian: false).joined(separator: ", "))
    }

    private func bagian(pocketSatuBagian: Bool) -> [String] {
        let awal = [pocket ?? "", subjudul].filter { !$0.isEmpty }
        return ((pocketSatuBagian ? [awal.joined(separator: " · ")] : awal) + [jam ?? ""]).filter { !$0.isEmpty }
    }

    /// Pilihan untuk ViewThatFits. Bila "Pocket · Kategori" pun tidak muat sebaris, keduanya berpisah supaya
    /// titik pemisahnya tidak menggantung di ujung baris.
    @ViewBuilder private func bertingkat(pocketSatuBagian: Bool) -> some View {
        if pocketSatuBagian { tumpukan(bagian(pocketSatuBagian: true)) }
        tumpukan(bagian(pocketSatuBagian: false))
    }

    private func tumpukan(_ baris: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Tanpa keduanya, "Dari screenshot" terpotong "…" di huruf sangat besar.
            ForEach(baris, id: \.self) { Text($0).kataUtuh($0).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// Tanggal dan total satu hari, di atas baris Transaksi hari itu.
public struct HeaderHari: View {
    let hari: String
    let masuk: String?
    let keluar: String?

    public init(hari: String, masuk: String?, keluar: String?) {
        self.hari = hari
        self.masuk = masuk
        self.keluar = keluar
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                teksHari
                Spacer(minLength: Spasi.s8)
                HStack(spacing: Spasi.s8) { nominal }
            }
            VStack(alignment: .leading, spacing: Spasi.s4) {
                teksHari
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spasi.s8) { nominal }
                    VStack(alignment: .leading, spacing: Spasi.s4) { nominal }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spasi.s12)
        .overlay(alignment: .bottom) { Garis() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var teksHari: some View { Text(hari).gaya(.labelMedium) }

    @ViewBuilder private var nominal: some View {
        if let masuk { Text(masuk).gaya(.bodyMedium, Warna.pemasukan).nominalUtuh() }
        if let keluar { Text(keluar).gaya(.bodyMedium, Warna.pengeluaran).nominalUtuh() }
    }
}
