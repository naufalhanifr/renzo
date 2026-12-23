import AVFoundation
import PhotosUI
import RenzoCore
import SwiftData
import SwiftUI

/// Isi "Catat manual" dari gambar yang nominalnya tidak terbaca.
struct IsiManual {
    let jenis: JenisTransaksi
    let pocket: Pocket?
    let kategori: Kategori?
    let judul: String
    let tanggal: Date
}

enum HasilGambar {
    case kartu(PerluDicek)
    /// `nil`: form kosong.
    case manual(IsiManual?)
    case sudahTercatat
}

/// "Scan struk" dan "Dari screenshot": ambil atau pilih gambar, baca, lalu serahkan hasilnya.
/// Gambar hanya ada di memori.
struct BacaGambar: View {
    private enum Tahap { case kamera, ditolak, membaca, gagal }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var tutup
    @Environment(\.openURL) private var buka
    let sumber: Sumber
    let selesai: (HasilGambar) -> Void
    @State private var tahap: Tahap
    @State private var item: PhotosPickerItem?
    @State private var foto: Data?
    @State private var galeri = false
    @State private var kamera = Kamera()

    /// `item`: screenshot yang sudah dipilih. Struk mulai dari kamera.
    init(_ sumber: Sumber, item: PhotosPickerItem? = nil, selesai: @escaping (HasilGambar) -> Void) {
        self.sumber = sumber
        self.selesai = selesai
        _item = State(initialValue: item)
        _tahap = State(initialValue: sumber == .struk ? .kamera : .membaca)
    }

    private var struk: Bool { sumber == .struk }

    var body: some View {
        VStack(spacing: 0) {
            HeaderHalaman(
                tahap == .membaca ? (struk ? "Membaca struk" : "Membaca screenshot")
                    : struk ? "Scan struk" : "Dari screenshot",
                kembali: { tutup() }) { EmptyView() }
            isi.frame(maxHeight: .infinity)
        }
        .sampaiDasar()
        .background(Warna.page)
        .photosPicker(isPresented: $galeri, selection: $item, matching: .images)
        .onChange(of: item) { if item != nil { tahap = .membaca } }
        .task(id: tahap) {
            if tahap == .membaca { await baca() }
            if tahap == .kamera { await nyalakan() }
        }
        .onDisappear { kamera.berhenti() }
    }

    @ViewBuilder private var isi: some View {
        switch tahap {
        case .kamera: bidik
        case .membaca: menunggu
        case .ditolak:
            kosong(
                "camera", "Kamera belum diizinkan", "Izinkan kamera di Settings, atau pilih foto dari galeri.",
                kiri: ("Pilih dari galeri", { galeri = true }),
                kanan: ("Buka Settings", { buka(URL(string: UIApplication.openSettingsURLString)!) }))
        case .gagal:
            kosong(
                "warning32", struk ? "Struk tidak terbaca" : "Screenshot tidak terbaca",
                struk
                    ? "Nominalnya tidak ketemu. Foto ulang, atau isi sendiri."
                    : "Nominalnya tidak ketemu. Pilih gambar lain, atau isi sendiri.",
                kiri: (struk ? "Foto ulang" : "Pilih gambar lain", {
                    (item, foto) = (nil, nil)
                    if struk { tahap = .kamera } else { galeri = true }
                }),
                kanan: ("Isi manual", { akhiri(.manual(nil)) }))
        }
    }

    private var bidik: some View {
        VStack(spacing: 0) {
            ZStack {
                Warna.inverse
                Pratinjau(sesi: kamera.sesi).accessibilityHidden(true)
                VStack(spacing: Spasi.s12) {
                    RoundedRectangle(cornerRadius: Radius.kartu)
                        .strokeBorder(.white, style: StrokeStyle(lineWidth: 2, dash: [12, 8]))
                        .aspectRatio(0.64, contentMode: .fit)
                        .accessibilityHidden(true)
                    Text("Taruh struk di dalam bingkai").gaya(.body, Warna.teksOnPrimary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 64)
                .padding(.vertical, Spasi.s24)
            }
            .clipShape(.rect(cornerRadius: Radius.lembar))
            .padding(.horizontal, Spasi.s16)
            .padding(.top, Spasi.s12)
            AreaBawah {
                Button("Pilih dari galeri") { galeri = true }.buttonStyle(.kedua)
                Button("Ambil foto") {
                    kamera.ambil { data in
                        guard let data else { return tahap = .gagal }
                        foto = data
                        tahap = .membaca
                    }
                }
                .buttonStyle(.utama)
                .disabled(!Kamera.ada)
            }
            .padding(.top, Spasi.s12)
        }
    }

    private var menunggu: some View {
        VStack(spacing: 0) {
            Text(
                struk
                    ? "Berjalan di HP-mu, tanpa internet. Foto struk dibuang setelah dibaca."
                    : "Mencari nominal, nama, tanggal, dan Pocket. Screenshot dibuang setelah dibaca."
            )
            .gaya(.body, Warna.teksSecondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Spasi.s24)
            .frame(maxHeight: .infinity)
            // Bentuk Kartu Konfirmasi yang akan muncul.
            Skeleton {
                VStack(alignment: .leading, spacing: Spasi.s12) {
                    Balok(lebar: 110)
                    Balok(lebar: 190, tinggi: 36)
                    Balok(lebar: 150, tinggi: 16)
                    ForEach(0..<3, id: \.self) { _ in
                        HStack {
                            Balok(lebar: 80)
                            Spacer()
                            Balok(lebar: 100)
                        }
                        .padding(.horizontal, Spasi.s12)
                        .frame(minHeight: 40)
                    }
                    Balok(tinggi: 48).padding(.top, Spasi.s24)
                }
                .padding(Spasi.s16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background {
                UnevenRoundedRectangle(topLeadingRadius: Radius.lembar, topTrailingRadius: Radius.lembar)
                    .fill(Warna.card).ignoresSafeArea()
            }
        }
    }

    private func kosong(
        _ ikon: String, _ judul: String, _ teks: String, kiri: (String, () -> Void), kanan: (String, () -> Void)
    ) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                EmptyState(ikon: ikon, judul: judul, isi: teks)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize)
            AreaBawah {
                Button(kiri.0, action: kiri.1).buttonStyle(.kedua)
                Button(kanan.0, action: kanan.1).buttonStyle(.utama)
            }
        }
    }

    private func nyalakan() async {
        guard await AVCaptureDevice.requestAccess(for: .video) else { return tahap = .ditolak }
        kamera.mulai()
    }

    private func baca() async {
        kamera.berhenti()
        var data = foto
        if data == nil { data = try? await item?.loadTransferable(type: Data.self) }
        var baris: [String] = []
        if let data { baris = (try? await PembacaGambar.baris(dari: data)) ?? [] }
        // Ditutup selagi membaca: jangan catat apa pun.
        guard !Task.isCancelled else { return }
        foto = nil
        guard let hasil = Pembaca.baca(baris: baris, diterima: .now) else { return tahap = .gagal }
        do {
            guard let p = try Pencatat.simpanDariGambar(hasil, baris: baris, sumber: sumber, context) else {
                return akhiri(.sudahTercatat)
            }
            guard p.nominal == nil else { return akhiri(.kartu(p)) }
            let isiManual = IsiManual(
                jenis: p.jenis, pocket: p.pocket, kategori: p.kategori, judul: p.judul, tanggal: p.tanggal)
            try Pencatat.lewati(p, context)
            akhiri(.manual(isiManual))
        } catch {
            tahap = .gagal
        }
    }

    private func akhiri(_ hasil: HasilGambar) {
        selesai(hasil)
        tutup()
    }
}

/// Kamera belakang untuk satu foto struk. Sesinya hanya disentuh dari antreannya sendiri.
private final class Kamera: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    static var ada: Bool { AVCaptureDevice.default(for: .video) != nil }

    let sesi = AVCaptureSession()
    private let keluaran = AVCapturePhotoOutput()
    private let antrean = DispatchQueue(label: "renzo.kamera")
    private var selesai: (@MainActor @Sendable (Data?) -> Void)?

    func mulai() {
        antrean.async { [self] in
            if sesi.inputs.isEmpty, let alat = AVCaptureDevice.default(for: .video),
               let masuk = try? AVCaptureDeviceInput(device: alat), sesi.canAddInput(masuk),
               sesi.canAddOutput(keluaran) {
                sesi.sessionPreset = .photo
                sesi.addInput(masuk)
                sesi.addOutput(keluaran)
            }
            if !sesi.inputs.isEmpty, !sesi.isRunning { sesi.startRunning() }
        }
    }

    func berhenti() {
        antrean.async { [self] in
            if sesi.isRunning { sesi.stopRunning() }
        }
    }

    func ambil(_ selesai: @escaping @MainActor @Sendable (Data?) -> Void) {
        antrean.async { [self] in
            guard sesi.isRunning, self.selesai == nil else { return }
            self.selesai = selesai
            keluaran.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        antrean.async { [self] in
            let lanjut = selesai
            selesai = nil
            Task { @MainActor in lanjut?(data) }
        }
    }
}

private struct Pratinjau: UIViewRepresentable {
    final class Tampilan: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    }

    let sesi: AVCaptureSession

    func makeUIView(context: Context) -> Tampilan {
        let tampilan = Tampilan()
        let lapisan = tampilan.layer as! AVCaptureVideoPreviewLayer
        lapisan.session = sesi
        lapisan.videoGravity = .resizeAspectFill
        return tampilan
    }

    func updateUIView(_ uiView: Tampilan, context: Context) {}
}
