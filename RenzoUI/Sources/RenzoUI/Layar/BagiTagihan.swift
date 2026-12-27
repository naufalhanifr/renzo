import RenzoCore
import SwiftData
import SwiftUI

enum CaraBagi: String, CaseIterable, Identifiable {
    case rata = "Bagi Rata", isi = "Isi Sendiri", struk = "Dari Struk"
    var id: Self { self }
    var ikon: String {
        switch self {
        case .rata: "kat-users"
        case .isi: "edit"
        case .struk: "receipt"
        }
    }

    var penjelasan: String {
        switch self {
        case .rata: "Semua orang bayar sama besar"
        case .isi: "Ketik sendiri bagian tiap orang"
        case .struk: "Sesuai pesanan tiap orang"
        }
    }

    /// Caranya tidak disimpan: split berdaftar pesanan selalu "Dari Struk"; selain itu bagian yang persis rata dianggap "Bagi Rata".
    static func dari(_ isian: [IsiBagian], total: Int) -> Self {
        isian.map(\.nominal) == SplitBill.bagiRata(total: total, orang: isian.count) ? .rata : .isi
    }
}

extension View {
    /// Transaksi yang diisi membuka lembar "Bagi Tagihan", lalu layar cara yang dipilih. `selesai`: sesudah tersimpan.
    /// `pesanan`: yang sudah terbaca dari Scan Struk, dipakai "Dari Struk" tanpa scan lagi.
    func bagiTagihan(
        _ transaksi: Binding<Transaksi?>, pesanan: PesananSplit? = nil, selesai: @escaping () -> Void = {}
    ) -> some View {
        modifier(AlurBagi(transaksi: transaksi, pesanan: pesanan, selesai: selesai))
    }
}

private struct AlurBagi: ViewModifier {
    private struct Tujuan: Hashable {
        let t: Transaksi
        let cara: CaraBagi
    }

    @Binding var transaksi: Transaksi?
    let pesanan: PesananSplit?
    let selesai: () -> Void
    @State private var lembar = false
    @State private var mau: CaraBagi?
    @State private var tujuan: Tujuan?

    func body(content: Content) -> some View {
        content
            .onChange(of: transaksi) { if transaksi != nil, tujuan == nil { lembar = true } }
            .lembar(tampil: $lembar, selesai: lanjut) {
                LembarCaraBagi {
                    mau = $0
                    lembar = false
                }
            }
            .navigationDestination(item: $tujuan) { n in
                EditorSplit(transaksi: n.t, cara: n.cara, pesanan: pesanan) {
                    transaksi = nil
                    tujuan = nil
                    selesai()
                }
                .equatable()
            }
            // Kembali dari layar cara membawa ke lembarnya lagi.
            .onChange(of: tujuan) { if tujuan == nil, transaksi != nil { lembar = true } }
    }

    private func lanjut() {
        if let mau, let t = transaksi { tujuan = Tujuan(t: t, cara: mau) } else { transaksi = nil }
        mau = nil
    }
}

private struct LembarCaraBagi: View {
    var terpilih: CaraBagi?
    /// Ada daftar pesanan yang akan terbuang bila disimpan dengan cara lain.
    var berpesanan = false
    let pilih: (CaraBagi) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text("Bagi Tagihan").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            ForEach(CaraBagi.allCases) { c in
                BarisMenu(c.ikon, c.rawValue, c.penjelasan, terpilih: c == terpilih) { pilih(c) }
            }
            if berpesanan {
                Text("Menyimpan dengan cara lain membuang daftar pesanan.").gaya(.label, Warna.teksSecondary)
            }
        }
    }
}

/// Layar "Bagi Rata" / "Isi Sendiri" / "Dari Struk".
struct EditorSplit: View, @MainActor Equatable {
    /// Closure tidak bisa dibandingkan; lihat `CatatManual`.
    static func == (a: Self, b: Self) -> Bool { a.transaksi === b.transaksi && a.total == b.total }

    /// `pesanan(nil)`: tambah pesanan.
    private enum Lembar: Equatable { case cara, tambah, ubah(UUID), pesanan(Int?), jumlah(Int) }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @Environment(\.dynamicTypeSize) private var ukuranHuruf
    @Query private var semuaBagian: [BagianSplit]
    let transaksi: Transaksi
    let total: Int
    /// Split yang sudah ada: baris "Cara Bagi" tampil.
    private let ubah: Bool
    /// Perubahan lain yang ikut tersimpan bersama bagiannya (Edit Transaksi).
    let sebelum: () -> Void
    let selesai: () -> Void
    @State private var cara: CaraBagi
    @State private var isian: [IsiBagian]
    /// `nil`: belum pernah dibaca, jadi "Dari Struk" membuka kamera dulu.
    @State private var pesanan: PesananSplit?
    /// Cara sebelum pindah ke "Dari Struk", untuk "Kembali" dari kamera.
    @State private var caraSebelum: CaraBagi?
    @State private var lembar: Lembar?
    @State private var pesan: PesanToast?

    /// `cara`: `nil` untuk split yang sudah ada. `total`: diisi bila nominal Transaksinya sedang diganti.
    init(
        transaksi: Transaksi, cara: CaraBagi? = nil, pesanan: PesananSplit? = nil, total: Int? = nil,
        sebelum: @escaping () -> Void = {}, selesai: @escaping () -> Void
    ) {
        self.transaksi = transaksi
        self.total = total ?? transaksi.nominal
        self.sebelum = sebelum
        self.selesai = selesai
        let lama = SplitBill.bagian(transaksi).map {
            IsiBagian(id: $0.id, nama: $0.nama, nominal: $0.nominal, saya: $0.saya)
        }
        ubah = !lama.isEmpty
        let daftar = lama.isEmpty ? pesanan : SplitBill.pesanan(transaksi)
        _pesanan = State(initialValue: daftar)
        _cara = State(initialValue: cara ?? (daftar != nil ? .struk : .dari(lama, total: transaksi.nominal)))
        _isian = State(
            initialValue: lama.isEmpty ? [IsiBagian(nama: "Saya", nominal: total ?? transaksi.nominal, saya: true)] : lama)
    }

    private var tampil: [IsiBagian] {
        let nominal: [Int]
        switch cara {
        case .isi: return isian
        case .rata: nominal = SplitBill.bagiRata(total: total, orang: isian.count)
        case .struk:
            guard let saya = isian.first(where: \.saya)?.id else { return isian }
            let hasil = pesanan?.bagian(total: total, orang: isian.map(\.id), saya: saya) ?? [:]
            nominal = isian.map { hasil[$0.id] ?? 0 }
        }
        return zip(isian, nominal).map { orang, n in
            var o = orang
            o.nominal = n
            return o
        }
    }

    /// Alasan Simpan mati, ditampilkan di atas tombolnya.
    private var kurang: String? {
        let orang = tampil
        if orang.count < 2 { return "Tambah paling sedikit satu teman." }
        let kembali = Pencatat.totalRefund(transaksi)
        if total != transaksi.nominal, total < kembali {
            return "Minimal \(Rupiah.teks(kembali)) karena sudah ada uang yang kembali.".rpUtuh
        }
        if cara == .struk {
            guard let item = pesanan?.item, !item.isEmpty else { return "Tambah pesanan dulu." }
            if let tanpa = item.first(where: \.pemesan.isEmpty) { return "\(tanpa.nama) belum ada pemesannya." }
        }
        if let kosong = orang.first(where: { !$0.saya && $0.nominal == 0 }) {
            return "Bagian \(kosong.nama) masih Rp 0.".rpUtuh
        }
        let selisih = total - orang.reduce(0) { $0 + $1.nominal }
        if selisih > 0 { return "Masih kurang \(Rupiah.teks(selisih)) dari total.".rpUtuh }
        return selisih < 0 ? "Lebih \(Rupiah.teks(-selisih)) dari total.".rpUtuh : nil
    }

    var body: some View {
        SelamaAda(data: transaksi) {
            if cara == .struk, pesanan == nil {
                BacaGambar(pesanan: { pesanan = $0 }) {
                    // Dari "Cara Bagi": kembali ke cara sebelumnya; selain itu ke lembar Bagi Tagihan.
                    if let caraSebelum { cara = caraSebelum } else { tutup() }
                }
                .toolbar(.hidden, for: .navigationBar)
            } else {
                layar
            }
        }
    }

    private var layar: some View {
        HalamanIsian(cara.rawValue, kembali: { tutup() }) {
            KartuBaris {
                Tumpuk(jarak: Spasi.s12) {
                    VStack(alignment: .leading, spacing: Spasi.s2) {
                        Text(transaksi.judul).gaya(.bodyMedium)
                        Text([Tanggal.tanpaHari(transaksi.tanggal), transaksi.pocket?.nama].compactMap { $0 }.joined(separator: " · "))
                            .gaya(.label, Warna.teksSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(Rupiah.teks(total)).gaya(.subtitle).nominalUtuh()
                }
                .padding(Spasi.s12)
                .accessibilityElement(children: .combine)
            }
            if ubah {
                KartuBaris {
                    Button { lembar = .cara } label: { BarisIsian("Cara Bagi", nilai: cara.rawValue, pemisah: false) }
                        .buttonStyle(.baris)
                }
            }
            if cara == .struk, let daftar = Binding($pesanan) {
                if daftar.wrappedValue.item.isEmpty {
                    KartuBaris {
                        Button { lembar = .pesanan(nil) } label: { LabelTambah(teks: "Tambah Pesanan") }
                            .buttonStyle(.baris)
                    }
                } else {
                    KartuPesanan(
                        pesanan: daftar, orang: isian, ubah: { lembar = .pesanan($0) }, atur: { lembar = .jumlah($0) },
                        tambah: { lembar = .pesanan(nil) })
                }
                selisih(daftar.wrappedValue)
            }
            KartuBaris {
                ForEach(tampil) { orang in baris(orang) }
                Button { lembar = .tambah } label: { LabelTambah(teks: "Tambah Orang") }
                    .buttonStyle(.baris)
            }
            if ukuranHuruf.isAccessibilitySize { alasan }
        } aksi: {
            VStack(spacing: Spasi.s12) {
                // Di atas tombol, supaya tetap terlihat saat keyboard terbuka.
                if !ukuranHuruf.isAccessibilitySize { alasan }
                Button("Simpan", action: simpan).buttonStyle(.utama).tunggu(kurang)
            }
        }
        .lembar(item: Binding(get: { lembar.map(Terbuka.init) }, set: { lembar = $0?.lembar })) { isiLembar($0.lembar) }
        .toast($pesan)
    }

    /// Peringatan saja; Simpan tetap boleh.
    @ViewBuilder private func selisih(_ p: PesananSplit) -> some View {
        let beda = p.selisih(dari: total)
        if !p.item.isEmpty, beda != 0 {
            Banner(
                "",
                pesan: "Pesanan dan pajak \(Rupiah.teks(p.jumlahTertulis)), total transaksi \(Rupiah.teks(total)). Selisih \(Rupiah.teks(abs(beda))) ikut dibagi menurut besar pesanan."
                    .rpUtuh, nada: .peringatan)
        }
    }

    @ViewBuilder private var alasan: some View {
        if let kurang { Banner("", pesan: kurang, nada: isian.count < 2 ? .info : .peringatan) }
    }

    private struct Terbuka: Equatable {
        let lembar: Lembar
    }

    private func baris(_ orang: IsiBagian) -> some View {
        Tumpuk(jarak: Spasi.s12) {
            // Baris Saya tidak bisa diubah, dan tidak diredupkan.
            if orang.saya {
                namaBaris(orang)
            } else {
                Button { lembar = .ubah(orang.id) } label: { namaBaris(orang) }.buttonStyle(.baris)
            }
            if cara == .isi, let i = isian.firstIndex(where: { $0.id == orang.id }) {
                KotakNominal(nama: orang.nama, nilai: $isian[i].nominal)
            } else {
                Text(Rupiah.teks(orang.nominal)).gaya(.bodyMedium).nominalUtuh()
            }
        }
        .padding(.horizontal, Spasi.s12)
        .padding(.vertical, Spasi.s4)
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) { Garis() }
    }

    private func namaBaris(_ orang: IsiBagian) -> some View {
        HStack(spacing: Spasi.s12) {
            Inisial(nama: orang.nama)
            Text(orang.nama).gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
    }

    @ViewBuilder private func isiLembar(_ l: Lembar) -> some View {
        switch l {
        case .cara:
            LembarCaraBagi(terpilih: cara, berpesanan: pesanan?.item.isEmpty == false) {
                // "Isi Sendiri" mulai dari angka yang sedang tampil.
                isian = tampil
                if $0 == .struk, cara != .struk { caraSebelum = cara }
                cara = $0
                lembar = nil
            }
        case .pesanan(let i):
            // Selama lembarnya menutup sesudah Hapus, `i` sudah di luar daftar.
            if i.map({ $0 < pesanan?.item.count ?? 0 }) ?? true {
                LembarPesanan(
                    awal: i.flatMap { pesanan?.item[$0] }, batal: { lembar = nil },
                    hapus: i.map { i in
                        {
                            lembar = nil
                            pesanan?.item.remove(at: i)
                        }
                    }
                ) { item in
                    if let i { pesanan?.item[i] = item } else { pesanan?.item.append(item) }
                    lembar = nil
                }
            }
        case .jumlah(let i):
            if let item = pesanan?.item[i] {
                LembarJumlah(item: item, orang: isian, batal: { lembar = nil }) {
                    pesanan?.item[i].pemesan = $0
                    lembar = nil
                }
            }
        case .tambah:
            LembarOrang(
                namaLain: isian.map(\.nama), pernah: SplitBill.namaDiingat(semuaBagian)
            ) {
                isian.append(IsiBagian(nama: $0, nominal: 0))
                lembar = nil
            }
        case .ubah(let id):
            if let orang = isian.first(where: { $0.id == id }) {
                LembarOrang(
                    nama: orang.nama, namaLain: isian.filter { $0.id != id }.map(\.nama),
                    sudahBayar: sudahBayar(id),
                    hapus: {
                        for i in pesanan?.item.indices ?? 0..<0 { pesanan?.item[i].pemesan.removeAll { $0.bagian == id } }
                        isian.removeAll { $0.id == id }
                        lembar = nil
                    }
                ) { nama in
                    if let i = isian.firstIndex(where: { $0.id == id }) { isian[i].nama = nama }
                    lembar = nil
                }
            }
        }
    }

    private func sudahBayar(_ id: UUID) -> Bool {
        (SplitBill.ringkasan(transaksi, semuaBagian)?.orang.first { $0.id == id }?.dibayar ?? 0) > 0
    }

    private func simpan() {
        if transaksi.terhapus { return }
        do {
            sebelum()
            try SplitBill.simpan(
                tampil, pesanan: cara == .struk ? pesanan : nil, nominal: total, untuk: transaksi, context)
        } catch {
            context.rollback()
            Getar.galat()
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
            return
        }
        Getar.tersimpan()
        selesai()
    }
}

/// Tambah atau ubah satu orang.
private struct LembarOrang: View {
    var nama: String?
    var namaLain: [String]
    var pernah: [String] = []
    var sudahBayar = false
    var hapus: (() -> Void)?
    let simpan: (String) -> Void
    @State private var isian = ""
    @State private var tinggi: CGFloat = 0

    private var bersih: String { isian.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func sama(_ teks: String) -> String? {
        namaLain.first { $0.caseInsensitiveCompare(teks) == .orderedSame }
    }

    var body: some View {
        let kembar = sama(bersih)
        let mati: String? = bersih.isEmpty ? "Isi Nama dulu." : kembar.map { "\($0) sudah ada di split ini." }
        let daftar = pernah.filter { sama($0) == nil }
        VStack(alignment: .leading, spacing: Spasi.s12) {
            Text(nama == nil ? "Tambah Orang" : "Ubah Orang").gaya(.subtitle).accessibilityAddTraits(.isHeader)
            Input("Nama", contoh: "Nama teman", nilai: $isian, galat: kembar == nil ? nil : mati, langsungKetik: nama == nil)
            if !daftar.isEmpty {
                Text("Pernah dipakai").gaya(.label, Warna.teksSecondary)
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(daftar, id: \.self) { n in
                            BarisLembar(terakhir: n == daftar.last, aksi: { simpan(n) }) {
                                HStack(spacing: Spasi.s12) {
                                    Inisial(nama: n)
                                    Text(n).gaya(.body).frame(maxWidth: .infinity, alignment: .leading)
                                    Image(ikon: "plus")
                                }
                            }
                        }
                    }
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { tinggi = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(tinggi, 200))
                .preference(key: DaftarTergulir.self, value: tinggi > 200)
            }
            if sudahBayar {
                Text("\(nama ?? "") sudah membayar, jadi tidak bisa dihapus.").gaya(.label, Warna.teksSecondary)
            }
            BarisTombol {
                if let hapus {
                    Button(action: hapus) { Text("Hapus").foregroundStyle(sudahBayar ? Warna.teksDisabled : Warna.bahaya) }
                        .buttonStyle(.kedua)
                        .disabled(sudahBayar)
                }
                Button(nama == nil ? "Tambah" : "Simpan") { simpan(bersih) }.buttonStyle(.utama).tunggu(mati)
            }
        }
        .onAppear { isian = nama ?? "" }
    }
}

// MARK: Tampilan kecil Split Bill

struct Inisial: View {
    let nama: String

    var body: some View {
        Text(nama.prefix(1).uppercased())
            .gaya(.bodyMedium)
            .dynamicTypeSize(...DynamicTypeSize.large)
            .frame(width: 36, height: 36)
            .background(Warna.subtle, in: .circle)
            .accessibilityHidden(true)
    }
}

/// Kotak angka di "Isi Sendiri".
private struct KotakNominal: View {
    let nama: String
    @Binding var nilai: Int
    @State private var teks = ""
    @ScaledMetric(relativeTo: .body) private var lebar: CGFloat = 110

    private func tulis(_ n: Int) -> String { n == 0 ? "" : String(Rupiah.teks(n).dropFirst(3)) }

    var body: some View {
        TextField("", text: $teks, prompt: Text("0").foregroundStyle(Warna.teksTertiary))
            .gaya(.bodyMedium)
            .multilineTextAlignment(.trailing)
            .keyboardType(.numberPad)
            .padding(.horizontal, Spasi.s12)
            .frame(width: lebar)
            .frame(minHeight: 44)
            .background(Warna.subtle, in: .rect(cornerRadius: Radius.isi))
            .onAppear { teks = tulis(nilai) }
            .onChange(of: teks) {
                nilai = min(Rupiah.maksimum, Int(teks.filter(\.isWholeNumber).prefix(15)) ?? 0)
                teks = tulis(nilai)
            }
            .accessibilityLabel("Bagian \(nama)")
    }
}
