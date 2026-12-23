import RenzoCore
import SwiftData

/// Naik tiap ada toast hapus baru: toast lama di layar lain tidak boleh mengembalikan penghapusan sebelumnya.
@MainActor private var nomorHapus = 0

/// Toast hapus dengan "Undo". Panggil tepat sesudah fungsi hapus Core, tanpa `await` di antaranya: salinannya diambil
/// di sini dan disimpan bersama toast. `tampil`: mengganti toast itu sesudah Undo. `sesudah`: menyusun lagi
/// Pengingat Bills.
@MainActor func toastHapus(
    _ teks: String, _ context: ModelContext, tampil: @escaping @MainActor (PesanToast?) -> Void,
    sesudah: @escaping @MainActor () -> Void = {}
) -> PesanToast {
    let urungan = Urungan.terakhir
    nomorHapus += 1
    let nomor = nomorHapus
    return PesanToast(
        teks, nada: .info,
        aksi: urungan.map { urungan in
            AksiToast("Undo") {
                guard nomor == nomorHapus else { return tampil(nil) }
                nomorHapus += 1
                do {
                    try urungan.kembalikan(context)
                    sesudah()
                    tampil(nil)
                } catch GalatUrungan.berubah {
                    tampil(PesanToast("Tidak bisa dikembalikan, datanya sudah berubah sejak dihapus.", nada: .bahaya))
                } catch {
                    tampil(PesanToast("Gagal menyimpan. Coba lagi.", nada: .bahaya))
                }
            }
        })
}
