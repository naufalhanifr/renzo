import AppIntents
import RenzoCore
import RenzoUI
import SwiftData

/// Isian yang pilihannya tampil di dalam kartu snippet.
enum IsianPilihan: String, AppEnum {
    case kategori, subKategori, pocket, pocketTujuan, jenis, namaSendiri, orang

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Isian"
    static let caseDisplayRepresentations: [IsianPilihan: DisplayRepresentation] = [
        .kategori: "Kategori", .subKategori: "Sub Kategori", .pocket: "Pocket", .pocketTujuan: "Pocket tujuan", .jenis: "Jenis",
        .namaSendiri: "Nama sendiri", .orang: "Orang Split Bill",
    ]

    /// "Bukan Split Bill" di daftar orang, juga dengan id tetap.
    static let bukanSplit = UUID(uuid: (3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))

    /// Jawaban "Ini nama kamu sendiri?", juga dengan id tetap.
    static let pilihanSendiri: [(id: UUID, ya: Bool, nama: String)] = [
        (UUID(uuid: (2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)), true, "Ya"),
        (UUID(uuid: (2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2)), false, "Bukan"),
    ]

    /// Daftar "Jenis" di popup. Id-nya tetap, karena tombol pilihan hanya membawa UUID.
    static let pilihanJenis: [(id: UUID, jenis: JenisTransaksi, nama: String)] = [
        (UUID(uuid: (1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)), .pengeluaran, "Pengeluaran"),
        (UUID(uuid: (1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2)), .pemasukan, "Pemasukan"),
        (UUID(uuid: (1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 3)), .transfer, "Transfer"),
    ]
}

/// "Ubah di Renzo": popup ditutup, Renzo terbuka di kartu Konfirmasi transaksi yang sama. Hanya id yang dibawa; isian
/// yang sudah diganti di popup sudah tersimpan.
struct UbahDiRenzoIntent: AppIntent {
    static let title: LocalizedStringResource = "Ubah di Renzo"
    static let isDiscoverable = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let supportedModes: IntentModes = .foreground(.immediate)

    /// Yang dipindah ke Renzo: popup-nya berakhir tanpa kabar "Perlu dicek".
    @MainActor static var dipindah: Set<String> = []

    @Parameter(title: "Hasil baca") var id: String
    /// Dari baris Nama: Renzo langsung membuka "Ubah Nama".
    @Parameter(title: "Ubah Nama", default: false) var ubahNama: Bool

    init() {}
    init(id: String, ubahNama: Bool = false) {
        self.id = id
        self.ubahNama = ubahNama
    }

    @MainActor func perform() async throws -> some IntentResult {
        guard let uuid = UUID(uuidString: id) else { return .result() }
        Self.dipindah.insert(id)
        BukaPilihanIntent.tutup(id)
        KabarDiketuk.bersama.buka(kartu: uuid, ubahNama: ubahNama)
        tutupKartu?()
        return .result()
    }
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
    /// Kategori teratas popup ini, dihitung sekali supaya urutannya tidak berubah selagi tampil.
    @MainActor static var mungkin: [String: [UUID]] = [:]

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
            // Tombol kartu lama bisa membawa Pocket yang sudah dihapus.
            hasil.pocket = try context.fetch(FetchDescriptor<Pocket>()).first { $0.id == dipilih && !$0.dihapus }
            try Pencatat.isiDariBills(hasil, context)
            if hasil.jenis == .transfer, hasil.pocketTujuan == nil { BukaPilihanIntent.minta(.pocketTujuan, id) }
        case .pocketTujuan:
            hasil.pocketTujuan = try context.fetch(FetchDescriptor<Pocket>()).first { $0.id == dipilih && !$0.dihapus }
        case .jenis:
            guard let baru = IsianPilihan.pilihanJenis.first(where: { $0.id == dipilih })?.jenis else { break }
            try Pencatat.ubahJenis(hasil, menjadi: baru, context)
            try Pencatat.isiDariBills(hasil, context)
            if try Kebiasaan.namaDitanyakan(hasil, context) != nil {
                BukaPilihanIntent.minta(.namaSendiri, id)
            } else {
                bukaSisiKosong(hasil)
            }
        case .namaSendiri:
            if let jawaban = IsianPilihan.pilihanSendiri.first(where: { $0.id == dipilih }) {
                try Kebiasaan.jawabNamaSendiri(hasil, ya: jawaban.ya, context)
                bukaSisiKosong(hasil)
            }
        case .orang:
            try SplitBill.pilihOrang(dipilih == IsianPilihan.bukanSplit ? nil : dipilih, untuk: hasil, context)
        case nil: break
        }
        try context.save()
        return .result()
    }

    /// Transfer baru: sisi yang kosong langsung membuka daftarnya.
    @MainActor private func bukaSisiKosong(_ hasil: PerluDicek) {
        guard hasil.jenis == .transfer else { return }
        if hasil.pocket == nil { BukaPilihanIntent.minta(.pocket, id) }
        else if hasil.pocketTujuan == nil { BukaPilihanIntent.minta(.pocketTujuan, id) }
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
        guard let hasil = try cariHasilBaca(id, context), try Pencatat.tidakAdaDiRenzo(hasil, context) != nil
        else { return .result() }
        await KabarCatat.dilewati(context)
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
