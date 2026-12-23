import RealityKit
import SwiftUI

/// Huruf R ikon app, diekstrusi: berputar di sumbu tegak (12 detik per putaran) dan bisa diputar dengan jari.
struct LogoBerputar: View {
    @Environment(\.accessibilityReduceMotion) private var diam
    @Environment(\.scenePhase) private var fase
    @State private var putaran = Putaran()

    var body: some View {
        RealityView { isi in
            isi.camera = .virtual
            await putaran.susun(&isi)
        }
        .background {
            ZStack(alignment: .bottom) {
                EllipticalGradient(
                    colors: [
                        Color(red: 59 / 255, green: 60 / 255, blue: 64 / 255),
                        Color(red: 38 / 255, green: 39 / 255, blue: 42 / 255),
                        Color(red: 18 / 255, green: 18 / 255, blue: 21 / 255),
                    ], endRadiusFraction: 0.625)
                Ellipse().fill(.black.opacity(0.6)).frame(width: 130, height: 16).blur(radius: 8).padding(.bottom, 12)
            }
        }
        .frame(height: 208)
        .clipShape(.rect(cornerRadius: Radius.kartu))
        .contentShape(.rect)
        .gesture(GeserDatar(geser: putaran.geser, lepas: putaran.lepas))
        .onChange(of: diam, initial: true) { putaran.diam = diam }
        .onChange(of: fase, initial: true) { putaran.aktif = fase == .active }
        .accessibilityElement()
        .accessibilityLabel("Logo Renzo")
        .accessibilityAddTraits(.isImage)
    }
}

/// Geser yang hanya mulai bila arahnya mendatar. `DragGesture` menahan gulir halaman untuk arah mana pun.
private struct GeserDatar: UIGestureRecognizerRepresentable {
    let geser: (CGFloat) -> Void
    let lepas: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Arah { Arah() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pengenal = UIPanGestureRecognizer()
        pengenal.delegate = context.coordinator
        return pengenal
    }

    func handleUIGestureRecognizerAction(_ pengenal: UIPanGestureRecognizer, context: Context) {
        switch pengenal.state {
        case .began, .changed: geser(pengenal.translation(in: pengenal.view).x)
        default: lepas()
        }
    }

    final class Arah: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ pengenal: UIGestureRecognizer) -> Bool {
            guard let laju = (pengenal as? UIPanGestureRecognizer)?.velocity(in: pengenal.view) else { return false }
            return abs(laju.x) > abs(laju.y)
        }
    }
}

@MainActor private final class Putaran {
    var diam = false
    var aktif = true
    /// Sudut awal: sisi kanan dan bawah terlihat, seperti gambar diam di desain. Juga sudut saat Reduce Motion.
    private var sudut: Float = -0.35
    /// `translation.width` terakhir selama jari menempel.
    private var jari: CGFloat?
    private let logo = Entity()
    private var langganan: EventSubscription?

    func geser(_ x: CGFloat) {
        sudut += Float(x - (jari ?? 0)) * 0.012
        jari = x
        pasang()
    }

    func lepas() { jari = nil }

    private func pasang() {
        logo.orientation = simd_quatf(angle: -0.1, axis: [1, 0, 0]) * simd_quatf(angle: sudut, axis: [0, 1, 0])
    }

    func susun(_ isi: inout RealityViewCameraContent) async {
        var bentuk = MeshResource.ShapeExtrusionOptions()
        bentuk.extrusionMethod = .linear(depth: 0.2)
        bentuk.chamferRadius = 0.015
        bentuk.boundaryResolution = .uniformSegmentsPerSpan(segmentCount: 24)
        bentuk.materialAssignment = .init(front: 0, back: 0, extrusion: 1, frontChamfer: 0, backChamfer: 0)
        if let mesh = try? await MeshResource(extruding: Self.huruf, extrusionOptions: bentuk) {
            logo.components.set(
                ModelComponent(
                    mesh: mesh,
                    materials: [
                        SimpleMaterial(color: UIColor(white: 0.92, alpha: 1), roughness: 0.4, isMetallic: false),
                        SimpleMaterial(color: UIColor(white: 0.6, alpha: 1), roughness: 0.5, isMetallic: false),
                    ]))
        }
        pasang()
        isi.add(logo)

        let kamera = PerspectiveCamera()
        kamera.camera.fieldOfViewInDegrees = 30
        kamera.position = [0, 0, 2.7]
        isi.add(kamera)

        // Lampu utama dari kiri atas, lampu pengisi dari depan.
        for (dari, terang) in [(SIMD3<Float>(-1, 1.4, 1.6), Float(3800)), ([0.4, 0, 2], 1700)] {
            let lampu = DirectionalLight()
            lampu.light.intensity = terang
            lampu.look(at: .zero, from: dari, relativeTo: nil)
            isi.add(lampu)
        }

        langganan = isi.subscribe(to: SceneEvents.Update.self) { [weak self] peristiwa in
            guard let self, !diam, aktif, jari == nil else { return }
            sudut += Float(peristiwa.deltaTime) * 2 * .pi / 12
            pasang()
        }
    }

    /// Garis huruf R dalam koordinat ikon app 1024 (tebal 84, ujung bulat), dijadikan bidang. Hasilnya berpusat di
    /// nol, setinggi 1, dan sumbu y ke atas.
    private static let huruf: Path = {
        var garis = Path()
        garis.move(to: CGPoint(x: 311, y: 274.5))
        garis.addLine(to: CGPoint(x: 587, y: 274.5))
        garis.addCurve(
            to: CGPoint(x: 715.5, y: 402.5), control1: CGPoint(x: 658, y: 274.5), control2: CGPoint(x: 715.5, y: 332))
        garis.addCurve(
            to: CGPoint(x: 587, y: 530.5), control1: CGPoint(x: 715.5, y: 473.5), control2: CGPoint(x: 658, y: 530.5))
        garis.addLine(to: CGPoint(x: 420, y: 530.5))
        garis.addCurve(
            to: CGPoint(x: 311, y: 640), control1: CGPoint(x: 359.8, y: 530.5), control2: CGPoint(x: 311, y: 579.3))
        garis.addLine(to: CGPoint(x: 311, y: 750))
        garis.move(to: CGPoint(x: 478, y: 530.5))
        garis.addLine(to: CGPoint(x: 686, y: 749))
        let tinggi: CGFloat = 560
        return garis.strokedPath(StrokeStyle(lineWidth: 84, lineCap: .round, lineJoin: .round))
            // Kaki R menimpa lengkungnya: tanpa digabung, bidangnya bertumpuk.
            .normalized(eoFill: false)
            .applying(CGAffineTransform(translationX: -513, y: -512)
                .concatenating(CGAffineTransform(scaleX: 1 / tinggi, y: -1 / tinggi)))
    }()
}
