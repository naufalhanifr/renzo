import Foundation
import RenzoCore
import SwiftData

/// Satu wadah data untuk layar dan App Intents, yang berjalan di proses yang sama.
@MainActor enum Penyimpanan {
    private static var tersimpan: ModelContainer?

    static func wadah() throws -> ModelContainer {
        if let tersimpan { return tersimpan }
        #if DEBUG
        let argumen = ProcessInfo.processInfo.arguments
        let sementara = argumen.contains("-contoh") || argumen.contains("-kosong")
        let baru = try RenzoStore.container(inMemory: sementara)
        if argumen.contains("-contoh") { try ContohData.isi(baru.mainContext) }
        #else
        let baru = try RenzoStore.container()
        #endif
        try RenzoStore.isiAwal(baru.mainContext)
        tersimpan = baru
        return baru
    }
}
