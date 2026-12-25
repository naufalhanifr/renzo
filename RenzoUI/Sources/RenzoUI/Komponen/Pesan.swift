import SwiftUI

public struct Toast: View {
    let pesan: String
    let nada: Nada
    let aksi: AksiToast?

    public init(_ pesan: String, nada: Nada, aksi: AksiToast? = nil) {
        self.pesan = pesan
        self.nada = nada
        self.aksi = aksi
    }

    public var body: some View {
        HStack(spacing: Spasi.s12) {
            Image(ikon: "\(nada.ikon)20").foregroundStyle(nada.warna)
            Text(pesan).gaya(.label).frame(maxWidth: .infinity, alignment: .leading)
            if let aksi {
                Button(action: aksi.jalankan) {
                    Text(aksi.label).gaya(.labelMedium).frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Spasi.s16)
        // Tombol aksi setinggi 44 sudah memberi jaraknya sendiri.
        .padding(.vertical, aksi == nil ? Spasi.s12 : Spasi.s2)
        .frame(minHeight: 48)
        // Setinggi teksnya, juga bila induknya sempit: teks panjang tidak keluar dari kartunya.
        .fixedSize(horizontal: false, vertical: true)
        .permukaan(Warna.card, elevasi: .tiga)
        .accessibilityElement(children: .combine)
    }
}

public struct Banner: View {
    let judul: String
    let pesan: String
    let nada: Nada
    var radius = Radius.kartu
    var jarak: CGFloat = 13

    public init(_ judul: String, pesan: String, nada: Nada, radius: CGFloat = Radius.kartu, jarak: CGFloat = 13) {
        self.jarak = jarak
        self.judul = judul
        self.pesan = pesan
        self.nada = nada
        self.radius = radius
    }

    public var body: some View {
        HStack(alignment: .top, spacing: Spasi.s12) {
            Image(ikon: nada.ikon).foregroundStyle(nada.warna)
            VStack(alignment: .leading, spacing: Spasi.s2) {
                if !judul.isEmpty { Text(judul).gaya(.label, nada.warna) }
                Text(pesan).gaya(.label).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(jarak)
        .permukaan(nada.latar, radius: radius, garis: nada.warna)
        .accessibilityElement(children: .combine)
    }
}

public struct EmptyState: View {
    let ikon: String
    let judul: String
    let isi: String

    public init(ikon: String, judul: String, isi: String) {
        self.ikon = ikon
        self.judul = judul
        self.isi = isi
    }

    public var body: some View {
        VStack(spacing: Spasi.s12) {
            Ubin(ikon: ikon, ukuran: .kosong)
            VStack(spacing: Spasi.s8) {
                Text(judul).gaya(.subtitle)
                Text(isi).gaya(.body, Warna.teksSecondary)
            }
            .multilineTextAlignment(.center)
        }
        .padding(Spasi.s16)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .pudarMasuk()
    }
}

extension EmptyState {
    /// Di tengah `bagian` dari tinggi layar; isi yang lebih tinggi (huruf sangat besar) tetap utuh dan digulir.
    func setinggi(_ bagian: CGFloat) -> some View {
        ZStack {
            Color.clear.containerRelativeFrame(.vertical) { tinggi, _ in tinggi * bagian }
            fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Tombol di ujung kanan Toast.
public struct AksiToast: Equatable, Sendable {
    let label: String
    let jalankan: @MainActor @Sendable () -> Void
    private let id = UUID()

    public init(_ label: String, jalankan: @escaping @MainActor @Sendable () -> Void) {
        self.label = label
        self.jalankan = jalankan
    }

    public static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

/// Isi Toast yang sedang tampil.
public struct PesanToast: Equatable, Sendable {
    let teks: String
    let nada: Nada
    let aksi: AksiToast?

    public init(_ teks: String, nada: Nada = .sukses, aksi: AksiToast? = nil) {
        self.teks = teks
        self.nada = nada
        self.aksi = aksi
    }
}

extension View {
    /// Toast di atas layar, hilang sendiri atau diusap ke atas.
    public func toast(_ pesan: Binding<PesanToast?>) -> some View {
        modifier(TampilanToast(pesan: pesan))
    }
}

private struct TampilanToast: ViewModifier {
    @Binding var pesan: PesanToast?
    /// Usapan yang kurang jauh: kembali ke tempatnya dengan beranimasi.
    @GestureState(resetTransaction: Transaction(animation: .default)) private var geser: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var diam
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let isi = pesan {
                Toast(isi.teks, nada: isi.nada, aksi: isi.aksi)
                    .accessibilityAction(named: "Tutup") { pesan = nil }
                    .offset(y: geser)
                    .gesture(
                        DragGesture()
                            .updating($geser) { nilai, geser, _ in geser = min(0, nilai.translation.height) }
                            .onEnded { if $0.translation.height < -Spasi.s16 { pesan = nil } })
                    .padding(.horizontal, Spasi.s16)
                    .padding(.top, Spasi.s4)
                    .transition(diam ? .opacity : .move(edge: .top).combined(with: .opacity))
                    .task(id: isi) {
                        if isi.nada == .sukses { Getar.tersimpan() }
                        AccessibilityNotification.Announcement(isi.teks).post()
                        // 2,5 detik; dengan aksi atau teks lebih dari 50 huruf 5 detik, atau 10 dengan VoiceOver. Dicicil: waktu selagi utas utama sibuk (mis. sesudah impor besar) tidak
                        // ikut terhitung, supaya Toast tidak habis sebelum sempat tergambar.
                        for _ in 0..<(isi.aksi == nil && isi.teks.count <= 50 ? 25 : voiceOver ? 100 : 50) { try? await Task.sleep(for: .milliseconds(100)) }
                        if !Task.isCancelled { pesan = nil }
                    }
            }
        }
        .animation(.default, value: pesan)
    }
}
