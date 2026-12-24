import AppIntents
import RenzoCore
import SwiftData

/// Isian yang pilihannya tampil di dalam kartu snippet.
enum IsianPilihan: String, AppEnum {
    case kategori, subKategori, pocket, pocketTujuan

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Isian"
    static let caseDisplayRepresentations: [IsianPilihan: DisplayRepresentation] = [
        .kategori: "Kategori", .subKategori: "Sub Kategori", .pocket: "Pocket", .pocketTujuan: "Pocket tujuan",
    ]
}

/// Mengganti isi kartu jadi daftar pilihan.
struct BukaPilihanIntent: AppIntent {
    static let title: LocalizedStringResource = "Ubah isian"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    /// Cukup di memori: bila proses berhenti, kartunya juga sudah tidak tampil.
    @MainActor static var terbuka: [String: IsianPilihan] = [:]
    /// Halaman daftar ("Lain"), dan yang dibuka karena Konfirmasi ditekan sebelum lengkap.
    @MainActor static var halaman: [String: Int] = [:]
    @MainActor static var diminta: Set<String> = []

    @MainActor static func minta(_ isian: IsianPilihan, _ id: String) {
        terbuka[id] = isian
        halaman[id] = 0
        diminta.insert(id)
    }

    @MainActor static func tutup(_ id: String) {
        terbuka[id] = nil
        halaman[id] = nil
        diminta.remove(id)
    }

    @Parameter(title: "Hasil baca") var id: String
    @Parameter(title: "Isian") var isian: IsianPilihan

    init() {}
    init(id: String, isian: IsianPilihan) {
        self.id = id
        self.isian = isian
    }

    @MainActor func perform() async throws -> some IntentResult {
        Self.tutup(id)
        Self.terbuka[id] = isian
        return .result()
    }
}

/// Halaman berikutnya dari daftar pilihan.
struct LainIntent: AppIntent {
    static let title: LocalizedStringResource = "Pilihan lain"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Hasil baca") var id: String

    init() {}
    init(id: String) { self.id = id }

    @MainActor func perform() async throws -> some IntentResult {
        BukaPilihanIntent.halaman[id, default: 0] += 1
        return .result()
    }
}

/// Memasang pilihan lalu kembali ke kartu. `pilihan` kosong berarti "Kembali".
struct PilihIntent: AppIntent {
    static let title: LocalizedStringResource = "Pilih"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Hasil baca") var id: String
    @Parameter(title: "Pilihan") var pilihan: String?

    init() {}
    init(id: String, pilihan: UUID?) {
        self.id = id
        self.pilihan = pilihan?.uuidString
    }

    @MainActor func perform() async throws -> some IntentResult {
        let isian = BukaPilihanIntent.terbuka[id]
        BukaPilihanIntent.tutup(id)
        let context = try Penyimpanan.wadah().mainContext
        guard let dipilih = pilihan.flatMap({ UUID(uuidString: $0) }), let hasil = try cariHasilBaca(id, context)
        else { return .result() }
        switch isian {
        case .kategori, .subKategori:
            if let kategori = try context.fetch(FetchDescriptor<Kategori>()).first(where: { $0.id == dipilih }) {
                try Pencatat.pilihKategori(kategori, untuk: hasil, context)
            }
        case .pocket:
            hasil.pocket = try context.fetch(FetchDescriptor<Pocket>()).first { $0.id == dipilih }
            try Pencatat.isiDariBills(hasil, context)
        case .pocketTujuan: hasil.pocketTujuan = try context.fetch(FetchDescriptor<Pocket>()).first { $0.id == dipilih }
        case nil: break
        }
        try context.save()
        return .result()
    }
}

/// Menahan ketukan di isian yang tidak bisa diubah; tanpa ini iOS meneruskannya ke baris di dekatnya.
struct DiamIntent: AppIntent {
    static let title: LocalizedStringResource = "Tanpa aksi"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult { .result() }
}

/// "Sama, lewati" di Mirip transaksi.
struct LewatiIntent: AppIntent {
    static let title: LocalizedStringResource = "Lewati transaksi"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Hasil baca") var id: String

    init() {}
    init(id: String) { self.id = id }

    @MainActor func perform() async throws -> some IntentResult {
        let context = try Penyimpanan.wadah().mainContext
        if let hasil = try cariHasilBaca(id, context) { try Pencatat.lewati(hasil, context) }
        tutupKartu?()
        return .result()
    }
}

/// "Tidak Ada di Renzo" di pemilih Pocket: kantong itu dilewati, juga di notifikasi berikutnya.
struct TidakAdaIntent: AppIntent {
    static let title: LocalizedStringResource = "Tidak ada di Renzo"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Hasil baca") var id: String

    init() {}
    init(id: String) { self.id = id }

    @MainActor func perform() async throws -> some IntentResult {
        BukaPilihanIntent.tutup(id)
        let context = try Penyimpanan.wadah().mainContext
        guard let hasil = try cariHasilBaca(id, context),
            let pengenal = try Pencatat.tidakAdaDiRenzo(hasil, context)
        else { return .result() }
        await KabarCatat.dilewati(pengenal)
        // Yang tersisa sebagai Pemasukan atau Pengeluaran tetap menunggu di popup yang sama.
        if try cariHasilBaca(id, context) == nil { tutupKartu?() }
        return .result()
    }
}

/// "Beda, simpan" di kartu saat tombol sistemnya "Sama, ganti".
struct BedaSimpanIntent: AppIntent {
    static let title: LocalizedStringResource = "Simpan sebagai transaksi lain"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Hasil baca") var id: String

    init() {}
    init(id: String) { self.id = id }

    @MainActor func perform() async throws -> some IntentResult {
        let context = try Penyimpanan.wadah().mainContext
        guard let hasil = try cariHasilBaca(id, context) else { return .result() }
        do {
            let (transaksi, lama) = try Pencatat.konfirmasiGabung(hasil, context)
            await KabarCatat.tercatat(transaksi, menggantikan: lama, context)
        } catch GalatCatat.kategoriKosong {
            BukaPilihanIntent.minta(hasil.kategori == nil ? .kategori : .subKategori, id)
            return .result()
        }
        tutupKartu?()
        return .result()
    }
}
