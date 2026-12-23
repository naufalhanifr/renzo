/// Title Case untuk Judul yang dibuat Renzo. Teks yang diketik pemilik tidak dilewatkan ke sini.
public enum JudulOtomatis {
    private static let kecil: Set = ["di", "ke", "dari", "dan", "atau", "yang", "untuk", "dengan"]
    /// Merek dan singkatan dengan ejaannya sendiri.
    private static let tetap = Dictionary(
        uniqueKeysWithValues: [
            "PT", "CV", "UD", "TBK", "ATM", "SPBU", "PDAM", "PLN", "BPJS", "QRIS", "KAI", "MRT", "LRT", "KFC", "OVO",
            "DANA", "BCA", "BRI", "BNI", "BSI", "BTN", "SMBC", "BTPN", "OCTO", "GoPay", "ShopeePay", "LinkAja",
            "AstraPay", "myBCA", "blu", "wondr", "neobank",
        ].map { ($0.lowercased(), $0) })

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
