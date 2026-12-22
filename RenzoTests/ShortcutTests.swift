import Foundation
import Testing

@Test func shortcutIkutDiApp() {
    for nama in ["Catat Renzo", "Catat Renzo Lain", "Baca Layar Renzo"] {
        #expect(Bundle.main.url(forResource: nama, withExtension: "shortcut") != nil, "\(nama)")
    }
}
