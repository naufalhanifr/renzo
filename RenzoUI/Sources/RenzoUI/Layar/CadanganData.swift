import RenzoCore
import SwiftData
import SwiftUI
import UserNotifications
import UniformTypeIdentifiers

/// File cadangan dan CSV sementara untuk lembar bagikan. Isinya tidak terenkripsi, jadi tidak boleh tertinggal.
public enum BerkasSementara {
    private static let folder = URL.temporaryDirectory.appending(path: "bagikan", directoryHint: .isDirectory)

    /// Juga dipanggil saat app dibuka, bila app tertutup selagi lembar bagikan tampil.
    public static func bersihkan() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// `selesai(true)` bila file benar-benar dikirim atau disimpan. File dihapus saat lembarnya ditutup.
    @MainActor static func bagikan(_ data: Data, ekstensi: String, selesai: @escaping (Bool) -> Void) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let tanggal = Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        let file = folder.appending(path: "Renzo \(tanggal).\(ekstensi)")
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var atas = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        while let lanjut = atas?.presentedViewController { atas = lanjut }
        let lembar = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        lembar.completionWithItemsHandler = { _, terkirim, _, _ in
            bersihkan()
            selesai(terkirim)
        }
        guard let atas else { return bersihkan() }
        atas.present(lembar, animated: true)
    }
}

/// "Cadangan data": ekspor, impor, dan CSV.
struct CadanganData: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @Environment(\.billsBerubah) private var billsBerubah
    @Query private var bagian: [BagianSplit]
    @State private var pilihFile = false
    /// Isi file yang menunggu konfirmasi.
    @State private var isiFile: Data?
    @State private var berjalan = false
    @State private var pesan: PesanToast?
    /// Penjelasan kenapa ekspor ditolak; di Dialog, karena terlalu panjang untuk dibaca sekilas.
    @State private var ditolak: String?

    var body: some View {
        HalamanIsian("Cadangan Data", kembali: { tutup() }) {
            Text(
                "Data disimpan di HP ini. Simpan juga file cadangan sendiri. Isinya bisa dibaca siapa pun yang punya file itu."
            )
            .gaya(.body, Warna.teksSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !bagian.isEmpty {
                Text("File ini memuat nama orang di Split Bill.")
                    .gaya(.body, Warna.teksSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            BarisTombol {
                Button { pilihFile = true } label: {
                    if berjalan { ProgressView() } else { Text("Impor cadangan") }
                }
                .buttonStyle(.kedua)
                .accessibilityLabel("Impor cadangan")
                .accessibilityValue(berjalan ? "Sedang berjalan" : "")
                Button("Ekspor cadangan", action: ekspor)
                .buttonStyle(.utama)
            }
            KartuBaris {
                baris("Ekspor CSV", "Untuk dibuka di spreadsheet") {
                    bagikan("csv", berhasil: nil) { try Cadangan.csv(context) }
                }
                if let berkas = RenzoStore.cadanganSebelumPembaruan(context.container) {
                    Warna.garisSubtle.frame(height: 1)
                    baris("Cadangan Sebelum Pembaruan", "Dihapus otomatis sesudah 30 hari") {
                        bagikan(Cadangan.ekstensi, berhasil: "File cadangan tersimpan") { try Data(contentsOf: berkas) }
                    }
                }
            }
        }
        .disabled(berjalan)
        .interactiveDismissDisabled(berjalan)
        .fileImporter(isPresented: $pilihFile, allowedContentTypes: [.data]) { hasil in
            if case .success(let url) = hasil { baca(url) }
        }
        .lapisan(isiFile != nil) {
            Dialog(
                "Impor Cadangan?",
                isi: "Semua data di Renzo sekarang diganti dan tidak bisa dibatalkan. Impor hanya file yang kamu buat sendiri.",
                tautan: ("Ekspor dulu", ekspor)
            ) {
                Button("Batal") { isiFile = nil }.buttonStyle(.kedua)
                Button("Impor", action: impor).buttonStyle(.utama)
            }
        }
        .lapisan(ditolak != nil) {
            Dialog("Cadangan Belum Dibuat", isi: ditolak ?? "", bahaya: true) {
                Button("Mengerti") { ditolak = nil }.buttonStyle(.utama)
            }
        }
        .toast($pesan)
    }

    private var gagal: PesanToast { PesanToast("Impor gagal. Data lama tidak berubah.", nada: .bahaya) }

    private func ekspor() {
        bagikan(Cadangan.ekstensi, berhasil: "File cadangan tersimpan") { try Cadangan.ekspor(context) }
    }

    private func baris(_ judul: String, _ keterangan: String, aksi: @escaping () -> Void) -> some View {
        Button(action: aksi) {
            HStack(spacing: Spasi.s12) {
                Ubin(ikon: "export", ukuran: .baris)
                VStack(alignment: .leading, spacing: Spasi.s2) {
                    Text(judul).gaya(.body)
                    Text(keterangan).gaya(.label, Warna.teksSecondary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(ikon: "chevronRight").foregroundStyle(Warna.ikonSecondary)
            }
            .padding(Spasi.s12)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.baris)
    }

    private func bagikan(_ ekstensi: String, berhasil: String?, _ isi: () throws -> Data) {
        do {
            try BerkasSementara.bagikan(isi(), ekstensi: ekstensi) { terkirim in
                if terkirim, let berhasil { pesan = PesanToast(berhasil) }
            }
        } catch let galat as GalatCadangan {
            ditolak = pesanEksporDitolak(galat)
        } catch {
            pesan = PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya)
        }
    }

    private func baca(_ url: URL) {
        let izin = url.startAccessingSecurityScopedResource()
        defer { if izin { url.stopAccessingSecurityScopedResource() } }
        // Ukuran diperiksa sebelum isinya dimuat ke memori.
        guard let ukuran = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              ukuran <= Cadangan.ukuranMaksimum, let data = try? Data(contentsOf: url)
        else { return pesan = gagal }
        isiFile = data
    }

    private func impor() {
        guard let data = isiFile else { return }
        isiFile = nil
        berjalan = true
        Task {
            // Beri satu kesempatan menggambar indikator; putarannya jalan sendiri selagi utas utama sibuk.
            // shortcut: impor di utas utama; pindahkan ke konteks latar bila layar lain perlu tetap hidup.
            try? await Task.sleep(for: .milliseconds(100))
            do {
                try Cadangan.impor(data, context)
                UNUserNotificationCenter.current().removeAllDeliveredNotifications()
                billsBerubah()
                pesan = PesanToast("Data berhasil diimpor")
            } catch {
                pesan = gagal
            }
            berjalan = false
        }
    }
}

/// Apa yang salah dan apa yang harus dilakukan. "Coba lagi" tidak dipakai: mengulang tidak mengubah apa pun.
func pesanEksporDitolak(_ galat: GalatCadangan) -> String {
    let lapor = "Datamu tetap ada. Jangan hapus Renzo, dan kabari pembuatnya."
    return switch galat {
    case .perluDicekPenuh:
        "Perlu Dicek lebih dari 5.000. Konfirmasi atau hapus sebagian, lalu ekspor lagi."
    case .terlaluBesar: "Datanya terlalu besar untuk satu file. \(lapor)"
    case .rusak, .versiTidakDikenal: "Ada catatan yang tidak cocok satu sama lain. \(lapor)"
    }
}
