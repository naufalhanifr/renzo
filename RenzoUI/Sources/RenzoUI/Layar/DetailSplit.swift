import RenzoCore
import SwiftData
import SwiftUI

extension View {
    /// Membuka detail split. Split dihapus setelah layarnya tertutup.
    func detailSplit(_ dibuka: Binding<Transaksi?>) -> some View {
        modifier(AlurDetailSplit(dibuka: dibuka))
    }
}

private struct AlurDetailSplit: ViewModifier {
    @Environment(\.toastInduk) private var induk
    @Environment(\.modelContext) private var context
    @Binding var dibuka: Transaksi?
    @State private var dibuang: Transaksi?
    @State private var pesan: PesanToast?

    func body(content: Content) -> some View {
        content
            .navigationDestination(item: $dibuka) { t in
                DetailSplit(transaksi: t) {
                    dibuang = t
                    dibuka = nil
                }
                .onDisappear(perform: hapus)
                .environment(\.toastInduk, induk?.transaksi === t ? induk : ToastInduk(transaksi: t, tutup: { dibuka = nil }) { pesan = $0 })
            }
            .toast($pesan)
    }

    private func hapus() {
        guard let t = dibuang else { return }
        dibuang = nil
        do {
            try SplitBill.hapus(t, context)
            pesan = toastHapus("Split Bill dihapus", context) { pesan = $0 }
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }
}

struct DetailSplit: View {
    @Environment(\.dynamicTypeSize) private var ukuranHuruf
    @Environment(\.dismiss) private var tutup
    @Environment(\.modelContext) private var context
    @Query private var bagian: [BagianSplit]
    let transaksi: Transaksi
    let hapus: () -> Void
    @State private var orang: UUID?
    @State private var bukaNanti: Transaksi?
    @State private var dilihat: Transaksi?
    @State private var edit = false
    @State private var bagikan = false
    @State private var dialog = false
    @State private var pesan: PesanToast?

    var body: some View { SelamaAda(data: transaksi) { layar } }

    private var layar: some View {
        let split = SplitBill.ringkasan(transaksi, bagian)
        return HalamanIsian(transaksi.judul, kembali: { tutup() }) {
            if let split {
                kartu(split)
                KartuBaris {
                    let teman = split.orang.filter { !$0.saya }
                    ForEach(teman) { o in
                        Button { orang = o.id } label: { baris(o, pemisah: o.id != teman.last?.id) }
                            .buttonStyle(.baris)
                    }
                }
                KartuBaris {
                    Button { dilihat = transaksi } label: { BarisIsian("Transaksi", nilai: transaksi.judul, pemisah: true) }
                        .buttonStyle(.baris)
                    BarisIsian(
                        "Bagian saya", nilai: Rupiah.teks(split.orang.first { $0.saya }?.nominal ?? 0), pemisah: false,
                        panah: false)
                }
            }
        } kanan: {
            TombolIkon(ikon: "edit", label: "Ubah Split Bill") { edit = true }
            TombolIkon(ikon: "trash", label: "Hapus Split Bill") {
                if split?.bisaDihapus == true {
                    dialog = true
                } else {
                    pesan = PesanToast("Sudah ada yang membayar, jadi split tidak bisa dihapus.", nada: .info)
                }
            }
        } aksi: {
            Button("Bagikan") { bagikan = true }.buttonStyle(.utama)
        }
        .navigationDestination(isPresented: $bagikan) { Bagikan(transaksi: transaksi) }
        .lapisan(dialog) {
            Dialog("Hapus Split Bill?", isi: "Transaksinya tetap ada.", bahaya: true) {
                Button("Batal") { dialog = false }.buttonStyle(.kedua)
                Button("Hapus") {
                    Getar.hapus()
                    hapus()
                }.buttonStyle(.utama)
            }
        }
        .lembar(tampil: Binding(get: { orang != nil }, set: { if !$0 { orang = nil } }), selesai: {
            dilihat = bukaNanti
            bukaNanti = nil
        }) {
            if let o = split?.orang.first(where: { $0.id == orang }) {
                LembarOrangSplit(transaksi: transaksi, orang: o) {
                    bukaNanti = $0
                    orang = nil
                } selesai: {
                    pesan = $0
                    orang = nil
                }
                .id(o.id)
            }
        }
        .navigationDestination(isPresented: $edit) { EditorSplit(transaksi: transaksi) { edit = false }.equatable() }
        .detailTransaksi($dilihat)
        // Split atau Transaksinya hilang dari layar di atasnya.
        .onAppear { if split == nil { tutup() } }
        .toast($pesan)
    }

    private func kartu(_ s: RingkasanSplit) -> some View {
        let kembali = s.sudahKembali - s.lebih
        let ikhlas = s.orang.filter { $0.status == .diikhlaskan }.reduce(0) { $0 + max(0, $1.nominal - $1.dibayar) }
        var keterangan = "\(Rupiah.teks(kembali)) dari \(Rupiah.teks(s.ditagih)) sudah kembali"
        if s.lebih > 0 { keterangan += ", lebih \(Rupiah.teks(s.lebih))" }
        if ikhlas > 0 { keterangan += " · \(Rupiah.teks(ikhlas)) diikhlaskan" }
        let rasio = min(1, CGFloat(kembali) / CGFloat(max(1, s.ditagih)))
        return VStack(alignment: .leading, spacing: Spasi.s8) {
            Text("Belum kembali").gaya(.label, Warna.teksOnPrimary)
            Text(Rupiah.teks(s.belumKembali)).gaya(.display, Warna.teksOnPrimary).nominalUtuh()
            GeometryReader { ruang in
                Warna.teksOnPrimary.frame(width: ruang.size.width * rasio).clipShape(.capsule)
            }
            .frame(height: 8)
            .background(Warna.kacaGelapIsi, in: .capsule)
            .accessibilityHidden(true)
            Text(keterangan.rpUtuh).gaya(.label, Warna.teksOnPrimary)
        }
        .padding(Spasi.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .permukaan(Warna.inverse, elevasi: .duaGelap)
        .accessibilityElement(children: .combine)
    }

    private func baris(_ o: OrangSplit, pemisah: Bool) -> some View {
        let sub =
            if o.dibayar == 0 {
                Rupiah.teks(o.nominal)
            } else if o.status == .lunas {
                [Rupiah.teks(o.nominal), o.pocket.map { $0.jenis == .tunai ? $0.nama : "Transfer ke \($0.nama)" }]
                    .compactMap { $0 }.joined(separator: " · ")
            } else {
                "Bayar \(Rupiah.teks(o.dibayar))"
            }
        return HStack(spacing: Spasi.s12) {
            Inisial(nama: o.nama)
            Tumpuk(jarak: Spasi.s8) {
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(o.nama).gaya(.bodyMedium)
                    Text(sub.rpUtuh).gaya(.label, Warna.teksSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                LencanaBagian(orang: o).modifier(LencanaUtuh())
            }
            Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary)
        }
        .padding(Spasi.s12)
        .overlay(alignment: .bottom) { if pemisah { Garis() } }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct LencanaBagian: View {
    let orang: OrangSplit

    var body: some View {
        switch orang.status {
        case .lunas: Lencana(teks: "Lunas", nada: .sukses)
        case .kurang: Lencana(teks: "Kurang \(Rupiah.teks(orang.sisa))".rpUtuh, nada: .peringatan)
        case .lebih: Lencana(teks: "Lebih \(Rupiah.teks(orang.dibayar - orang.nominal))".rpUtuh, nada: .sukses)
        case .belumBayar: abu("Belum bayar")
        case .diikhlaskan: abu("Diikhlaskan")
        case nil: EmptyView()
        }
    }

    private func abu(_ teks: String) -> some View {
        Text(teks).gaya(.label, Warna.teksSecondary)
            .padding(.horizontal, Spasi.s12)
            .frame(minHeight: 28)
            .background(Warna.subtle, in: .capsule)
    }
}

/// Lembar satu orang: pembayarannya, "Tandai Sudah Bayar", dan "Ikhlasin".
private struct LembarOrangSplit: View {
    private enum Tahap { case menu, tandai, pocket }

    @Environment(\.dynamicTypeSize) private var ukuranHuruf
    @Environment(\.modelContext) private var context
    @Query private var bagian: [BagianSplit]
    @Query private var kartu: [PerluDicek]
    @Query(filter: #Predicate<Pocket> { !$0.disembunyikan && !$0.dihapus }, sort: \Pocket.urutan) private var semuaPocket: [Pocket]
    let transaksi: Transaksi
    let orang: OrangSplit
    let buka: (Transaksi) -> Void
    let selesai: @MainActor (PesanToast?) -> Void
    @State private var tahap = Tahap.menu
    @State private var pocket: Pocket?

    private var pembayaran: [Transaksi] {
        let ids = Set(bagian.first { $0.id == orang.id }?.pembayaran ?? [])
        return transaksi.refund.filter { ids.contains($0.id) }.sorted { ($0.tanggal, $0.dibuat) > ($1.tanggal, $1.dibuat) }
    }

    /// Uang masuk atas nama orang ini yang belum dikonfirmasi.
    private var menunggu: Int {
        let ids = Set(bagian.first { $0.id == orang.id }?.pembayaran ?? [])
        return kartu.filter { ids.contains($0.id) }.reduce(0) { $0 + ($1.nominal ?? 0) }
    }

    private var judul: String {
        let keterangan =
            switch orang.status {
            case .lunas: "Lunas"
            case .kurang: "kurang \(Rupiah.teks(orang.sisa))"
            case .lebih: "lebih \(Rupiah.teks(orang.dibayar - orang.nominal))"
            default: Rupiah.teks(orang.nominal)
            }
        return "\(orang.nama) · \(keterangan)".rpUtuh
    }

    var body: some View {
        if tahap == .pocket {
            LembarPocket(judul: "Pocket Penerima", terpilih: pocket) {
                pocket = $0
                tahap = .tandai
            }
        } else {
            VStack(alignment: .leading, spacing: Spasi.s12) {
                Text(judul).gaya(.subtitle).accessibilityAddTraits(.isHeader)
                if tahap == .menu { menu } else { tandai }
            }
        }
    }

    @ViewBuilder private var menu: some View {
        let daftar = pembayaran
        if !daftar.isEmpty && orang.status != .diikhlaskan {
            KartuBaris {
                ForEach(daftar) { t in
                    Button { buka(t) } label: {
                        HStack(spacing: Spasi.s12) {
                            Tumpuk(jarak: Spasi.s8) {
                                VStack(alignment: .leading, spacing: Spasi.s2) {
                                    Text(Tanggal.tanpaHari(t.tanggal)).gaya(.body)
                                    Text(t.pocket?.nama ?? "–").gaya(.label, Warna.teksSecondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                Text(Rupiah.teks(t.nominal)).gaya(.bodyMedium).nominalUtuh()
                            }
                            Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary)
                        }
                        .padding(Spasi.s12)
                        .overlay(alignment: .bottom) { if t !== daftar.last { Garis() } }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.baris)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        if orang.status == .diikhlaskan {
            BarisMenu("kat-hand-coins", "Batal Ikhlasin", "Ditagih lagi") {
                jalankan("\(orang.nama) ditagih lagi") { try SplitBill.batalIkhlas(orang.id, context) }
            }
        } else if orang.sisa > 0 {
            BarisMenu("check", "Tandai Sudah Bayar", "Untuk tunai atau transfer yang tidak terbaca") {
                let terakhir = (try? RenzoStore.pengaturan(context))?.pocketTerakhir
                pocket = SplitBill.pocketBawaan(semuaPocket, terakhir: terakhir)
                tahap = .tandai
            }
            BarisMenu("kat-hand-coins", "Ikhlasin", "Tidak ditagih lagi, tetap tercatat") {
                jalankan("\(orang.nama) diikhlaskan") { try SplitBill.ikhlaskan(orang.id, context) }
            }
        }
    }

    @ViewBuilder private var tandai: some View {
        KartuBaris {
            Button { tahap = .pocket } label: {
                BarisIsian("Pocket", nilai: pocket?.nama ?? "Pilih Pocket", pemisah: false, kosong: pocket == nil)
            }
            .buttonStyle(.baris)
        }
        if let pocket {
            Text("Saldo \(pocket.nama) bertambah \(Rupiah.teks(orang.sisa)).".rpUtuh).gaya(.body, Warna.teksSecondary)
        }
        if menunggu > 0 {
            Banner(
                "",
                pesan: "\(Rupiah.teks(menunggu)) dari \(orang.nama) sudah masuk dan menunggu Konfirmasi. Cek dulu supaya tidak tercatat dua kali."
                    .rpUtuh, nada: .peringatan)
        }
        pasangan {
            Button("Batal") { tahap = .menu }.buttonStyle(.kedua)
            Button {
                guard let pocket else { return }
                do {
                    try SplitBill.tandaiSudahBayar(orang.id, ke: pocket, context)
                    Getar.tersimpan()
                    selesai(toastHapus("\(orang.nama) sudah bayar", context, tampil: selesai))
                } catch GalatCatat.pocketKosong {
                    // Pocket-nya baru saja dihapus: pilih lagi.
                    self.pocket = nil
                } catch {
                    selesai(PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya))
                }
            } label: {
                Text("Tandai Sudah Bayar").lineLimit(1).minimumScaleFactor(0.8)
            }
            .buttonStyle(.utama)
            .tunggu(pocket == nil ? "Pilih Pocket dulu." : nil)
        }
    }

    /// Berdampingan sama lebar; ditumpuk (`BarisTombol`) hanya di huruf sangat besar.
    @ViewBuilder private func pasangan(@ViewBuilder _ tombol: () -> some View) -> some View {
        if ukuranHuruf.isAccessibilitySize {
            BarisTombol { tombol() }
        } else {
            HStack(spacing: Spasi.s12) { tombol() }
        }
    }

    private func jalankan(_ pesan: String, _ kerja: () throws -> Void) {
        do {
            try kerja()
            selesai(PesanToast(pesan))
        } catch {
            selesai(PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya))
        }
    }
}
