import SwiftUI

/// `Dialog` Normal, atau dengan ikon bahaya. Hanya ditutup lewat tombolnya.
public struct Dialog<Aksi: View>: View {
    let judul: String
    let isi: String
    let aksi: Aksi
    var bahaya = false
    /// Tombol teks di bawah penjelasan; tidak menutup Dialog sendiri.
    var tautan: (label: String, aksi: () -> Void)?

    /// `aksi`: paling banyak dua tombol, tombol utama di kanan.
    public init(
        _ judul: String, isi: String, bahaya: Bool = false, tautan: (label: String, aksi: () -> Void)? = nil,
        @ViewBuilder aksi: () -> Aksi
    ) {
        self.tautan = tautan
        self.bahaya = bahaya
        self.judul = judul
        self.isi = isi
        self.aksi = aksi()
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Huruf sangat besar di layar kecil: penjelasannya digulir, tombolnya tetap terlihat.
            ViewThatFits(in: .vertical) {
                penjelasan
                ScrollView { penjelasan }
            }
            Warna.garisSubtle.frame(height: 1)
            BarisTombol { aksi }
                .padding([.horizontal, .bottom], Spasi.s16)
                .padding(.top, Spasi.s12)
        }
        .frame(maxWidth: 320)
        .permukaan(Warna.card, radius: Radius.lembar, elevasi: .tiga)
        .padding(.vertical, Spasi.s16)
    }

    private var penjelasan: some View {
        VStack(spacing: Spasi.s12) {
            if bahaya {
                Image(ikon: "danger")
                    .foregroundStyle(Warna.bahaya)
                    .frame(width: 48, height: 48)
                    .background(Warna.latarBahaya, in: .circle)
                    .accessibilityHidden(true)
            }
            VStack(spacing: Spasi.s8) {
                // Judulnya dibatasi, supaya kata panjang tidak patah di tengah pada huruf terbesar.
                Text(judul).gaya(.subtitle).accessibilityAddTraits(.isHeader)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                Text(isi).gaya(.body, Warna.teksSecondary)
            }
            .multilineTextAlignment(.center)
            if let tautan {
                Button(tautan.label, action: tautan.aksi).buttonStyle(.ketiga)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(Spasi.s16)
    }
}

extension View {
    /// Menaruh Dialog atau Kartu Konfirmasi di atas layar dengan latar gelap yang tidak bisa diketuk.
    public func lapisan<Isi: View>(
        _ tampil: Bool, letak: Alignment = .center, @ViewBuilder isi: () -> Isi
    ) -> some View {
        accessibilityHidden(tampil).overlay {
            ZStack(alignment: letak) {
                if tampil {
                    Warna.tirai.ignoresSafeArea().accessibilityHidden(true).transition(.opacity)
                        .onAppear { PenjagaGeser.bersama.tertutup += 1 }
                        .onDisappear { PenjagaGeser.bersama.tertutup -= 1 }
                    // Kartu di bawah menempel penuh ke kiri, kanan, dan bawah.
                    // `zIndex`: tanpa itu, yang sedang keluar digambar di belakang tirai.
                    // Kartu di bawah meluncur sebagai satu benda; tanpa grup, latar yang melewati area aman tertinggal.
                    if letak == .bottom {
                        isi().geometryGroup().compositingGroup().transition(.luncur).zIndex(1)
                    } else {
                        isi().padding(.horizontal, Spasi.s16).transition(.muncul(dari: 0.97)).zIndex(1)
                    }
                }
            }
            .accessibilityAddTraits(tampil ? .isModal : [])
            .animation(letak == .bottom && !UIAccessibility.isReduceMotionEnabled ? Gerak.pindah : Gerak.pudar, value: tampil)
        }
    }

    /// Lembar bawah setinggi isinya, dengan garis di tengah atas. Digeser atau diketuk di luar untuk menutup.
    public func bottomSheet<Isi: View>(tampil: Binding<Bool>, @ViewBuilder isi: @escaping () -> Isi) -> some View {
        lembar(tampil: tampil, isi: isi)
    }

    /// `selesai`: dipanggil sesudah lembarnya hilang dari layar.
    public func lembar<Isi: View>(
        tampil: Binding<Bool>, selesai: (() -> Void)? = nil, @ViewBuilder isi: @escaping () -> Isi
    ) -> some View {
        modifier(AlurLembar(nilai: Binding(get: { tampil.wrappedValue ? true : nil }, set: { tampil.wrappedValue = $0 != nil }), selesai: selesai) { _ in isi() })
    }

    public func lembar<Nilai: Equatable, Isi: View>(
        item: Binding<Nilai?>, @ViewBuilder isi: @escaping (Nilai) -> Isi
    ) -> some View {
        modifier(AlurLembar(nilai: item, selesai: nil, isi: isi))
    }
}

/// Lembar bawaan iOS 26 mengambang dengan celah di kiri, kanan, dan bawah, jadi lembar digambar sendiri di
/// atas `fullScreenCover` bening. Cover-nya muncul dan hilang tanpa animasi; yang bergerak panelnya.
private struct AlurLembar<Nilai: Equatable, Isi: View>: ViewModifier {
    @Binding var nilai: Nilai?
    let selesai: (() -> Void)?
    @ViewBuilder let isi: (Nilai) -> Isi

    @State private var terpasang = false
    /// Disimpan selama panel meluncur turun, saat `nilai` sudah `nil`.
    @State private var terakhir: Nilai?
    @State private var naik = false
    @State private var berisian = false
    @Environment(\.accessibilityReduceMotion) private var diam

    func body(content: Content) -> some View {
        content
            // Notifikasi diketuk: lembarnya menyingkir supaya layar tujuannya tampil, kecuali isiannya akan hilang.
            .onChange(of: KabarDiketuk.bersama.tujuan) { _, tujuan in
                if tujuan != nil, !berisian { nilai = nil }
            }
            .onChange(of: nilai, initial: true) {
                if let nilai {
                    terakhir = nilai
                    if terpasang {
                        withAnimation(diam ? Gerak.pudar : Gerak.pindah) { naik = true }
                    } else {
                        pasang(true)
                    }
                } else if terpasang {
                    withAnimation(diam ? Gerak.pudar : Gerak.pindah) {
                        naik = false
                    } completion: {
                        if nilai == nil { pasang(false) }
                    }
                }
            }
            .fullScreenCover(isPresented: $terpasang, onDismiss: selesai) {
                PanelLembar(naik: naik, tutup: { nilai = nil }) {
                    if let n = nilai ?? terakhir { isi(n) }
                }
                .onPreferenceChange(IsianBelumDisimpan.self) { berisian = $0 }
                .onDisappear { berisian = false }
                .onAppear { withAnimation(diam ? Gerak.pudar : Gerak.pindah) { naik = true } }
                .presentationBackground(.clear)
            }
    }

    private func pasang(_ ya: Bool) {
        var tanpa = Transaction()
        tanpa.disablesAnimations = true
        withTransaction(tanpa) { terpasang = ya }
    }
}

/// Lembar berisian boleh hampir penuh: saat keyboard terbuka ruangnya sempit.
struct LembarPenuh: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// `true`: ada isian di lembar ini yang hilang bila ditutup sendiri.
struct IsianBelumDisimpan: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension EnvironmentValues {
    /// Tinggi yang dimiliki lembar, supaya isi berdaftar tahu kapan layarnya pendek.
    @Entry var tinggiLayarLembar = CGFloat.infinity
}

/// Lembar setinggi isinya, menempel ke kiri, kanan, dan bawah.
private struct PanelLembar<Isi: View>: View {
    let naik: Bool
    let tutup: () -> Void
    @ViewBuilder let isi: Isi
    @State private var tinggi: CGFloat = 0
    @State private var berarea = false
    @State private var penuh = false
    @State private var abu = false
    @Environment(\.accessibilityReduceMotion) private var diam

    var body: some View {
        GeometryReader { layar in
            // Lembar bertombol boleh hampir penuh, supaya tombolnya tidak tergulir keluar layar.
            let batas = berarea || penuh ? layar.size.height - Spasi.s16 : layar.size.height * 0.85
            ZStack(alignment: .bottom) {
                Warna.tirai.opacity(naik ? 1 : 0).ignoresSafeArea()
                    .onTapGesture { if !PenutupKeyboard.bersama.tadiTerbuka { tutup() } }
                    .accessibilityHidden(true)
                if naik {
                    ScrollView {
                        isi
                            .environment(\.tinggiLayarLembar, layar.size.height)
                            .padding(.horizontal, Spasi.s16)
                            .padding(.bottom, berarea ? 0 : Spasi.s16)
                            .padding(.top, Spasi.s24)
                            .onGeometryChange(for: CGFloat.self, of: \.size.height) { tinggi = $0 }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height: min(tinggi, batas))
                    .background {
                        UnevenRoundedRectangle(topLeadingRadius: Radius.lembar, topTrailingRadius: Radius.lembar)
                            .fill(abu ? Warna.page : Warna.card).ignoresSafeArea()
                    }
                    .tarikTutup(latar: abu ? Warna.page : Warna.card, muat: tinggi <= batas, tutup: tutup)
                    .onPreferenceChange(AdaAreaBawah.self) { berarea = $0 }
                    .onPreferenceChange(LembarAbu.self) { abu = $0 }
                    .onPreferenceChange(LembarPenuh.self) { penuh = $0 }
                    .ignoresSafeArea(.container, edges: berarea ? .bottom : [])
                    .transition(.luncur)
                    // Tanpa ini, panel yang sedang turun digambar di belakang tirai.
                    .zIndex(1)
                }
            }
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, tutup)
    }
}

extension View {
    /// Garis di tengah atas, dan geser ke bawah untuk menutup. Isi perlu ruang 24 pt di atasnya untuk garisnya.
    /// `muat`: isinya tidak digulir, jadi bisa ditarik dari mana saja.
    func tarikTutup(latar: Color, muat: Bool = true, tutup: @escaping () -> Void) -> some View {
        modifier(TarikTutup(latar: latar, muat: muat, tutup: tutup))
    }
}

private struct TarikTutup: ViewModifier {
    let latar: Color
    let muat: Bool
    let tutup: () -> Void
    @State private var tarik: CGFloat = 0
    @State private var tergulir = false
    @Environment(\.accessibilityReduceMotion) private var diam

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                Capsule().fill(Warna.garisStrong).frame(width: 40, height: 4).padding(.top, Spasi.s8)
                    .frame(maxWidth: .infinity, minHeight: Spasi.s24, alignment: .top)
                    // Isi yang digulir lewat di belakang garis, tidak menimpanya.
                    .background(latar, in: UnevenRoundedRectangle(topLeadingRadius: Radius.lembar, topTrailingRadius: Radius.lembar))
                    .contentShape(.rect)
                    .gesture(geser)
                    .accessibilityHidden(true)
            }
            // Isi yang muat bisa ditarik dari mana saja; isi yang digulir hanya dari garisnya.
            .highPriorityGesture(geser, isEnabled: muat && !tergulir)
            .onPreferenceChange(DaftarTergulir.self) { tergulir = $0 }
            .offset(y: tarik)
    }

    private var geser: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { tarik = max(0, $0.translation.height) }
            .onEnded {
                if $0.translation.height > 80 || $0.predictedEndTranslation.height > 160 {
                    tutup()
                } else {
                    withAnimation(diam ? Gerak.pudar : Gerak.pindah) { tarik = 0 }
                }
            }
    }
}

/// Lembar berisi keypad berlatar abu, supaya tombol putihnya terlihat batasnya.
struct LembarAbu: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}
