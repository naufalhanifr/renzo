import Foundation
import SwiftData

@testable import RenzoCore

@MainActor private var tertahan: [ModelContainer] = []

/// Kontainer uji ditahan selama proses hidup, seperti di app. Bila dilepas di akhir tes, timer autosave SwiftData
/// masih menyala di main run loop dan menghentikan seluruh proses uji (signal 5).
@MainActor func wadahUji(url: URL? = nil) throws -> ModelContainer {
    let wadah = try RenzoStore.container(inMemory: url == nil, url: url)
    tertahan.append(wadah)
    return wadah
}
