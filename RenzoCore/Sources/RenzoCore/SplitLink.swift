import Foundation

/// Tujuan transfer yang ikut dibagikan. Hanya di `UserDefaults`: bukan di store, tidak ikut cadangan.
public struct TujuanTransfer: Codable, Equatable, Sendable {
    public var bank: String
    public var nomor: String
    public var atasNama: String
    public init(bank: String, nomor: String, atasNama: String) {
        (self.bank, self.nomor, self.atasNama) = (bank, nomor, atasNama)
    }

    private static let kunci = "tujuanTransfer"
    public static func tersimpan(_ di: UserDefaults = .standard) -> TujuanTransfer? {
        di.data(forKey: kunci).flatMap { try? JSONDecoder().decode(TujuanTransfer.self, from: $0) }
    }
    /// `nil` menghapusnya.
    public static func simpan(_ tujuan: TujuanTransfer?, _ di: UserDefaults = .standard) {
        di.set(tujuan.flatMap { try? JSONEncoder().encode($0) }, forKey: kunci)
    }
}

/// Link dan teks "Bagikan". Isinya dibawa sesudah `#`, yang tidak dikirim browser ke server. Halamannya di `web/s`,
/// dengan batas yang sama.
extension SplitBill {
    static let alamatLink = "https://renzo.evora-studio.com/s#1."
    public static let orangLinkMaksimum = 50

    private static func potong(_ teks: String, _ maks: Int) -> String {
        String(String.UnicodeScalarView(teks.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.prefix(maks)))
    }

    /// Orang pertama di link adalah yang bayar: nama depan "atas nama", atau "Yang bayar" bila tanpa tujuan.
    /// `nil` bila orangnya lebih dari `orangLinkMaksimum`.
    public static func tautan(_ r: RingkasanSplit, tujuan: TujuanTransfer?, dibuat: Date = .now) -> URL? {
        guard r.orang.count <= orangLinkMaksimum else { return nil }
        let pembayar = tujuan?.atasNama.split(separator: " ").first.map(String.init) ?? "Yang bayar"
        let urut = r.orang.filter(\.saya) + r.orang.filter { !$0.saya }
        let orang: [[Any]] = urut.map {
            [potong($0.saya ? pembayar : $0.nama, 40), $0.nominal, $0.dibayar, $0.status == .diikhlaskan ? 1 : 0]
        }
        let tanggal = Calendar.renzo.dateComponents([.year, .month, .day], from: r.transaksi.tanggal)
        let isi: [Any] = [
            potong(r.transaksi.judul, 100),
            String(format: "%04d-%02d-%02d", tanggal.year ?? 0, tanggal.month ?? 0, tanggal.day ?? 0),
            r.transaksi.nominal, Int(dibuat.timeIntervalSince1970) / 60, orang,
            tujuan.map { [potong($0.bank, 40), potong($0.nomor, 40), potong($0.atasNama, 60)] as Any } ?? NSNull(),
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: isi) else { return nil }
        let base = data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return URL(string: alamatLink + base)
    }

    /// Teks ringkas yang menyertai link.
    public static func teksBagikan(_ r: RingkasanSplit) -> String {
        let baris = r.orang.filter { !$0.saya }.map { o in
            let keadaan =
                switch o.status {
                case .lunas, .lebih: "lunas"
                case .kurang: "kurang \(Rupiah.teks(o.sisa))"
                case .diikhlaskan: "tidak ditagih"
                case .belumBayar, nil: Rupiah.teks(o.nominal)
                }
            return "\(o.nama): \(keadaan)"
        }
        return (["Split Bill \(r.transaksi.judul), \(Rupiah.teks(r.transaksi.nominal))"] + baris).joined(separator: "\n")
    }
}
