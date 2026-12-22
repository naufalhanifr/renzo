import SwiftUI

extension Image {
    /// Ikon dari `Ikon.xcassets`. Hiasan saja; label VoiceOver ditaruh di tombolnya.
    init(ikon: String) {
        self.init(decorative: ikon, bundle: .module)
    }
}

/// Arti sebuah pesan. Dipakai Toast dan Banner.
public enum Nada: Sendable {
    case sukses, info, peringatan, bahaya

    var warna: Color {
        switch self {
        case .sukses: Warna.sukses
        case .info: Warna.info
        case .peringatan: Warna.peringatan
        case .bahaya: Warna.bahaya
        }
    }

    var latar: Color {
        switch self {
        case .sukses: Warna.latarSukses
        case .info: Warna.latarInfo
        case .peringatan: Warna.latarPeringatan
        case .bahaya: Warna.latarBahaya
        }
    }

    var ikon: String {
        switch self {
        case .sukses: "success"
        case .info: "info"
        case .peringatan: "warning"
        case .bahaya: "danger"
        }
    }
}
