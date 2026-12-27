import Foundation
import SwiftData

// Split Bill (skema 2). Tersambung ke Transaksi lewat UUID, supaya model lama tidak berubah sama sekali.

/// Bagian satu orang. Sebuah Transaksi punya split bila ada barisnya.
@Model public final class BagianSplit {
    @Attribute(.unique) public var id: UUID
    public var transaksi: UUID
    public var nama: String
    public var nominal: Int
    /// Bagian pemilik: tidak ditagih.
    public var saya: Bool
    public var urutan: Int
    public var diikhlaskan: Bool
    public var dibuat: Date
    /// Id Transaksi Refund yang membayarnya. Id yang barisnya tidak ada diabaikan.
    public var pembayaran: [UUID] = []

    public init(transaksi: UUID, nama: String, nominal: Int, saya: Bool, urutan: Int) {
        id = UUID()
        self.transaksi = transaksi
        self.nama = nama
        self.nominal = nominal
        self.saya = saya
        self.urutan = urutan
        diikhlaskan = false
        dibuat = .now
    }
}

/// Daftar pesanan "Dari Struk", supaya bisa dibuka dan dibagi ulang.
@Model public final class StrukSplit {
    @Attribute(.unique) public var transaksi: UUID
    /// JSON.
    public var pesanan: Data

    public init(transaksi: UUID, pesanan: Data) {
        self.transaksi = transaksi
        self.pesanan = pesanan
    }
}
