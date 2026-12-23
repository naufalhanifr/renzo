/// Title Case untuk Judul, yang dibuat Renzo maupun diketik pemilik. Nama Pocket, Kategori, dan sub tidak.
public enum JudulOtomatis {
    private static let kecil: Set = ["di", "ke", "dari", "dan", "atau", "yang", "untuk", "dengan", "per"]
    /// Merek dan singkatan dengan ejaannya sendiri.
    private static let tetap = Dictionary(
        uniqueKeysWithValues: [
            "PT", "CV", "UD", "TBK", "ATM", "SPBU", "PDAM", "PLN", "BPJS", "QRIS", "KAI", "MRT", "LRT", "KFC", "OVO",
            "DANA", "BCA", "BRI", "BNI", "BSI", "BTN", "SMBC", "BTPN", "OCTO", "GoPay", "ShopeePay", "LinkAja",
            "AstraPay", "myBCA", "blu", "wondr", "neobank",
        ].map { ($0.lowercased(), $0) })

    /// Judul yang diketik, saat Simpan. Yang tidak diubah dari `lama` dibiarkan.
    public static func ketikan(_ teks: String, lama: String? = nil) -> String {
        teks == lama ? teks : rapikan(teks)
    }

    /// "WARUNG SEDERHANA" dan "warung sederhana" menjadi "Warung Sederhana"; "GoPay" dan "iPhone" tetap.
    public static func rapikan(_ teks: String) -> String {
        let semuaBesar = !teks.contains(where: \.isLowercase)
        return teks.split(separator: " ").enumerated().map { urutan, potongan in
            let kata = String(potongan)
            let kunci = kata.lowercased()
            if urutan > 0, kecil.contains(kunci) { return kunci }
            // Huruf besar di tengah kata berarti ejaannya disengaja.
            if !semuaBesar, kata.dropFirst().contains(where: \.isUppercase) { return kata }
            if let merek = tetap[kunci] { return merek }
            guard let awal = kunci.firstIndex(where: \.isLetter) else { return kata }
            return kunci[..<awal] + kunci[awal].uppercased() + kunci[kunci.index(after: awal)...]
        }.joined(separator: " ")
    }
}
