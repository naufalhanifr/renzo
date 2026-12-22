import SwiftUI

public struct Toast: View {
    let pesan: String
    let nada: Nada

    public init(_ pesan: String, nada: Nada) {
        self.pesan = pesan
        self.nada = nada
    }

    public var body: some View {
        HStack(spacing: Spasi.s12) {
            Image(ikon: "\(nada.ikon)20").foregroundStyle(nada.warna)
            Text(pesan).gaya(.label).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Spasi.s16)
        .padding(.vertical, Spasi.s12)
        .frame(minHeight: 48)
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
                Text(judul).gaya(.label, nada.warna)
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

/// Isi Toast yang sedang tampil.
public struct PesanToast: Equatable, Sendable {
    let teks: String
    let nada: Nada

    public init(_ teks: String, nada: Nada = .sukses) {
        self.teks = teks
        self.nada = nada
    }
}

extension View {
    /// Toast di atas layar, hilang sendiri.
    public func toast(_ pesan: Binding<PesanToast?>) -> some View {
        overlay(alignment: .top) {
            if let isi = pesan.wrappedValue {
                Toast(isi.teks, nada: isi.nada)
                    .padding(.horizontal, Spasi.s16)
                    .padding(.top, Spasi.s4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: isi) {
                        if isi.nada == .sukses { Getar.tersimpan() }
                        AccessibilityNotification.Announcement(isi.teks).post()
                        // 2,5 detik, dicicil: waktu selagi utas utama sibuk (mis. sesudah impor besar) tidak
                        // ikut terhitung, supaya Toast tidak habis sebelum sempat tergambar.
                        for _ in 0..<25 { try? await Task.sleep(for: .milliseconds(100)) }
                        if !Task.isCancelled { pesan.wrappedValue = nil }
                    }
            }
        }
        .animation(.default, value: pesan.wrappedValue)
    }
}
