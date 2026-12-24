import Foundation
import SwiftData

@testable import RenzoCore

/// Popup yang langsung dijawab "Konfirmasi", untuk yang dulu tercatat sendiri. Catatannya diberi jejak seperti
/// catatan otomatis versi 4b5be55, yang masih ada di HP pemilik, supaya aturan penggabungan untuk data itu tetap
/// teruji. Yang dulu lewat kartu atau Perlu dicek tidak disentuh.
/// `tercatat` hanya buatan tes ini: Renzo sendiri tidak lagi mencatat tanpa Konfirmasi.
enum HasilUji {
    case tercatat(Transaksi, menggantikan: UUID?)
    case butuhKartu(PerluDicek)
    case perluDicek(PerluDicek)
}

@MainActor func catatLaluSetujui(
    _ hasil: HasilBaca, judul: String, isi: String, app: String, _ context: ModelContext
) throws -> [HasilUji] {
    let chat = ["Gojek", "Shopee"].contains(app)
    func otomatis(_ t: Transaksi) { t.jejakOtomatis = t.jejakOtomatis.map { String($0.dropFirst("kartu\n".count)) } }
    return try Pencatat.catatOtomatis(hasil, judul: judul, isi: isi, app: app, context).flatMap {
        satu -> [HasilUji] in
        guard case .butuhKartu(let p) = satu else {
            if case .perluDicek(let p) = satu { return [.perluDicek(p)] }
            return []
        }
        let asli: [HasilUji] = [.butuhKartu(p)]
        guard p.jenis != .transfer else { return asli }
        let menggantikan = try Pencatat.akanDiganti(p, context) != nil
        guard
            bolehOtomatisLama(judul + "\n" + isi, app: app), p.pocket != nil,
            try Pencatat.mirip(p, context) == nil, try Pencatat.miripMenunggu(p, context) == nil,
            !(chat && menggantikan)
        else { return asli }
        if p.kategori?.bisaDipilih != true, p.jenis != .refund, p.jenis != .transfer {
            // Kategori tertebak tanpa sub: pemilik memilih sub pertamanya.
            p.kategori = try p.kategori?.subAktif.first
                ?? KelolaKategori.penampung(p.jenis == .pemasukan ? .pemasukan : .pengeluaran, context)
        }
        let t = try Pencatat.konfirmasi(p, context)
        otomatis(t)
        let biaya = try Pencatat.biayaTercatat(t, context)
        biaya.map(otomatis)
        try context.save()
        return [t, biaya].compactMap { $0 }.map { .tercatat($0, menggantikan: nil) }
    }
}

/// Pemilik memilih "Lainnya" di popup bila Kategorinya tidak tertebak, lalu Konfirmasi.
@discardableResult @MainActor func pilihLaluKonfirmasi(_ p: PerluDicek, _ context: ModelContext) throws -> Transaksi {
    try pilihLaluKonfirmasiGabung(p, context).transaksi
}

@discardableResult @MainActor func pilihLaluKonfirmasiGabung(_ p: PerluDicek, _ context: ModelContext) throws
    -> (transaksi: Transaksi, menggantikan: UUID?)
{
    if p.kategori?.bisaDipilih != true, p.jenis == .pengeluaran || p.jenis == .pemasukan {
        p.kategori = try KelolaKategori.penampung(p.jenis == .pemasukan ? .pemasukan : .pengeluaran, context)
    }
    return try Pencatat.konfirmasiGabung(p, context)
}

/// Transfer dari Gojek atau Shopee selalu lewat popup, walau kedua Pocket-nya jelas: dijawab "Konfirmasi".
@MainActor func setujuiTransfer(_ context: ModelContext) throws {
    for p in try context.fetch(FetchDescriptor<PerluDicek>()) where p.jenis == .transfer && p.pocket != nil && p.pocketTujuan != nil {
        try Pencatat.konfirmasi(p, context)
    }
}

/// Aturan catat otomatis versi 4b5be55, hanya untuk membuat data lama di tes. Renzo tidak memakainya lagi.
@MainActor private func bolehOtomatisLama(_ teks: String, app: String) -> Bool {
    // Sepanjang yang dibaca `Pembaca`; lebih dari itu lewat kartu.
    guard teks.unicodeScalars.count <= 1_000, let nama = AplikasiDidukung.cocokkan(app) else { return false }
    let utuh = Pembaca.rapikan(teks)
    // Ringkasan, pinjaman, dan ajakan membuka tautan tidak pernah otomatis.
    let tahan =
        #"\b(ringkasan|rekap|laporan|pinjaman|limit|plafon|pengajuan|persetujuan|approval|blokir|diblokir|percobaan)\b|\buntuk membayar\b|\btotal (pengeluaran|pemasukan)\b|\b(minggu|bulan|tahun) (ini|lalu)\b|\bpengeluaran (kamu|mu|anda)\b|\bbunga cicilan\b"#
        // Tawaran: belum terjadi.
        + #"|\b(siap|bisa|dapat|segera) (di|untuk |langsung )?(cair(kan)?|masuk|diterima|terima|disetujui)\b"#
        + #"|https?://|www\.|\b[a-z0-9-]+\.(com|id|co|ly|me|link|net|io|app|xyz|shop)\b|\b[a-z0-9-]+\.[a-z]{2,}/|\b(klik|click|tautan|klaim)\b|\btap (di sini|here|link)\b"#
    guard !utuh.memuat(tahan), !KelolaBills.pendaftaran(utuh) else { return false }
    let teks = KelolaBills.tanpaJanji(utuh)
    if utuh.memuat(KelolaBills.polaAutodebet), !KelolaBills.buktiBayar(teks) { return false }
    // Gojek dan Shopee: "dibayar", "diterima", atau "terkirim" saja belum berarti selesai.
    let selesai =
        #"\b(berhasil|sukses|successful)\b|\b(udah|sudah|telah) (kami |kamu )?(di|ter|me)?(bayar|kirim|terima|masuk|transfer|potong|debet|kembali)"#
    guard ["Gojek", "Shopee"].contains(AplikasiDidukung.cocokkan(app)) else {
        // Kata yang juga dipakai iklan hanya sah sekalimat dengan kata transaksi.
        let transaksi = #"\b(pembayaran|transfer|transaksi|dana|refund)\b"#
        let lemah = #"\b(disetujui|dipakai|kembali|terima(?! kasih)|cair)\b"#
        let sekalimat = #"(?:[^.!?\n]|\.(?=\d))*"#
        return teks.memuat(
            selesai + "|" + Pembaca.sudahJalan + #"|\b(diterima|terkirim)\b|\b(kamu|anda) terima (rp|idr) ?[\d.,]+ dari\b"#
                + #"|\b(telah|sudah|udah|didebet|didebit|dikredit|dipotong|terpotong|received|sent|paid|debited|credited|succeeded)\b"#
                + #"|\b(masuk|keluar|berkurang|bertambah|nambah|terisi|terpakai|mendarat|lunas|menerima|mengirim|dikirimi|nransfer|kembalikan)\b"#
                + #"|\bincoming transfer\b|\bbaru (saja|aja) (bayar|membayar|transfer|mentransfer|kirim|mengirim|terima|menerima|beli|membeli|belanja|tarik|setor|isi)\b"#
                + #"|\bkamu (belanja(?= rp)|bayar|jadi beli|(dapat|dapet) (bunga|rp ?[\d.,]+ dari))\b|\banda melakukan (pembelian|pembayaran)\b"#
                + #"|\b(transaksi|pembayaran|transfer) (debit|kredit)\b|(^|[.!?\n] *)(debit|kredit) (sebesar )?(rp|idr) ?\d|(^|\s)[+-] ?rp ?\d"#
                + "|" + transaksi + sekalimat + lemah + "|" + lemah + sekalimat + transaksi)
    }
    // "pak" dan "bu" hanya di awal kalimat: nama warung sering memuatnya.
    let chat =
        #"(^|[.!?] )(halo|hallo|hai|hi|dear|min|pak|bu)\b|\b(kak+|kakak|gan|sis|bang|mas|mbak|bro|om|tolong|aja|saya|sy|sdh|aku|chat|boss?|gue|gw|makasih|mohon|minta|blm)\b|\b(ya+|dong|kok)\b *([^\p{L}\p{N} ]|$)|\?|🙏"#
    return teks.memuat(selesai) && !teks.memuat(chat)
}
