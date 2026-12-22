public enum Rupiah {
    /// Batas atas satu nominal, supaya penjumlahan saldo dan total tidak luber.
    public static let maksimum = 999_999_999_999  // 12 digit

    /// `Rp 45.000`, `−Rp 45.000`.
    public static func teks(_ nominal: Int) -> String {
        (nominal < 0 ? "−" : "") + "Rp " + ribuan(nominal.magnitude)
    }

    /// Tanpa "Rp" supaya bisa dipakai di kalender: `784rb`, `−1,5jt`, `12jt`. `desimal: 2` memberi `1,15jt`.
    public static func ringkas(_ nominal: Int, desimal: Int = 1) -> String {
        let tanda = nominal < 0 ? "−" : ""
        let n = nominal.magnitude
        if n < 1_000 { return tanda + String(n) }
        let ribu = (n + 500) / 1_000
        if ribu < 1_000 { return tanda + "\(ribu)rb" }

        let skala: UInt = desimal >= 2 ? 100 : 10
        let satuan = 1_000_000 / skala
        let bulat = (n + satuan / 2) / satuan
        var pecahan = String(bulat % skala)
        pecahan = String(repeating: "0", count: String(skala).count - 1 - pecahan.count) + pecahan
        while pecahan.hasSuffix("0") { pecahan.removeLast() }
        return tanda + ribuan(bulat / skala) + (pecahan.isEmpty ? "" : "," + pecahan) + "jt"
    }

    private static func ribuan(_ n: UInt) -> String {
        var hasil = ""
        for (i, angka) in String(n).reversed().enumerated() {
            if i > 0, i.isMultiple(of: 3) { hasil.append(".") }
            hasil.append(angka)
        }
        return String(hasil.reversed())
    }
}
