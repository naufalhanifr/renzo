import AppIntents
import Foundation
import RenzoCore
import SwiftData
import UIKit

@MainActor var kartuTampil = false
/// Tombol sistem yang sedang tampil, per hasil baca. Tulisannya tidak bisa berubah selama popup tampil, jadi banner
/// "Mirip" hanya boleh muncul bila tombolnya memang untuk "Mirip".
@MainActor var tombolTampil: [String: (mirip: Bool, ganti: Bool)] = [:]
/// Diisi selagi kartu tampil.
@MainActor var tutupKartu: (() -> Void)?
/// Shortcuts memutus sekitar 4 menit.
private let batasKartu = Duration.seconds(180)

/// HP terkunci: tidak ada popup, konfirmasi, maupun nominal di notifikasi.
@MainActor var hpTerkunci: Bool {
    !UIApplication.shared.isProtectedDataAvailable || terkunciSejak.map { $0.duration(to: .now) < jedaKunci } == true
}
/// iOS memberi tahu beberapa detik sebelum `isProtectedDataAvailable` berubah; selama jeda itu dianggap terkunci.
/// Berbatas waktu, karena yang dibuka lagi di jeda itu tidak pernah dikabarkan.
@MainActor private var terkunciSejak: ContinuousClock.Instant?
private let jedaKunci = Duration.seconds(15)

extension AppIntent {
    /// Kartu konfirmasi sistem untuk satu hasil baca, lalu mencatatnya bila pemilik setuju.
    @MainActor func tampilkanKartu(_ perluDicek: PerluDicek, _ context: ModelContext) async throws {
        // Sebelum popup: intent bisa diputus selagi popup tampil.
        await KabarCatat.ingatkanDicek(context)
        guard !perluDicek.belumPasti else { return }
        let id = perluDicek.id.uuidString
        let dariNotifikasi = perluDicek.sumber == .notifikasi
        let app = perluDicek.namaApp
        // App chat yang popup-nya baru saja ditutup: tanpa popup, satu notifikasi yang diperbarui jumlahnya.
        if dariNotifikasi, RemPopup.tahan(app: app) != nil {
            // Jumlah semua yang menunggu dari app itu, termasuk yang popup-nya sudah ditutup.
            let menunggu = try context.fetchCount(FetchDescriptor<PerluDicek>(predicate: #Predicate { $0.namaApp == app }))
            return await KabarCatat.direm(perluDicek, ke: menunggu)
        }
        // Kartu dari notifikasi yang berakhir tanpa tercatat (juga "Nanti", diusap, diputus iOS, atau tidak sempat
        // tampil) dikabarkan satu kali. "Sama, lewati" sudah menghapus hasil bacanya.
        func kabari(tampil: Bool) async {
            // Sedang diubah di Renzo: bukan popup yang dilewatkan.
            if UbahDiRenzoIntent.dipindah.remove(id) != nil { return }
            guard dariNotifikasi, let sisa = try? cariHasilBaca(id, context) else { return }
            if tampil { RemPopup.tutup(app: app) }
            await KabarCatat.perluDicek(sisa)
        }
        let tampil: Bool
        do { tampil = try await kartu(perluDicek, context) } catch {
            // Popup yang ditutup iOS karena HP dikunci bukan pilihan pemilik.
            await kabari(tampil: !hpTerkunci)
            await KabarCatat.ingatkanDicek(context)
            throw error
        }
        await kabari(tampil: tampil)
        await KabarCatat.ingatkanDicek(context)
    }

    /// `false` bila popup-nya tidak sempat ditampilkan.
    @MainActor private func kartu(_ perluDicek: PerluDicek, _ context: ModelContext) async throws -> Bool {
        // iOS menolak kartu kedua selagi yang pertama tampil; yang menyusul cukup menunggu di Perlu dicek.
        // Jenis yang belum pasti hanya bisa dipilih di Renzo, jadi tanpa kartu.
        guard !kartuTampil, !hpTerkunci else { return false }
        kartuTampil = true
        let id = perluDicek.id
        defer {
            kartuTampil = false
            tombolTampil[id.uuidString] = nil
            BukaPilihanIntent.tutup(id.uuidString)
            BukaPilihanIntent.mungkin[id.uuidString] = nil
        }
        // Satu batas untuk semua kemunculan, supaya intent selesai sebelum Shortcuts memutusnya.
        let selesai = ContinuousClock.now + batasKartu
        while true {
            guard let hasil = try cariHasilBaca(id.uuidString, context) else { return true }
            // Yang tertulis di tombol sistem tidak berubah selama popup tampil.
            func keadaan(_ p: PerluDicek) throws -> (mirip: Bool, ganti: Bool) {
                (
                    try Pencatat.mirip(p, context) != nil || Pencatat.miripMenunggu(p, context) != nil
                        || Pencatat.miripTanpaPilihan(p, context),
                    try Pencatat.nominalDiganti(p, context) != nil
                )
            }
            let tampil = try keadaan(hasil)
            tombolTampil[id.uuidString] = tampil
            guard try await tanya(id, mirip: tampil.mirip, ganti: tampil.ganti, sampai: selesai), !hpTerkunci else {
                // Hilang karena HP dikunci bukan pilihan pemilik: dianggap tidak tampil, rem tidak menyala.
                return !hpTerkunci
            }
            // Dibaca ulang: isinya bisa sudah diubah atau dilewati lewat kartu.
            guard let akhir = try cariHasilBaca(id.uuidString, context) else { return true }
            // Jadi Mirip selagi tampil: tombol yang ditekan tidak berarti "simpan", popup muncul lagi.
            guard try keadaan(akhir) == tampil else { continue }
            do {
                if tampil.ganti {
                    guard let transaksi = try Pencatat.gantiNominal(akhir, context) else { continue }
                    await KabarCatat.tercatat(transaksi, menggantikan: nil, context)
                    return true
                }
                let (transaksi, lama) = try Pencatat.konfirmasiGabung(akhir, context)
                await KabarCatat.tercatat(transaksi, menggantikan: lama, context)
                return true
            } catch let galat as GalatCatat {
                // Tombol iOS tidak bisa dinonaktifkan: yang belum lengkap tidak dicatat, popup muncul lagi di
                // daftar isian yang kosong.
                switch galat {
                case .kategoriKosong:
                    BukaPilihanIntent.minta(akhir.kategori == nil ? .kategori : .subKategori, id.uuidString)
                case .pocketKosong: BukaPilihanIntent.minta(.pocket, id.uuidString)
                case .pocketTujuanKosong: BukaPilihanIntent.minta(.pocketTujuan, id.uuidString)
                // Popup muncul lagi dengan "Mirip".
                case .pasanganBerubah, .miripBills: break
                case .pasanganTerikat: throw GalatKartu.pasanganTerikat
                default: throw GalatKartu.belumLengkap
                }
            }
        }
    }

    /// Satu kemunculan popup. `true` bila "Konfirmasi" ditekan.
    @MainActor private func tanya(_ id: UUID, mirip: Bool, ganti: Bool, sampai: ContinuousClock.Instant) async throws -> Bool {
        // "Nanti", kartu yang diusap, dan waktu habis melempar galat yang sama, jadi penolakan tidak boleh
        // menghapus apa pun: hasil bacanya tetap di Perlu dicek.
        // Kartu yang dibiarkan membuat Shortcuts melapor "Timed Out"; intent selesai sendiri sebelum itu.
        let (jawaban, kirim) = AsyncStream.makeStream(of: Result<Bool, Error>.self)
        let tanya = Task { @MainActor in
            do {
                try await requestConfirmation(
                    actionName: .custom(
                        acceptLabel: ganti ? "Sama, ganti" : mirip ? "Beda, simpan" : "Konfirmasi",
                        acceptAlternatives: [],
                        denyLabel: "Nanti", denyAlternatives: [], destructive: false),
                    snippetIntent: KartuSnippet(id: id))
                kirim.yield(.success(true))
            } catch { kirim.yield(.failure(error)) }
        }
        let batas = Task {
            try await Task.sleep(until: sampai, clock: .continuous)
            kirim.yield(.success(false))
        }
        defer { batas.cancel() }
        // HP dikunci selagi popup tampil: ditutup seperti waktu habis, dan isinya dikosongkan bila iOS membiarkannya.
        let kunci = Task { @MainActor in
            let dikunci = NotificationCenter.default.notifications(
                named: UIApplication.protectedDataWillBecomeUnavailableNotification)
            for await _ in dikunci.map({ _ in () }) {
                terkunciSejak = .now
                KartuSnippet.reload()
                kirim.yield(.success(false))
                break
            }
        }
        defer { kunci.cancel() }
        // Popup yang muncul di dalam jeda tidak kebagian pemberitahuan itu: diperiksa tiap detik.
        let periksa = Task { @MainActor in
            while !hpTerkunci { try await Task.sleep(for: .seconds(1)) }
            KartuSnippet.reload()
            kirim.yield(.success(false))
        }
        defer { periksa.cancel() }
        // Tombol sistem tidak bisa disembunyikan; sesudah "Sama, lewati" intent diakhiri supaya kartunya tutup.
        tutupKartu = {
            Task {
                try? await Task.sleep(for: .seconds(2))
                kirim.yield(.success(false))
            }
        }
        defer { tutupKartu = nil }
        var pertama = jawaban.makeAsyncIterator()
        let setuju = try await pertama.next()?.get() == true
        if !setuju { tanya.cancel() }
        return setuju
    }
}

enum GalatKartu: Error, CustomLocalizedStringResourceConvertible {
    case belumLengkap, pasanganTerikat, tidakTerbaca, sudahTercatat

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .belumLengkap: "Isinya belum lengkap. Buka Perlu dicek di Renzo untuk melengkapi."
        case .pasanganTerikat:
            "Catatan pertama punya Refund atau Bills, jadi tidak bisa digabung. Di Perlu dicek, ubah Jenisnya jadi Pemasukan atau Pengeluaran."
        case .tidakTerbaca: "Tidak ada transaksi yang terbaca di gambar ini."
        case .sudahTercatat: "Transaksi ini sudah tercatat."
        }
    }
}
