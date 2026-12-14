import SwiftUI
import ARKit
import RealityKit
import AVFoundation

struct ScanResult {
    var volume: Double
    var rimArea: Double
    var avgDepth: Double
    var coverage: Double
    var snapshot: UIImage?
}

/// LiDAR pit / excavation scan. Full-screen live camera: NO ad banner here.
/// Step 1: mark the rim (top edge) corners -> horizontal reference plane at the mean rim height.
/// Step 2: walk around; the scene mesh is integrated: Σ (projected area of near-horizontal triangles
/// inside the rim polygon × depth below the reference plane). Unscanned floor is gap-filled with the
/// average scanned depth, and the coverage % is shown.
struct LiDARScanView: View {
    let onDone: (ScanResult) -> Void
    @Environment(\.dismiss) var dismiss
    @StateObject var ctl = ScanController()

    var body: some View {
        ZStack {
            ARViewContainer(view: ctl.arView).ignoresSafeArea()
            Crosshair(color: ctl.hasHit ? .green : .white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            VStack(spacing: 10) {
                HStack(alignment: .top) {
                    Text(ctl.scanning
                         ? "Step 2 – Walk slowly around the pit and point at the bottom and walls until the floor is covered in mesh."
                         : "Step 1 – Put the cross on each top corner (rim) of the pit and tap Add rim point.")
                        .font(.subheadline.bold()).foregroundColor(.white)
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.title).foregroundColor(.white) }
                }
                .padding(12)
                .background(Color.black.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                if let f = ctl.failure {
                    Text(f).foregroundColor(.white).padding().background(Color.red.opacity(0.8)).clipShape(RoundedRectangle(cornerRadius: 10))
                } else if let n = ctl.notice ?? (ctl.hasHit ? nil : ctl.hint) {
                    Text(n).font(.subheadline.bold()).foregroundColor(.white).multilineTextAlignment(.center)
                        .padding(10).background((ctl.notice != nil ? Color.red : Color.black).opacity(0.7))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                Spacer()
                Text(ctl.status)
                    .font(.headline.monospacedDigit())
                    .foregroundColor(.white)
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(Color.black.opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                if ctl.scanning {
                    HStack(spacing: 10) {
                        Button { ctl.scanning = false } label: { Label("Back", systemImage: "chevron.left") }
                            .buttonStyle(PrimaryButtonStyle(color: Brand.ink))
                        Button { finish() } label: { Label("Use volume", systemImage: "checkmark") }
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(ctl.volume <= 0)
                    }
                } else {
                    HStack(spacing: 10) {
                        Button { ctl.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                            .buttonStyle(PrimaryButtonStyle(color: Brand.ink))
                            .disabled(ctl.rim.isEmpty)
                        Button { ctl.addRim() } label: { Label("Add rim point", systemImage: "plus.circle.fill") }
                            .buttonStyle(PrimaryButtonStyle(color: Brand.amber))
                        Button { ctl.scanning = true } label: { Label("Scan", systemImage: "cube.transparent") }
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(ctl.rim.count < 3)
                    }
                }
                Text("LiDAR accuracy ±2–5%: for ordering, not billing.").font(.caption).foregroundColor(.white.opacity(0.85))
            }
            .padding()
        }
        .onAppear { ctl.start() }
        .onDisappear { ctl.stop() }
    }

    func finish() {
        let r = ScanResult(volume: ctl.volume, rimArea: ctl.rimArea, avgDepth: ctl.avgDepth, coverage: ctl.coverage, snapshot: nil)
        ctl.arView.snapshot(saveToHDR: false) { img in
            var out = r
            out.snapshot = img
            DispatchQueue.main.async {
                onDone(out)
                dismiss()
            }
        }
    }
}

final class ScanController: NSObject, ObservableObject {
    let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
    @Published var rim: [SIMD3<Float>] = []
    @Published var scanning = false
    @Published var hasHit = false
    @Published var status = "Looking for surfaces…"
    @Published var failure: String?
    @Published var notice: String?
    @Published var hint: String = "Move the phone slowly to find the surface…"
    var noticeToken = 0
    let haptic = UIImpactFeedbackGenerator(style: .light)
    @Published var volume: Double = 0
    @Published var rimArea: Double = 0
    @Published var avgDepth: Double = 0
    @Published var coverage: Double = 0
    var currentHit: SIMD3<Float>?
    var markers: [AnchorEntity] = []
    var timer: Timer?
    var lastCompute: TimeInterval = 0

    override init() {
        super.init()
        arView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleTap(_:))))
        ARHit.addCoaching(to: arView, session: arView.session)
    }

    /// Tapping the camera view directly places a rim point (buttons sit above and take their own taps).
    @objc func handleTap(_ g: UITapGestureRecognizer) {
        if !scanning { addRim(at: g.location(in: arView)) }
    }

    func hit(at p: CGPoint) -> SIMD3<Float>? {
        ARHit.raycast(session: arView.session, viewSize: arView.bounds.size, point: p) { t in
            self.arView.makeRaycastQuery(from: p, allowing: t, alignment: .any)
        }
    }

    func flash(_ text: String) {
        noticeToken += 1
        let tok = noticeToken
        notice = text
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if let self = self, self.noticeToken == tok { self.notice = nil }
        }
    }

    func start() {
        guard ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) else {
            failure = "This iPhone has no LiDAR scanner. Use AR corners or manual entry."
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: run()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async {
                    if ok { self.run() } else { self.failure = "Camera permission is needed for scanning." }
                }
            }
        default:
            failure = "Camera permission is needed. Allow it in Settings › Site Quantity AR › Camera."
        }
    }

    func run() {
        let cfg = ARWorldTrackingConfiguration()
        cfg.sceneReconstruction = .mesh
        cfg.planeDetection = [.horizontal]
        arView.debugOptions.insert(.showSceneUnderstanding)
        arView.session.run(cfg, options: [.resetTracking, .removeExistingAnchors])
        UIApplication.shared.isIdleTimerDisabled = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in self?.tick() }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        arView.session.pause()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func tick() {
        currentHit = hit(at: CGPoint(x: arView.bounds.midX, y: arView.bounds.midY))
        let h = currentHit != nil
        if h != hasHit { hasHit = h }
        let newHint = ARHit.reason(arView.session.currentFrame)
        if newHint != hint { hint = newHint }
        if scanning {
            let now = Date().timeIntervalSince1970
            if now - lastCompute > 1.5 {
                lastCompute = now
                compute()
            }
        } else {
            rimArea = Geo.area2D(rim.map { SIMD2<Float>($0.x, $0.z) })
            let t = "Rim points \(rim.count) · Plan area \(Fmt.n(rimArea)) m²"
            if t != status { status = t }
        }
    }

    func addRim(at p: CGPoint? = nil) {
        let target = p ?? CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        guard let h = hit(at: target) ?? (p == nil ? currentHit : nil) else {
            flash(ARHit.reason(arView.session.currentFrame))
            return
        }
        rim.append(h)
        let a = AnchorEntity(world: h)
        let s = ModelEntity(mesh: .generateSphere(radius: 0.02), materials: [SimpleMaterial(color: .systemOrange, isMetallic: false)])
        a.addChild(s)
        arView.scene.addAnchor(a)
        markers.append(a)
        haptic.impactOccurred()
    }

    func undo() {
        guard !rim.isEmpty else { return }
        rim.removeLast()
        if let m = markers.popLast() { arView.scene.removeAnchor(m) }
    }

    func compute() {
        guard rim.count >= 3, let frame = arView.session.currentFrame else { return }
        let refY = rim.reduce(Float(0)) { $0 + $1.y } / Float(rim.count)
        let poly = rim.map { SIMD2<Float>($0.x, $0.z) }
        let polyArea = Geo.area2D(poly)
        var vol = 0.0
        var covered = 0.0
        for anchor in frame.anchors {
            guard let m = anchor as? ARMeshAnchor else { continue }
            let g = m.geometry
            let vs = g.vertices
            let vbase = vs.buffer.contents()
            let fs = g.faces
            let fbase = fs.buffer.contents()
            let tf = m.transform
            func vertex(_ i: Int) -> SIMD3<Float> {
                let o = vs.offset + vs.stride * i
                let x = vbase.load(fromByteOffset: o, as: Float.self)
                let y = vbase.load(fromByteOffset: o + 4, as: Float.self)
                let z = vbase.load(fromByteOffset: o + 8, as: Float.self)
                let w = tf * SIMD4<Float>(x, y, z, 1)
                return SIMD3<Float>(w.x, w.y, w.z)
            }
            func index(_ i: Int) -> Int {
                if fs.bytesPerIndex == 4 { return Int(fbase.load(fromByteOffset: i * 4, as: UInt32.self)) }
                return Int(fbase.load(fromByteOffset: i * 2, as: UInt16.self))
            }
            if fs.indexCountPerPrimitive != 3 { continue }
            for t in 0..<fs.count {
                let a = vertex(index(t * 3)), b = vertex(index(t * 3 + 1)), c = vertex(index(t * 3 + 2))
                let n = simd_cross(b - a, c - a)
                let nl = simd_length(n)
                if nl < 1e-9 || abs(n.y) / nl < 0.5 { continue }          // near-horizontal faces only
                let cen = (a + b + c) / 3
                if !Geo.inside(SIMD2<Float>(cen.x, cen.z), poly) { continue }
                let projected = Double(abs(n.y)) / 2                        // area projected on the XZ plane
                let depth = Double(refY - cen.y)
                covered += projected
                if depth > 0 { vol += projected * depth }
            }
        }
        rimArea = polyArea
        coverage = polyArea > 0 ? min(1, covered / polyArea) : 0
        avgDepth = covered > 0 ? vol / covered : 0
        let gapFill = max(0, polyArea - covered) * avgDepth
        volume = vol + gapFill
        status = "Volume \(Fmt.n(volume)) m³ · Coverage \(Int(coverage * 100))% · Avg depth \(Fmt.n(avgDepth)) m" +
            (coverage < 0.85 ? "\nKeep scanning the floor (aim for 85%+)" : "")
    }
}
