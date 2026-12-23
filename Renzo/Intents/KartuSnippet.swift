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
            return .result(view: KabarKartu(tersimpan ? "Transaksi tersimpan" : "Dilewati. Tidak ada yang dicatat."))
        }
        // App dengan beberapa Pocket: kartunya terbuka di pilihan Pocket sampai sisinya terisi.
        for (isian, tujuan) in [(IsianPilihan.pocket, false), (.pocketTujuan, true)]
        where BukaPilihanIntent.terbuka[id] == nil && (tujuan ? hasil.pocketTujuan : hasil.pocket) == nil {
            if try Pencatat.pocketBoleh(untuk: hasil, tujuan: tujuan, context) != nil {
                BukaPilihanIntent.terbuka[id] = isian
            }
        }
        if let isian = BukaPilihanIntent.terbuka[id] {
            return .result(view: try daftarPilihan(isian, hasil, context))
        }
        let mirip = try Pencatat.mirip(hasil, context)
        return .result(
            view: KartuKonfirmasi(
                nominal: hasil.nominal, jenis: hasil.jenis, judul: hasil.judul, kategori: hasil.kategori?.nama,
                pocket: hasil.pocket?.nama, tanggal: hasil.tanggal, pocketTujuan: hasil.pocketTujuan?.nama,
                pengeluaranAsal: hasil.refundDari.map { ($0.tanggal, $0.nominal) },
                mirip: mirip.map { ($0.judul, $0.nominal, $0.tanggal) },
                menggantikan: try Pencatat.akanDiganti(hasil, context)?.judul, ringkas: true, tombolSistem: true
            ) { aksi, label in
                switch aksi {
                case .kategori: Button(intent: BukaPilihanIntent(id: id, isian: .kategori)) { label }
                case .pocket: Button(intent: BukaPilihanIntent(id: id, isian: .pocket)) { label }
                case .pocketTujuan: Button(intent: BukaPilihanIntent(id: id, isian: .pocketTujuan)) { label }
                case .samaLewati: Button(intent: LewatiIntent(id: id)) { label }
                // Tombol disediakan sistem di bawah kartu. Nominal, Judul, Tanggal, dan Pengeluaran asal tidak bisa
                // diisi di snippet, dan kartu sistem tidak bisa ditutup dari kode: ubahnya lewat Nanti, Perlu dicek.
                case .nominal, .judul, .tanggal, .pengeluaranAsal: Button(intent: DiamIntent()) { label }
                case .nanti, .konfirmasi, .bedaSimpan: label
                }
            })
    }

    @MainActor private func daftarPilihan(_ isian: IsianPilihan, _ hasil: PerluDicek, _ context: ModelContext) throws
        -> some View
    {
        let judul: String
        let pilihan: [(id: UUID, nama: String, ikon: String?)]
        let terpilih: UUID?
        let adaLain: Bool
        switch isian {
        case .kategori:
            let jenis: JenisKategori = hasil.jenis == .pemasukan ? .pemasukan : .pengeluaran
            terpilih = hasil.kategori?.id
            let semua = try context.fetch(FetchDescriptor<Kategori>()).filter { $0.jenis == jenis }
            let dipilih = DaftarPilihan.kategori(semua, terpilih: terpilih)
            (pilihan, adaLain) = (dipilih.isi.map { ($0.id, $0.nama, $0.ikon) }, dipilih.adaLain)
            judul = "Pilih Kategori"
        case .pocket, .pocketTujuan:
            let tujuan = isian == .pocketTujuan
            let kecuali = tujuan ? hasil.pocket?.id : hasil.jenis == .transfer ? hasil.pocketTujuan?.id : nil
            terpilih = tujuan ? hasil.pocketTujuan?.id : hasil.pocket?.id
            let semua = try (Pencatat.pocketBoleh(untuk: hasil, tujuan: tujuan, context)
                ?? context.fetch(FetchDescriptor<Pocket>()))
                .filter { !$0.disembunyikan && $0.id != kecuali }
            let dipilih = DaftarPilihan.pocket(semua, terpilih: terpilih)
            (pilihan, adaLain) = (dipilih.isi.map { ($0.id, $0.nama, nil) }, dipilih.adaLain)
            judul = "Pilih Pocket"
        }
        let lain = isian == .kategori ? "Kategori" : "Pocket"
        // Nominal dan judul tetap terlihat di atas daftar.
        let ringkasan = [hasil.nominal.map(Rupiah.teks), hasil.judul].compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: " · ")
        let catatan = [ringkasan, adaLain ? "\(lain) lain ada di Renzo, lewat Nanti." : ""].filter { !$0.isEmpty }
        return KartuPilihan(
            judul: judul, pilihan: pilihan, terpilih: terpilih,
            catatan: catatan.isEmpty ? nil : catatan.joined(separator: "\n")
        ) { dipilih, label in
            Button(intent: PilihIntent(id: id, pilihan: dipilih)) { label }
        }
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
