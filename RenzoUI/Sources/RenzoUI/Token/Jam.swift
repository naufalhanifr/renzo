import RenzoCore
import SwiftUI

/// Satu-satunya sumber waktu layar. Waktu yang disimpan diambil dari sini saat tombol diketuk.
public enum Jam {
    public static func sekarang() -> Date {
        #if DEBUG
        // Menguji ganti hari dan Periode: `geserJam` (detik) bisa diubah selagi app berjalan.
        let geser = UserDefaults.standard.double(forKey: "geserJam")
        let dasar = ProcessInfo.processInfo.arguments.contains("-contoh") ? ContohData.hariIni : .now
        return dasar.addingTimeInterval(geser)
        #else
        return .now
        #endif
    }
}

extension EnvironmentValues {
    /// Diperbarui app saat kembali aktif dan saat hari berganti.
    @Entry public var hariIni = Jam.sekarang()
}
