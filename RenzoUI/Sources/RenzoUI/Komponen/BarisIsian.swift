import RenzoCore
import SwiftUI

/// Label di kiri, nilai di kanan, dan panah bila bisa diganti.
public struct BarisIsian: View {
    let label: String
    let nilai: String
    var menonjol = false
    var pemisah = false
    var panah = true
    var galat = false
    /// Untuk kartu snippet, yang tingginya dibatasi sistem.
    var ringkas = false
    /// Nilai yang tidak bisa diubah di form.
    var redup = false
    /// Isian belum dipilih ("Pilih …"): Text/Secondary, di app dan popup.
    var kosong = false
    /// Untuk kartu popup iOS: nilai mengecil, tidak turun ke baris kedua.
    var satuBaris = false
    /// Baris dropdown: panah ke bawah, berbalik selagi terbuka. `nil` berarti panah kanan.
    var terbuka: Bool?
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    public init(
        _ label: String, nilai: String, menonjol: Bool = false, pemisah: Bool = false, panah: Bool = true,
        galat: Bool = false, ringkas: Bool = false, redup: Bool = false, kosong: Bool = false, terbuka: Bool? = nil,
        satuBaris: Bool = false
    ) {
        self.kosong = kosong
        self.satuBaris = satuBaris
        self.terbuka = terbuka
        self.redup = redup
        self.ringkas = ringkas
        self.panah = panah
        self.galat = galat
        self.label = label
        self.nilai = nilai
        self.menonjol = menonjol
        self.pemisah = pemisah
    }

    public var body: some View {
        // Huruf sangat besar: nilai turun ke bawah label supaya kata tidak terpotong.
        let bertumpuk = ukuranHuruf.isAccessibilitySize
        let susunan = bertumpuk
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spasi.s2))
            : AnyLayout(HStackLayout(spacing: Spasi.s12))
        // Nominal di huruf sangat besar mengecil, supaya "Rp" tidak terpisah dari angkanya.
        let nominal = bertumpuk && nilai.drop { "+−-".contains($0) }.hasPrefix("Rp ")
        // Nilai seperti "26 Des · Rp 15.000.000": dua baris, mengecil sampai angkanya muat utuh.
        let bernominal = bertumpuk && !satuBaris && !nominal && nilai.contains("Rp\u{00a0}")
        HStack(spacing: Spasi.s12) {
            susunan {
                Text(label).gaya(.body, galat ? Warna.bahaya : Warna.teksSecondary)
                    .kataUtuh(label)
                    // Label mengambil lebarnya dulu; tanpa ini lebar dibagi dua dan label panjang patah.
                    .layoutPriority(1)
                Text(nilai)
                    .gaya(menonjol ? .bodyMedium : .body, redup || kosong ? Warna.teksSecondary : Warna.teksPrimary)
                    .multilineTextAlignment(bertumpuk ? .leading : .trailing)
                    .lineLimit(satuBaris || nominal ? 1 : bernominal ? 2 : nil)
                    .minimumScaleFactor(nominal || bernominal ? 0.4 : satuBaris ? 0.7 : 1)
                    // Tanpa ini tinggi minimum baris ikut mengecilkan teks yang sebenarnya muat.
                    .fixedSize(horizontal: false, vertical: satuBaris || nominal || bernominal)
                    .frame(maxWidth: .infinity, alignment: bertumpuk ? .leading : .trailing)
            }
            if let terbuka {
                Image(ikon: "chevronDown").foregroundStyle(terbuka ? Warna.ikonPrimary : Warna.ikonSecondary)
                    .rotationEffect(.degrees(terbuka ? 180 : 0))
                    .animation(Gerak.pudar, value: terbuka)
            } else if panah {
                Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary)
            }
        }
        .padding(.horizontal, menonjol ? 13 : Spasi.s12)
        .padding(.vertical, ringkas ? Spasi.s6 : menonjol ? 13 : Spasi.s12)
        .frame(minHeight: ringkas ? (menonjol ? 40 : 32) : menonjol ? 58 : 44)
        .overlay(alignment: .bottom) {
            if pemisah { Garis() }
        }
        .background {
            if menonjol {
                Color.clear.permukaan(Warna.subtle, radius: Radius.isi, garis: Warna.garisStrong)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Baris isian dengan dropdown di bawahnya.
public struct BarisPilih<Nilai: Hashable>: View {
    let label: String
    let pilihan: [Nilai]
    @Binding var nilai: Nilai
    let nama: (Nilai) -> String
    var pemisah = false
    @State private var buka = false
    @State private var baris = CGRect.zero

    public init(
        _ label: String, pilihan: [Nilai], nilai: Binding<Nilai>, pemisah: Bool = false,
        nama: @escaping (Nilai) -> String
    ) {
        self.label = label
        self.pilihan = pilihan
        _nilai = nilai
        self.pemisah = pemisah
        self.nama = nama
    }

    public var body: some View {
        Button { pasang(true) } label: {
            if label.isEmpty {
                // Tanpa label: hanya nilai dan panahnya, di ujung baris milik pemanggil.
                HStack(spacing: Spasi.s12) {
                    Text(nama(nilai)).gaya(.body)
                    Image(ikon: "chevronDown").foregroundStyle(buka ? Warna.ikonPrimary : Warna.ikonSecondary)
                        .rotationEffect(.degrees(buka ? 180 : 0))
                        .animation(Gerak.pudar, value: buka)
                }
                .padding(.horizontal, Spasi.s12)
                .frame(minHeight: 44)
                .contentShape(.rect)
            } else {
                BarisIsian(label, nilai: nama(nilai), pemisah: pemisah, terbuka: buka)
            }
        }
        .buttonStyle(.baris)
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { baris = $0 }
        .fullScreenCover(isPresented: $buka) {
            MenuPilih(baris: baris, pilihan: pilihan, terpilih: nilai, nama: nama, pilih: { nilai = $0 }) {
                pasang(false)
            }
            .presentationBackground(.clear)
        }
    }

    /// Cover-nya muncul dan hilang tanpa animasi; yang bergerak menunya.
    private func pasang(_ ya: Bool) {
        var tanpa = Transaction()
        tanpa.disablesAnimations = true
        withTransaction(tanpa) { buka = ya }
    }
}

/// Menu dropdown: tepi kanannya di tepi dalam kartu, membuka ke atas bila di bawah baris tidak cukup.
private struct MenuPilih<Nilai: Hashable>: View {
    let baris: CGRect
    let pilihan: [Nilai]
    let terpilih: Nilai
    let nama: (Nilai) -> String
    let pilih: (Nilai) -> Void
    let tutup: () -> Void
    @State private var tampak = false
    @State private var tinggi: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var diam
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    var body: some View {
        // Dibaca di luar `ignoresSafeArea`: menu tidak boleh naik ke bawah status bar.
        GeometryReader { aman in
            isi(tepiAtas: aman.safeAreaInsets.top)
        }
        .onAppear { withAnimation(Gerak.pudar) { tampak = true } }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, hilang)
    }

    private func isi(tepiAtas: CGFloat) -> some View {
        GeometryReader { layar in
            let penuh = min(tinggi, 290)
            // 96: area tombol bawah, yang tidak boleh tertutup menu.
            let bawah = layar.size.height - 96 - baris.maxY - Spasi.s4
            let atas = baris.minY - Spasi.s4 - tepiAtas
            // Ke bawah bila muat; kalau tidak, ke sisi yang lebih lega, dan isinya digulir.
            let keAtas = penuh > bawah && (penuh <= atas || atas > bawah)
            let muat = min(penuh, max(keAtas ? atas : bawah, 88))
            let sudut: Alignment = keAtas ? .bottomTrailing : .topTrailing
            ZStack(alignment: sudut) {
                Color.clear.contentShape(.rect)
                    .onTapGesture(perform: hilang)
                    .accessibilityHidden(true)
                if tampak {
                    daftar
                        // Huruf sangat besar: selebar layar, dan pilihan yang panjang turun baris.
                        .frame(width: ukuranHuruf.isAccessibilitySize ? layar.size.width - 2 * Spasi.s16 : nil)
                        .frame(height: tinggi == 0 ? 290 : muat)
                        .clipShape(.rect(cornerRadius: Radius.kartu))
                        .permukaan(Warna.card, radius: Radius.kartu, garis: Warna.garisStrong)
                        // Bayangan menu saja, bukan bayangan tiap barisnya.
                        .compositingGroup()
                        .shadow(color: .black.opacity(0.2), radius: 12, y: 8)
                        .padding(
                            .trailing,
                            ukuranHuruf.isAccessibilitySize ? Spasi.s16 : layar.size.width - baris.maxX + Spasi.s12)
                        .padding(
                            keAtas ? .bottom : .top,
                            keAtas ? layar.size.height - baris.minY + Spasi.s4 : baris.maxY + Spasi.s4)
                        .transition(
                            diam ? .opacity : .scale(scale: 0.97, anchor: UnitPoint(x: 1, y: keAtas ? 1 : 0))
                                .combined(with: .opacity))
                }
            }
            .frame(width: layar.size.width, height: layar.size.height, alignment: sudut)
        }
        .ignoresSafeArea()
    }

    private var daftar: some View {
        ScrollViewReader { gulir in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(pilihan, id: \.self) { item in
                        let dipilih = item == terpilih
                        Button {
                            Getar.pilih()
                            pilih(item)
                            hilang()
                        } label: {
                            Text(nama(item))
                                .gaya(dipilih ? .bodyMedium : .body)
                                .lineLimit(ukuranHuruf.isAccessibilitySize ? nil : 1)
                                .multilineTextAlignment(.trailing)
                                .padding(.leading, Spasi.s12)
                                .padding(.trailing, Spasi.s24)
                                .frame(maxWidth: .infinity, minHeight: 40, alignment: .trailing)
                                .background(dipilih ? Warna.subtle : .clear, in: .rect(cornerRadius: Radius.isi))
                                .padding(.vertical, Spasi.s2)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.baris)
                        .accessibilityAddTraits(dipilih ? .isSelected : [])
                        .id(item)
                    }
                }
                .padding(Spasi.s4)
                .frame(minWidth: 64)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { tinggi = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .fixedSize(horizontal: !ukuranHuruf.isAccessibilitySize, vertical: false)
            .task { gulir.scrollTo(terpilih, anchor: .center) }
        }
    }

    private func hilang() {
        withAnimation(Gerak.pudar) { tampak = false } completion: { tutup() }
    }
}

extension EnvironmentValues {
    /// Menggulir layar sampai isian dengan id ini terlihat. Diisi oleh `ikutKetikan`.
    @Entry fileprivate var gulirKeIsian: (UUID) -> Void = { _ in }
}

extension View {
    /// Dipasang di `ScrollView` berisi `BarisTeks`: nama yang turun ke baris kedua tidak tersembunyi di balik tombol.
    func ikutKetikan() -> some View {
        ScrollViewReader { gulir in environment(\.gulirKeIsian) { gulir.scrollTo($0) } }
    }
}

/// Baris isian yang diketik langsung di tempatnya.
public struct BarisTeks: View {
    let label: String
    let contoh: String
    @Binding var teks: String
    var angka = false
    var pemisah = false
    var galat = false
    /// Label VoiceOver, bila `label` yang terlihat dipakai juga oleh baris lain.
    var suara: String?
    @FocusState private var fokus: Bool
    @State private var id = UUID()
    @Environment(\.gulirKeIsian) private var gulirKeIsian
    @State private var lebarIsian: CGFloat = 0
    @State private var lebarTeks: CGFloat = 0
    /// Ukuran huruf `GayaTeks.body` mengikuti Dynamic Type.
    @ScaledMetric(relativeTo: .callout) private var badan: CGFloat = 16

    /// Nominal di huruf sangat besar mengecil sampai muat. `TextField` tidak mengecilkan hurufnya sendiri.
    private var huruf: Font {
        let ruang = lebarTeks + 4  // kursor
        guard angka, ukuranHuruf.isAccessibilitySize, lebarIsian > 0, ruang > lebarIsian else { return GayaTeks.body.font }
        return .custom("Outfit-Regular", fixedSize: badan * lebarIsian / ruang)
    }
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    public init(
        _ label: String, contoh: String, teks: Binding<String>, angka: Bool = false, pemisah: Bool = false,
        galat: Bool = false, suara: String? = nil
    ) {
        self.label = label
        self.contoh = contoh
        _teks = teks
        self.angka = angka
        self.pemisah = pemisah
        self.galat = galat
        self.suara = suara
    }

    public var body: some View {
        // Seperti `BarisIsian`: huruf aksesibilitas menumpuk, supaya label panjang tidak patah di tengah kata.
        let bertumpuk = ukuranHuruf.isAccessibilitySize
        let susunan = bertumpuk
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spasi.s2))
            : AnyLayout(HStackLayout(spacing: Spasi.s12))
        susunan {
            Text(label).gaya(.body, galat ? Warna.bahaya : Warna.teksSecondary).accessibilityHidden(true)
            // Judul panjang turun ke baris kedua, tidak tersembunyi di satu baris.
            ZStack(alignment: .topLeading) {
                // Contoh isian bawaan tidak bisa turun baris; di huruf sangat besar ia terpotong "…".
                if bertumpuk && teks.isEmpty {
                    Text(contoh).gaya(.body, Warna.teksTertiary).allowsHitTesting(false)
                }
                TextField(
                    "", text: $teks, prompt: bertumpuk ? nil : Text(contoh).foregroundStyle(Warna.teksTertiary),
                    axis: angka ? .horizontal : .vertical
                )
                    .lineLimit(1...2)
                    .font(huruf)
                    .gaya(.body)
                    .multilineTextAlignment(bertumpuk ? .leading : .trailing)
                    .keyboardType(angka ? .numberPad : .default)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($fokus)
                    .accessibilityLabel(suara ?? label)
                    .id(id)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { _ in ikuti() }
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { lebarIsian = $0 }
            .background {
                if angka {
                    Text(teks).gaya(.body).fixedSize().hidden()
                        .onGeometryChange(for: CGFloat.self, of: \.size.width) { lebarTeks = $0 }
                }
            }
        }
        .animation(Gerak.pudar, value: galat)
        .padding(Spasi.s12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .overlay(alignment: .bottom) {
            if pemisah { Garis() }
        }
        .contentShape(.rect)
        .onTapGesture {
            PenutupKeyboard.bersama.tahan()
            fokus = true
        }
        .onChange(of: fokus) { ikuti() }
        .onChange(of: teks) { lama, _ in
            ikuti()
            guard !angka else { return }
            // Isian bersumbu tegak menulis baris baru saat tombol selesai ditekan.
            if teks.contains(where: \.isNewline) {
                teks.selesaikanBaris(sebelumnya: lama)
                fokus = false
            }
            teks.batasiNama()
        }
    }

    /// Sesudah tata letaknya selesai, gulir seperlunya; isian yang sudah terlihat tidak bergerak.
    private func ikuti() {
        guard fokus else { return }
        Task { if fokus { gulirKeIsian(id) } }
    }
}

extension String {
    /// Baris baru dari tempelan menjadi satu spasi. Bila baris baru itu datang dari tombol selesai yang menimpa kata
    /// terpilih (hasilnya awal dan akhir teks lama dengan satu "\n" di antaranya), teks lama dikembalikan utuh.
    mutating func selesaikanBaris(sebelumnya lama: String) {
        let bagian = split(separator: "\n", omittingEmptySubsequences: false)
        if bagian.count == 2, lama.hasPrefix(bagian[0]), lama.hasSuffix(bagian[1]),
            bagian[0].count + bagian[1].count <= lama.count
        {
            self = lama
        } else {
            self = split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }.joined(separator: " ")
        }
    }

    /// Sama dengan batas nama dan judul di RenzoCore, supaya tidak terpotong diam-diam saat disimpan.
    mutating func batasiNama() {
        if count > 100 { self = String(prefix(100)) }
    }
}

/// Nominal rupiah yang diketik di baris isian.
public struct BarisNominal: View {
    let label: String
    @Binding var nilai: Int?
    var pemisah = false
    @State private var teks = ""

    public init(_ label: String, nilai: Binding<Int?>, pemisah: Bool = false) {
        self.label = label
        _nilai = nilai
        self.pemisah = pemisah
    }

    public var body: some View {
        BarisTeks(label, contoh: "Rp 0", teks: $teks, angka: true, pemisah: pemisah)
            .onChange(of: teks) { lama, _ in
                // Lebih dari 12 angka ditolak utuh (juga saat ditempel); dipotong berarti nominal yang salah.
                guard teks.filter(\.isNumber).count <= 12 else { return teks = lama }
                nilai = Int(teks.filter(\.isNumber))
                let rapi = nilai.map(Rupiah.teks) ?? ""
                if rapi != teks { teks = rapi }
            }
            .onAppear { teks = nilai.map(Rupiah.teks) ?? "" }
    }
}

/// Baris isian dengan sakelar.
struct BarisSakelar: View {
    let label: String
    @Binding var nyala: Bool

    init(_ label: String, nyala: Binding<Bool>) {
        self.label = label
        _nyala = nyala
    }

    var body: some View {
        Toggle(isOn: $nyala) { Text(label).gaya(.body, Warna.teksSecondary) }
            .tint(Warna.aksi)
            .padding(.horizontal, Spasi.s12)
            .frame(minHeight: 44)
    }
}

/// Garis pemisah di dalam kartu, menjorok 12.
struct Garis: View {
    var body: some View {
        Warna.pemisah.frame(height: 1).padding(.horizontal, Spasi.s12)
    }
}
