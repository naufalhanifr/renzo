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
    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    public init(
        _ label: String, nilai: String, menonjol: Bool = false, pemisah: Bool = false, panah: Bool = true,
        galat: Bool = false, ringkas: Bool = false, redup: Bool = false
    ) {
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
        HStack(spacing: Spasi.s12) {
            susunan {
                Text(label).gaya(.body, galat ? Warna.bahaya : Warna.teksSecondary)
                Text(nilai)
                    .gaya(menonjol ? .subtitleMedium : .body, redup ? Warna.teksSecondary : Warna.teksPrimary)
                    .multilineTextAlignment(bertumpuk ? .leading : .trailing)
                    .frame(maxWidth: .infinity, alignment: bertumpuk ? .leading : .trailing)
            }
            if panah { Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary) }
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

/// Baris isian yang membuka pemilih bawaan iOS.
public struct BarisPilih<Nilai: Hashable>: View {
    let label: String
    let pilihan: [Nilai]
    @Binding var nilai: Nilai
    let nama: (Nilai) -> String
    var pemisah = false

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
        Menu {
            Picker(label, selection: $nilai) {
                ForEach(pilihan, id: \.self) { Text(nama($0)).tag($0) }
            }
        } label: {
            BarisIsian(label, nilai: nama(nilai), pemisah: pemisah)
        }
        .buttonStyle(.baris)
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
    @FocusState private var fokus: Bool

    public init(
        _ label: String, contoh: String, teks: Binding<String>, angka: Bool = false, pemisah: Bool = false,
        galat: Bool = false
    ) {
        self.label = label
        self.contoh = contoh
        _teks = teks
        self.angka = angka
        self.pemisah = pemisah
        self.galat = galat
    }

    public var body: some View {
        HStack(spacing: Spasi.s12) {
            Text(label).gaya(.body, galat ? Warna.bahaya : Warna.teksSecondary).accessibilityHidden(true)
            TextField("", text: $teks, prompt: Text(contoh).foregroundStyle(Warna.teksTertiary))
                .gaya(.body)
                .multilineTextAlignment(.trailing)
                .keyboardType(angka ? .numberPad : .default)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($fokus)
                .accessibilityLabel(label)
        }
        .animation(Gerak.pudar, value: galat)
        .padding(Spasi.s12)
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) {
            if pemisah { Garis() }
        }
        .contentShape(.rect)
        .onTapGesture { fokus = true }
        .onChange(of: teks) { if !angka { teks.batasiNama() } }
    }
}

extension String {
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
