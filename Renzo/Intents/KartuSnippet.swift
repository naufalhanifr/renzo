import AppIntents
import RenzoCore
import RenzoUI
import SwiftData
import SwiftUI

/// Kartu konfirmasi di atas app lain. Sistem bisa memanggil `perform` berkali-kali, jadi hanya membaca data.
struct KartuSnippet: SnippetIntent {
    static let title: LocalizedStringResource = "Kartu konfirmasi Renzo"
    static let isDiscoverable = false

    @Parameter(title: "Hasil baca") var id: String

    init() {}
    init(id: UUID) { self.id = id.uuidString }

    @MainActor func perform() async throws -> some IntentResult & ShowsSnippetView {
        let context = try Penyimpanan.wadah().mainContext
        guard let hasil = try cariHasilBaca(id, context) else {
            let tersimpan = try cariTransaksi(id, context) != nil
            return .result(view: KabarKartu(tersimpan ? "Transaksi tersimpan" : "Dilewati"))
        }
        if NantiIntent.ditunda.contains(id) { return .result(view: KabarKartu("Masuk Perlu dicek")) }
        let mirip = try Pencatat.mirip(hasil, context)
        return .result(
            view: KartuKonfirmasi(
                nominal: hasil.nominal, jenis: hasil.jenis, judul: hasil.judul, kategori: hasil.kategori?.nama,
                pocket: hasil.pocket?.nama, tanggal: hasil.tanggal, pocketTujuan: hasil.pocketTujuan?.nama,
                pengeluaranAsal: hasil.refundDari.map { ($0.tanggal, $0.nominal) },
                mirip: mirip.map { ($0.judul, $0.nominal, $0.tanggal) }
            ) { aksi, label in
                switch aksi {
                case .konfirmasi, .bedaSimpan: Button(intent: KonfirmasiTransaksiIntent(id: id)) { label }
                case .samaLewati: Button(intent: LewatiIntent(id: id)) { label }
                case .nanti: Button(intent: NantiIntent(id: id)) { label }
                default: label
                }
            })
    }
}

private struct KabarKartu: View {
    let teks: String

    init(_ teks: String) { self.teks = teks }

    var body: some View {
        Text(teks)
            .gaya(.body)
            .frame(maxWidth: .infinity)
            .padding(Spasi.s16)
    }
}

@MainActor func cariHasilBaca(_ id: String, _ context: ModelContext) throws -> PerluDicek? {
    guard let id = UUID(uuidString: id) else { return nil }
    return try context.fetch(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.id == id })).first
}

@MainActor func cariTransaksi(_ id: String, _ context: ModelContext) throws -> Transaksi? {
    guard let id = UUID(uuidString: id) else { return nil }
    return try context.fetch(FetchDescriptor<Transaksi>(predicate: #Predicate { $0.id == id })).first
}
