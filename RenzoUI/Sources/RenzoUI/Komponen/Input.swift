import SwiftUI

/// `Input` tipe Teks di Figma.
public struct Input: View {
    let label: String
    let contoh: String
    @Binding var nilai: String
    var galat: String?
    var tanpaLabel = false
    var langsungKetik = false

    @FocusState private var fokus: Bool
    @Environment(\.isEnabled) private var aktif

    public init(
        _ label: String, contoh: String = "", nilai: Binding<String>, galat: String? = nil, tanpaLabel: Bool = false,
        langsungKetik: Bool = false
    ) {
        self.langsungKetik = langsungKetik
        self.tanpaLabel = tanpaLabel
        self.label = label
        self.contoh = contoh
        _nilai = nilai
        self.galat = galat
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spasi.s6) {
            if !tanpaLabel {
                Text(label)
                    .gaya(.label, aktif ? Warna.teksSecondary : Warna.teksDisabled)
                    .accessibilityHidden(true)
            }
            TextField("", text: $nilai, prompt: Text(contoh).foregroundStyle(Warna.teksTertiary))
                .gaya(.body, aktif ? Warna.teksPrimary : Warna.teksDisabled)
                .focused($fokus)
                .onAppear { if langsungKetik { fokus = true } }
                .onChange(of: nilai) { nilai.batasiNama() }
                .padding(.horizontal, Spasi.s16)
                .frame(minHeight: 48)
                .permukaan(
                    aktif ? Warna.card : Warna.subtle,
                    garis: galat != nil ? Warna.bahaya : fokus ? Warna.garisFocus : Warna.garisStrong,
                    tebalGaris: galat != nil || fokus ? 2 : 1
                )
                .contentShape(.rect)
                .onTapGesture {
                    PenutupKeyboard.bersama.tahan()
                    fokus = true
                }
                .accessibilityLabel(label)
                .accessibilityHint(galat ?? "")
            if let galat {
                Text(galat).gaya(.label, Warna.bahaya).accessibilityHidden(true)
                    .transition(.opacity.animation(Gerak.pudar))
            }
        }
        .animation(Gerak.pudar, value: fokus)
        .geserGalat(galat)
        // `LembarIsian` menggulir ke kolom yang sedang diketik.
        .id(IsianFokus.Id(label: label))
        .preference(key: IsianFokus.self, value: fokus ? label : nil)
    }
}

struct IsianFokus: PreferenceKey {
    struct Id: Hashable { let label: String }
    static let defaultValue: String? = nil
    static func reduce(value: inout String?, nextValue: () -> String?) { value = value ?? nextValue() }
}
