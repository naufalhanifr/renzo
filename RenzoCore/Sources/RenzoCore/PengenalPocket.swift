import Foundation
import SwiftData

/// Ingatan nama kantong atau 4 angka terakhir rekening per app, dari pilihan pemilik di popup. Di `UserDefaults`,
/// jadi tidak ikut cadangan. Hanya pengenal itu yang disimpan; teks dan nomor rekening lengkap tidak.
public enum PengenalPocket {
    /// Diisi hanya oleh tes.
    @TaskLocal public static var suite: String?
    private static var simpan: UserDefaults { suite.flatMap { UserDefaults(suiteName: $0) } ?? .standard }

    private static let kunciIngatan = "pengenalPocket"
    private static let kunciMenunggu = "pengenalMenunggu"
    private static let kunciDilewati = "pengenalDilewati"
    private static let kunciLawan = "pengenalLawanMenunggu"

    /// app: pengenal: id Pocket.
    private static var ingatan: [String: [String: [String]]] {
        get { simpan.dictionary(forKey: kunciIngatan) as? [String: [String: [String]]] ?? [:] }
        set { simpan.set(newValue, forKey: kunciIngatan) }
    }

    /// id Perlu dicek: app, pengenal, dan apakah uangnya masuk.
    private static var menunggu: [String: [String]] {
        get { simpan.dictionary(forKey: kunciMenunggu) as? [String: [String]] ?? [:] }
        set { simpan.set(newValue, forKey: kunciMenunggu) }
    }

    /// app: pengenal yang pemiliknya bilang "Tidak Ada di Renzo".
    private static var dilewati: [String: [String]] {
        get { simpan.dictionary(forKey: kunciDilewati) as? [String: [String]] ?? [:] }
        set { simpan.set(newValue, forKey: kunciDilewati) }
    }

    private static func baku(_ app: String) -> String { AplikasiDidukung.cocokkan(app) ?? app }

    /// Tanpa nama kantong dan 4 angka: kabarnya bisa terbaca di layar kunci.
    public static let isiKabarDilewati =
        "Transaksi berikutnya dari sumber ini dilewati. Batalkan di More, Aplikasi Notifikasi."

    /// Untuk layar "Tidak Dicatat".
    public static func daftarDilewati() -> [(app: String, pengenal: String)] {
        dilewati.flatMap { app, isi in isi.map { (app, $0) } }.sorted { ($0.app, $0.pengenal) < ($1.app, $1.pengenal) }
    }

    /// "Catat Lagi": notifikasi berikutnya dari pengenal itu jadi popup lagi.
    public static func catatLagi(_ pengenal: String, app: String) { batalLewatkan(pengenal, app: app) }

    static func dilewatkan(_ pengenal: String, app: String) -> Bool { dilewati[baku(app)]?.contains(pengenal) == true }

    static func lewatkan(_ pengenal: String, app: String) {
        if !dilewatkan(pengenal, app: app) { dilewati[baku(app), default: []].append(pengenal) }
    }

    static func batalLewatkan(_ pengenal: String, app: String) { dilewati[baku(app)]?.removeAll { $0 == pengenal } }

    /// App itu disambungkan atau diatur ulang di Pocket: semua pengenalnya ditanya lagi.
    static func lupakanDilewati(app: String) { dilewati[baku(app)] = nil }

    /// Untuk Detail Pocket.
    public static func daftar(_ pocket: Pocket) -> [(app: String, pengenal: String)] {
        let id = pocket.id.uuidString
        return ingatan.flatMap { app, isi in isi.filter { $0.value.contains(id) }.map { (app, $0.key) } }
            .sorted { ($0.app, $0.pengenal) < ($1.app, $1.pengenal) }
    }

    public static func ingat(_ pengenal: String, app: String, _ pocket: Pocket) {
        let id = pocket.id.uuidString
        var semua = ingatan
        if semua[app]?[pengenal]?.contains(id) != true { semua[app, default: [:]][pengenal, default: []].append(id) }
        ingatan = semua
        batalLewatkan(pengenal, app: app)
    }

    public static func hapus(_ pengenal: String, app: String, _ pocket: Pocket) {
        var semua = ingatan
        semua[app]?[pengenal]?.removeAll { $0 == pocket.id.uuidString }
        ingatan = rapikan(semua)
        Urungan.terakhir = .pengenal(pengenal, app: app, pocket.id)
    }

    static func lupakan(_ pocket: UUID) {
        ingatan = rapikan(ingatan.mapValues { $0.mapValues { $0.filter { $0 != pocket.uuidString } } })
    }

    static func bersihkan() {
        simpan.removeObject(forKey: kunciIngatan)
        simpan.removeObject(forKey: kunciMenunggu)
        simpan.removeObject(forKey: kunciDilewati)
        simpan.removeObject(forKey: kunciLawan)
    }

    /// Pocket yang masih ada dan tampil untuk pengenal ini. Lebih dari satu berarti ditanya lagi.
    static func cocok(_ pengenal: String, app: String, _ context: ModelContext) throws -> [Pocket] {
        let id = Set(ingatan[app]?[pengenal] ?? [])
        guard !id.isEmpty else { return [] }
        return try context.fetch(FetchDescriptor<Pocket>()).filter { id.contains($0.id.uuidString) && !$0.disembunyikan }
    }

    /// Pocket tujuan dari pengenal di sisi penerima: hanya yang app-nya disebut teks, atau app yang sama.
    static func cocokLawan(_ pengenal: String, app: String, disebut: [String], _ context: ModelContext) throws -> [Pocket] {
        func sah(_ a: String) -> Bool {
            let kata = Set(NamaTeks.kata(a))
            return a == app || disebut.contains { !kata.isDisjoint(with: NamaTeks.kata($0)) }
        }
        let id = Set(ingatan.filter { sah($0.key) }.flatMap { $0.value[pengenal] ?? [] })
        guard !id.isEmpty else { return [] }
        return try context.fetch(FetchDescriptor<Pocket>()).filter { id.contains($0.id.uuidString) && !$0.disembunyikan }
    }

    static func tunggu(
        _ hasil: UUID, app: String, pengenal: String, masuk: Bool, lawan: String? = nil, _ context: ModelContext
    ) throws {
        // Baris yang sudah dilebur atau dibuang tidak perlu diingat lagi.
        let ada = Set(try context.fetch(FetchDescriptor<PerluDicek>()).map(\.id.uuidString))
        var semua = menunggu.filter { ada.contains($0.key) }
        semua[hasil.uuidString] = [app, pengenal, masuk ? "masuk" : "keluar"]
        menunggu = semua
        var tujuan = lawanMenunggu.filter { ada.contains($0.key) }
        tujuan[hasil.uuidString] = lawan.map { [app, $0] }
        lawanMenunggu = tujuan
    }

    /// id Perlu dicek Transfer antar kantong: app dan nama kantong tujuannya.
    private static var lawanMenunggu: [String: [String]] {
        get { simpan.dictionary(forKey: kunciLawan) as? [String: [String]] ?? [:] }
        set { simpan.set(newValue, forKey: kunciLawan) }
    }

    static func pindahKantong(_ hasil: UUID) -> Bool { lawanMenunggu[hasil.uuidString] != nil }

    static func selesaiLawan(_ hasil: UUID) -> (app: String, pengenal: String)? {
        var semua = lawanMenunggu
        guard let isi = semua.removeValue(forKey: hasil.uuidString), isi.count == 2 else { return nil }
        lawanMenunggu = semua
        return (isi[0], isi[1])
    }

    static func ditunggu(_ hasil: UUID) -> (app: String, pengenal: String, masuk: Bool)? {
        guard let isi = menunggu[hasil.uuidString], isi.count == 3 else { return nil }
        return (isi[0], isi[1], isi[2] == "masuk")
    }

    /// Mengambil dan membuang catatan tunggu milik satu hasil baca.
    @discardableResult
    static func selesai(_ hasil: UUID) -> (app: String, pengenal: String, masuk: Bool)? {
        var semua = menunggu
        guard let isi = semua.removeValue(forKey: hasil.uuidString), isi.count == 3 else { return nil }
        menunggu = semua
        return (isi[0], isi[1], isi[2] == "masuk")
    }

    private static func rapikan(_ semua: [String: [String: [String]]]) -> [String: [String: [String]]] {
        semua.mapValues { $0.filter { !$0.value.isEmpty } }.filter { !$0.value.isEmpty }
    }
}
