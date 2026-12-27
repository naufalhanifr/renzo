import RenzoCore
import SwiftUI

extension PesananSplit {
    /// Pesanan tanpa pemesan tidak ikut dihitung, jadi bagiannya belum berubah sampai dipilih.
    func bagian(total: Int, orang: [UUID], saya: UUID) -> [UUID: Int] {
        var isi = self
        isi.item.removeAll { $0.pemesan.isEmpty }
        return SplitBill.dariStruk(total: total, pesanan: isi, orang: orang, saya: saya) ?? [:]
    }
}

extension PesananSplit.Item {
    /// Menambah atau mencabut pemesan mengembalikan porsinya jadi rata.
    mutating func gantiPemesan(_ id: UUID) {
        var ada = pemesan.map(\.bagian)
        if ada.contains(id) { ada.removeAll { $0 == id } } else { ada.append(id) }
        pemesan = ada.map { .init(bagian: $0) }
    }
}

extension PesananSplit {
    /// Orang yang dihapus dari split: pesanan yang tidak dia ikuti tidak berubah.
    mutating func cabut(_ id: UUID) {
        for i in item.indices where item[i].pemesan.contains(where: { $0.bagian == id }) { item[i].gantiPemesan(id) }
    }
}

/// Daftar pesanan di layar "Dari Struk".
struct KartuPesanan: View {
    @Binding var pesanan: PesananSplit
    let orang: [IsiBagian]
    let ubah: (Int) -> Void
    let atur: (Int) -> Void
    let tambah: () -> Void

    var body: some View {
        KartuBaris {
            ForEach(Array(pesanan.item.enumerated()), id: \.offset) { i, item in baris(i, item) }
            Button(action: tambah) { LabelTambah(teks: "Tambah Pesanan") }.buttonStyle(.baris)
            if pesanan.pajak + pesanan.layanan > 0 {
                BarisIsian("Pajak dan layanan", nilai: Rupiah.teks(pesanan.pajak + pesanan.layanan), panah: false)
                    .overlay(alignment: .top) { Garis() }
            }
            if pesanan.diskon > 0 {
                BarisIsian("Diskon", nilai: "−\(Rupiah.teks(pesanan.diskon))", panah: false)
                    .overlay(alignment: .top) { Garis() }
            }
        }
    }

    private func baris(_ i: Int, _ item: PesananSplit.Item) -> some View {
        // Porsi yang tidak sama ditulis di namanya: "Budi · 3".
        let rata = item.pemesan.allSatisfy { $0.porsi == 1 }
        return VStack(alignment: .leading, spacing: Spasi.s8) {
            Button { ubah(i) } label: {
                Tumpuk(jarak: Spasi.s12) {
                    VStack(alignment: .leading, spacing: Spasi.s2) {
                        Text(item.nama).gaya(.bodyMedium)
                        Text("\(item.jumlah) × \(Rupiah.teks(item.harga))".rpUtuh).gaya(.label, Warna.teksSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(Rupiah.teks(item.jumlah * item.harga)).gaya(.bodyMedium).nominalUtuh()
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.baris)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Ubah pesanan")
            Alir(jarak: Spasi.s8) {
                ForEach(orang) { o in
                    let porsi = item.pemesan.first { $0.bagian == o.id }?.porsi
                    Button {
                        Getar.pilih()
                        pesanan.item[i].gantiPemesan(o.id)
                    } label: {
                        LabelChip(
                            nama: porsi.map { rata ? o.nama : "\(o.nama) · \($0)" } ?? o.nama, ikon: nil,
                            terpilih: porsi != nil)
                    }
                    .buttonStyle(.kartu)
                    .accessibilityLabel("\(porsi.map { rata ? o.nama : "\(o.nama), \($0)" } ?? o.nama), \(item.nama)")
                    .accessibilityAddTraits(porsi != nil ? .isSelected : [])
                }
            }
            if item.jumlah > 1, (2...item.jumlah).contains(item.pemesan.count) {
                Button { atur(i) } label: {
                    Text("Atur Jumlah").gaya(.labelMedium).underline()
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Atur Jumlah \(item.nama)")
            }
        }
        .padding(Spasi.s12)
        .overlay(alignment: .bottom) { Garis() }
    }
}

struct LabelTambah: View {
    let teks: String

    var body: some View {
        HStack(spacing: Spasi.s8) {
            Image(ikon: "plus")
            Text(teks).gaya(.bodyMedium)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .contentShape(.rect)
    }
}

/// "Ubah Pesanan" (`awal` diisi) atau "Tambah Pesanan".
struct LembarPesanan: View {
    var awal: PesananSplit.Item?
    let batal: () -> Void
    var hapus: (() -> Void)?
    let simpan: (PesananSplit.Item) -> Void
    @State private var nama = ""
    @State private var jumlah = "1"
    @State private var harga = ""

    private var angkaJumlah: Int { Int(jumlah) ?? 0 }
    private var angkaHarga: Int { Int(harga.filter(\.isWholeNumber)) ?? 0 }
    private var mati: String? {
        if nama.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Isi Nama dulu." }
        if angkaJumlah == 0 { return "Isi Jumlah dulu." }
        return angkaHarga == 0 ? "Isi Harga Satuan dulu." : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text(awal == nil ? "Tambah Pesanan" : "Ubah Pesanan").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            Input("Nama", contoh: "Nama pesanan", nilai: $nama, langsungKetik: awal == nil)
            Input("Jumlah", nilai: $jumlah).keyboardType(.numberPad)
            Input("Harga Satuan", contoh: "Rp 0", nilai: $harga).keyboardType(.numberPad)
            if let awal, angkaJumlah != awal.jumlah, angkaJumlah > 0 {
                Text(
                    "\(angkaJumlah) pesanan, jadi \(Rupiah.teks(angkaJumlah * angkaHarga)). Porsi kembali rata.".rpUtuh
                )
                .gaya(.label, Warna.teksSecondary)
            }
            BarisTombol {
                if let hapus {
                    Button(action: hapus) { Text("Hapus").foregroundStyle(Warna.bahaya) }.buttonStyle(.kedua)
                } else {
                    Button("Batal", action: batal).buttonStyle(.kedua)
                }
                Button(awal == nil ? "Tambah" : "Simpan", action: selesai).buttonStyle(.utama).tunggu(mati)
            }
        }
        .onChange(of: jumlah) { jumlah = String(jumlah.filter(\.isWholeNumber).prefix(3)) }
        .onChange(of: harga) { harga = tulis(min(Rupiah.maksimum, Int(harga.filter(\.isWholeNumber).prefix(15)) ?? 0)) }
        .onAppear {
            guard let awal else { return }
            (nama, jumlah, harga) = (awal.nama, String(awal.jumlah), tulis(awal.harga))
        }
    }

    private func tulis(_ n: Int) -> String { n == 0 ? "" : Rupiah.teks(n) }

    private func selesai() {
        let porsiTetap = awal?.jumlah == angkaJumlah
        let pemesan = (awal?.pemesan ?? []).map { porsiTetap ? $0 : .init(bagian: $0.bagian) }
        simpan(
            .init(
                nama: nama.trimmingCharacters(in: .whitespacesAndNewlines), jumlah: angkaJumlah, harga: angkaHarga,
                pemesan: pemesan))
    }
}

/// "Atur Jumlah": pesanan yang lebih dari satu disebar ke pemesannya.
struct LembarJumlah: View {
    let item: PesananSplit.Item
    let orang: [IsiBagian]
    let batal: () -> Void
    let simpan: ([PesananSplit.Item.Pemesan]) -> Void
    @State private var porsi: [PesananSplit.Item.Pemesan] = []
    @State private var tinggi: CGFloat = 0

    private var dibagi: Int { porsi.reduce(0) { $0 + $1.porsi } }

    var body: some View {
        let pas = dibagi == item.jumlah
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("\(item.nama) · \(item.jumlah) × \(Rupiah.teks(item.harga))".rpUtuh).gaya(.subtitle)
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                KartuBaris {
                    ForEach(porsi, id: \.bagian) { p in baris(p) }
                }
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { tinggi = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(tinggi, 300))
            .preference(key: DaftarTergulir.self, value: tinggi > 300)
            if pas {
                Text("\(dibagi) dari \(item.jumlah) sudah dibagi.").gaya(.label, Warna.teksSecondary)
            } else {
                Banner("", pesan: "Baru \(dibagi) dari \(item.jumlah) yang dibagi.", nada: .peringatan)
            }
            BarisTombol {
                Button("Batal", action: batal).buttonStyle(.kedua)
                Button("Simpan") { simpan(porsi) }.buttonStyle(.utama).tunggu(pas ? nil : "Jumlahnya belum pas.")
            }
        }
        .onAppear {
            let lama = item.pemesan
            if lama.reduce(0, { $0 + $1.porsi }) == item.jumlah {
                porsi = lama
            } else {
                // Bawaannya rata; sisanya ke yang di atas.
                porsi = lama.enumerated().map { i, p in
                    .init(bagian: p.bagian, porsi: item.jumlah / lama.count + (i < item.jumlah % lama.count ? 1 : 0))
                }
            }
        }
    }

    private func baris(_ p: PesananSplit.Item.Pemesan) -> some View {
        let nama = orang.first { $0.id == p.bagian }?.nama ?? ""
        return HStack(spacing: Spasi.s12) {
            Inisial(nama: nama)
            VStack(alignment: .leading, spacing: Spasi.s2) {
                Text(nama).gaya(.bodyMedium)
                Text(Rupiah.teks(p.porsi * item.harga)).gaya(.label, Warna.teksSecondary).nominalUtuh()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            tombol("−", "Kurangi \(nama)", mati: p.porsi <= 1) { ubah(p.bagian, -1) }
            Text("\(p.porsi)").gaya(.bodyMedium).frame(minWidth: 24)
            tombol("+", "Tambah \(nama)", mati: dibagi >= item.jumlah) { ubah(p.bagian, 1) }
        }
        .padding(Spasi.s12)
        .overlay(alignment: .bottom) { if p.bagian != porsi.last?.bagian { Garis() } }
    }

    private func tombol(_ tanda: String, _ label: String, mati: Bool, aksi: @escaping () -> Void) -> some View {
        Button(action: aksi) {
            Text(tanda).gaya(.subtitle, mati ? Warna.teksDisabled : Warna.teksPrimary)
                .dynamicTypeSize(...DynamicTypeSize.large)
                .frame(width: 44, height: 44)
                .permukaan(mati ? Warna.subtle : Warna.card, radius: Radius.isi, garis: Warna.garisSubtle)
        }
        .buttonStyle(.plain)
        .disabled(mati)
        .accessibilityLabel(label)
    }

    private func ubah(_ id: UUID, _ delta: Int) {
        if let i = porsi.firstIndex(where: { $0.bagian == id }) { porsi[i].porsi += delta }
    }
}
