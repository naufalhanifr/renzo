import SwiftUI

/// `Langkah Timeline`: satu langkah panduan beserta gambarnya.
struct LangkahTimeline<Gambar: View>: View {
    let nomor: Int
    let teks: Text
    var terakhir = false
    let gambar: Gambar

    @Environment(\.dynamicTypeSize) private var ukuranHuruf

    init(_ nomor: Int, _ teks: Text, terakhir: Bool = false, @ViewBuilder gambar: () -> Gambar) {
        self.nomor = nomor
        self.teks = teks
        self.terakhir = terakhir
        self.gambar = gambar()
    }

    var body: some View {
        HStack(alignment: .top, spacing: Spasi.s12) {
            VStack(spacing: 0) {
                garis(tampil: nomor > 1).frame(height: 12)
                Text("\(nomor)")
                    .gaya(.labelMedium, Warna.teksOnPrimary)
                    .frame(width: 24, height: 24)
                    .background(Warna.inverse, in: .circle)
                garis(tampil: !terakhir)
            }
            .dynamicTypeSize(...DynamicTypeSize.large)
            // Huruf sangat besar: gambar di bawah teksnya, supaya kata tidak patah di kolom sempit.
            let susunan = ukuranHuruf.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spasi.s8))
                : AnyLayout(HStackLayout(alignment: .top, spacing: Spasi.s12))
            susunan {
                teks.gaya(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Spasi.s2)
                gambar.accessibilityHidden(true)
            }
            .padding(.vertical, Spasi.s12)
            .overlay(alignment: .bottom) {
                if !terakhir { Warna.pemisah.frame(height: 1) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func garis(tampil: Bool) -> some View {
        (tampil ? Warna.teksPrimary : .clear).frame(width: 1)
    }
}

/// Potongan layar iOS dari Figma.
private struct GambarIOS: View {
    let nama: String

    var body: some View {
        Image(decorative: nama, bundle: .module).resizable().frame(width: 128, height: 96)
            // Sudut PNG-nya berisi warna halaman Figma, lebih gelap dari halaman app.
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .circular))
    }
}

/// Gambar layar Add Shortcut, digambar sendiri karena nama shortcut-nya berbeda tiap panduan.
private struct GambarTambahShortcut: View {
    let nama: String

    var body: some View {
        VStack(spacing: Spasi.s2) {
            Text("Shortcuts").gaya(.labelMedium, Warna.teksSecondary)
            baris(nama)
            baris("Add Shortcut").overlay {
                RoundedRectangle(cornerRadius: 6).strokeBorder(Warna.pemasukan, lineWidth: 2)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .padding(Spasi.s6)
        .frame(width: 128, height: 96)
        .background(Warna.subtle, in: .rect(cornerRadius: 16))
        .dynamicTypeSize(.large)
    }

    private func baris(_ teks: String) -> some View {
        HStack {
            Text(teks).gaya(.label)
            Spacer(minLength: Spasi.s4)
            Text("›").gaya(.label, Warna.teksSecondary)
        }
        .padding(.horizontal, Spasi.s6)
        .frame(height: 22)
        .background(Warna.card, in: .rect(cornerRadius: 6))
    }
}

private func tebal(_ teks: String) -> Text { Text(teks).font(GayaTeks.labelMedium.font) }

/// Langkah memasang shortcut utama. Dipakai pembukaan dan More.
struct LangkahShortcuts: View {
    /// Nama app-nya sudah tertulis di atas langkah ini.
    var adaDaftar = false

    var body: some View {
        let pilih = adaDaftar ? "app di daftar atas" : "bank atau e-wallet"
        VStack(spacing: 0) {
            LangkahTimeline(1, Text("Ketuk \(tebal("Tambah Shortcut")), pilih \(tebal("Shortcuts")), lalu ketuk \(tebal("Add Shortcut")).")) {
                GambarTambahShortcut(nama: "Catat Renzo")
            }
            LangkahTimeline(
                2, Text("Ketuk \(tebal("Edit")), ketuk \(tebal("App")), lalu pilih \(pilih). Tambah lainnya lewat \(tebal("+"))."))
            {
                GambarIOS(nama: "panduanShortcutApp")
            }
            LangkahTimeline(
                3, Text("Ketuk \(tebal("panahnya")), lalu nyalakan \(tebal("Enabled")) atau \(tebal("Automation"))."),
                terakhir: true
            ) { GambarIOS(nama: "panduanShortcutAktif") }
            Text("Kalau iPhone minta izin memotret layar, izinkan. Tanpa izin itu, transaksinya tetap masuk Perlu Dicek.")
                .gaya(.body, Warna.teksSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Spasi.s12)
        }
    }
}

/// Baris "Shortcuts" di layar iOS, digambar sendiri.
private struct GambarShortcuts: View {
    var body: some View {
        Text("Shortcuts").gaya(.label)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spasi.s6)
            .frame(height: 36)
            .background(Warna.card, in: .rect(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Warna.pemasukan, lineWidth: 2) }
            .padding(Spasi.s6)
            .frame(width: 128, height: 96)
            .background(Warna.subtle, in: .rect(cornerRadius: 16))
            .dynamicTypeSize(.large)
    }
}

/// Langkah menyalakan Automation di halaman "Notifikasi Belum Masuk?".
struct LangkahAutomation: View {
    var body: some View {
        VStack(spacing: 0) {
            LangkahTimeline(1, Text("Buka Catat Renzo, ketuk Edit, ketuk App, lalu centang app bank kamu.")) {
                GambarIOS(nama: "panduanShortcutApp")
            }
            LangkahTimeline(2, Text("Ketuk panahnya, lalu nyalakan Enabled atau Automation."), terakhir: true) {
                GambarIOS(nama: "panduanShortcutAktif")
            }
        }
    }
}

/// Langkah menambah app ke "Catat Renzo" yang sudah terpasang.
struct LangkahAppLain: View {
    var body: some View {
        VStack(spacing: 0) {
            LangkahTimeline(1, Text("Buka \(tebal("Shortcuts")), buka \(tebal("Catat Renzo")), lalu ketuk \(tebal("Edit")).")) {
                GambarShortcuts()
            }
            LangkahTimeline(2, Text("Ketuk \(tebal("+")), lalu pilih app-mu."), terakhir: true) {
                GambarIOS(nama: "panduanShortcutApp")
            }
        }
    }
}

/// Langkah memasang Back Tap. Dipakai pembukaan dan More.
struct LangkahBackTap: View {
    var body: some View {
        VStack(spacing: 0) {
            LangkahTimeline(1, Text("Ketuk \(tebal("Tambah Shortcut")), pilih \(tebal("Shortcuts")), lalu ketuk \(tebal("Add Shortcut")).")) {
                GambarTambahShortcut(nama: "Baca Layar Renzo")
            }
            LangkahTimeline(2, Text("Buka \(tebal("Settings")), \(tebal("Accessibility")), lalu ketuk \(tebal("Touch")).")) {
                GambarIOS(nama: "panduanBackTap1")
            }
            LangkahTimeline(3, Text("Geser ke bawah, ketuk \(tebal("Back Tap")).")) {
                GambarIOS(nama: "panduanBackTap2")
            }
            LangkahTimeline(4, Text("Pilih \(tebal("Double Tap")) atau \(tebal("Triple Tap")).")) {
                GambarIOS(nama: "panduanBackTap3")
            }
            LangkahTimeline(5, Text("Ketuk \(tebal("Shortcuts")), lalu pilih \(tebal("Baca Layar Renzo"))."), terakhir: true) {
                GambarIOS(nama: "panduanBackTap4")
            }
        }
    }
}
