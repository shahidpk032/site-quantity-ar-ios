import SwiftUI
import ARKit
import SceneKit
import AVFoundation

enum MeasureMode { case polygon, distance }

struct MeasureResult {
    var value: Double        // m² for polygon, m for distance
    var perimeter: Double
    var snapshot: UIImage?
    var points: [SIMD3<Float>] = []   // tapped corners / end points, world space (m)
}

enum MeasureTarget: String, Identifiable {
    case area, depth, length, span, spacing, matArea
    var id: String { rawValue }
    var mode: MeasureMode { (self == .area || self == .matArea) ? .polygon : .distance }
    var title: String {
        switch self {
        case .area: return "Tap the corners of the slab / footing / column"
        case .matArea: return "Tap the corners of the rebar mat"
        case .depth: return "Measure depth / thickness: top point, then bottom point"
        case .length: return "Measure one bar: start, then end"
        case .span: return "Measure the span across the bars"
        case .spacing: return "Measure bar spacing: centre of one bar to the next"
        }
    }
}

/// Full-screen live AR camera. NO ad banner here (never over the camera).
struct ARMeasureView: View {
    let target: MeasureTarget
    let onDone: (MeasureResult) -> Void
    @Environment(\.dismiss) var dismiss
    @StateObject var ctl = MeasureController()

    var body: some View {
        ZStack {
            ARViewContainer(view: ctl.sceneView).ignoresSafeArea()
            Crosshair(color: ctl.hasHit ? .green : Color.gray.opacity(0.75))   // grey until a plane is detected under the cross
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            VStack(spacing: 10) {
                HStack(alignment: .top) {
                    Text(target.title).font(.subheadline.bold()).foregroundColor(.white)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.title).foregroundColor(.white)
                    }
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
                Text(ctl.live)
                    .font(.headline.monospacedDigit())
                    .foregroundColor(.white)
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(Color.black.opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                HStack(spacing: 10) {
                    Button { ctl.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                        .buttonStyle(PrimaryButtonStyle(color: Brand.ink))
                        .disabled(ctl.points.isEmpty)
                    Button { ctl.addPoint() } label: { Label("Add point", systemImage: "plus.circle.fill") }
                        .buttonStyle(PrimaryButtonStyle(color: Brand.amber))
                        .disabled(!ctl.hasHit || (target.mode == .distance && ctl.points.count >= 2))   // needs a detected plane
                    Button { finish() } label: { Label("Use", systemImage: "checkmark") }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!ctl.isComplete)
                }
                Text("Accuracy ±2–5%: for ordering, not billing.").font(.caption).foregroundColor(.white.opacity(0.85))
            }
            .padding()
        }
        .onAppear {
            ctl.mode = target.mode
            ctl.configure(target)
            ctl.start()
        }
        .onDisappear { ctl.stop() }
    }

    func finish() {
        let snap = ctl.sceneView.snapshot()
        let v = ctl.mode == .polygon ? Geo.polygonArea(ctl.points) : Geo.perimeter(ctl.points, closed: false)
        onDone(MeasureResult(value: v, perimeter: Geo.perimeter(ctl.points, closed: ctl.mode == .polygon), snapshot: snap, points: ctl.points))
        dismiss()
    }
}

struct Crosshair: View {
    let color: Color
    var body: some View {
        ZStack {
            Rectangle().fill(color).frame(width: 30, height: 2)
            Rectangle().fill(color).frame(width: 2, height: 30)
            Circle().stroke(color, lineWidth: 2).frame(width: 14, height: 14)
        }
        .shadow(color: .black.opacity(0.6), radius: 1)
    }
}

struct ARViewContainer: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView { view }
    func updateUIView(_ uiView: UIView, context: Context) {}
}

final class MeasureController: NSObject, ObservableObject {
    let sceneView = ARSCNView(frame: .zero)
    var mode: MeasureMode = .polygon
    @Published var points: [SIMD3<Float>] = []
    @Published var live = "Move the phone slowly to find the surface…"
    @Published var hasHit = false
    @Published var failure: String?
    @Published var notice: String?
    @Published var hint: String = "Move your phone slowly to scan the floor"
    var noticeToken = 0
    let haptic = UIImpactFeedbackGenerator(style: .light)
    var currentHit: SIMD3<Float>?
    var currentNormal: SIMD3<Float>?
    var target: MeasureTarget = .area
    var coaching: ARCoachingOverlayView?
    var planeOrigin: SIMD3<Float>?      // polygon corners are locked to the first corner's plane
    var planeNormal: SIMD3<Float>?
    let root = SCNNode()
    let preview = SCNNode()
    var timer: Timer?
    var link: CADisplayLink?
    var tags: [MeasureTag] = []

    var isComplete: Bool { mode == .polygon ? points.count >= 3 : points.count == 2 }

    override init() {
        super.init()
        sceneView.scene = SCNScene()
        sceneView.automaticallyUpdatesLighting = true
        sceneView.scene.rootNode.addChildNode(root)
        sceneView.scene.rootNode.addChildNode(preview)
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        sceneView.addGestureRecognizer(tap)
        coaching = ARHit.addCoaching(to: sceneView, session: sceneView.session, goal: .horizontalPlane)
    }

    func configure(_ t: MeasureTarget) {
        target = t
        coaching?.goal = (t == .area || t == .matArea) ? .horizontalPlane : .anyPlane
        hint = scanMessage
    }

    var scanMessage: String {
        (target == .area || target == .matArea) ? "Move your phone slowly to scan the floor" : "Move your phone slowly to scan the surface"
    }

    /// Tracking-state hint (insufficient features, excessive motion, …) or the scan message while no plane is under the cross.
    func hintText() -> String {
        let frame = sceneView.session.currentFrame
        return ARHit.trackingNormal(frame) ? scanMessage : ARHit.reason(frame)
    }

    /// Tapping the camera view directly places a point where you tapped (buttons sit above this and take their own taps).
    @objc func handleTap(_ g: UITapGestureRecognizer) {
        addPoint(at: g.location(in: sceneView))
    }

    /// Detected-plane hit only (never an estimated plane). Polygon corners after the first are projected onto the
    /// first corner's plane so the area stays flat; floor / area targets look for horizontal planes first.
    func hit(at p: CGPoint) -> ARHit.PlaneHit? {
        let al: [ARRaycastQuery.TargetAlignment]
        if mode == .polygon, let n = planeNormal {
            al = [abs(n.y) > 0.7 ? .horizontal : .vertical]
        } else if target == .area || target == .matArea {
            al = [.horizontal, .vertical]
        } else {
            al = [.any]
        }
        guard var h = ARHit.planeHit(view: sceneView, point: p, alignments: al) else { return nil }
        if mode == .polygon, let o = planeOrigin, let n = planeNormal {
            h.position = h.position - simd_dot(h.position - o, n) * n
        }
        return h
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
        guard ARWorldTrackingConfiguration.isSupported else {
            failure = "This iPhone does not support ARKit world tracking. Use manual entry instead."
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: run()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async {
                    if ok { self.run() } else { self.failure = "Camera permission is needed for AR measuring." }
                }
            }
        default:
            failure = "Camera permission is needed. Allow it in Settings › Site Quantity AR › Camera."
        }
    }

    func run() {
        let cfg = ARWorldTrackingConfiguration()
        cfg.planeDetection = [.horizontal, .vertical]
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            cfg.sceneReconstruction = .mesh   // LiDAR: sharper raycasts on edges / formwork
        }
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            cfg.frameSemantics.insert(.sceneDepth)   // LiDAR depth helps plane detection on shiny floors
        }
        sceneView.session.run(cfg, options: [.resetTracking, .removeExistingAnchors])
        UIApplication.shared.isIdleTimerDisabled = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
        link?.invalidate()
        link = CADisplayLink(target: self, selector: #selector(refreshTags))
        link?.add(to: .main, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        link?.invalidate()
        link = nil
        tags.forEach { $0.isHidden = true }
        sceneView.session.pause()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func tick() {
        let found = hit(at: CGPoint(x: sceneView.bounds.midX, y: sceneView.bounds.midY))
        currentHit = found?.position
        currentNormal = found?.normal
        let h = found != nil
        if h != hasHit { hasHit = h }
        let newHint = hintText()
        if newHint != hint { hint = newHint }
        preview.childNodes.forEach { $0.removeFromParentNode() }
        if let h = currentHit, let last = points.last, !(mode == .distance && points.count >= 2) {
            preview.addChildNode(MeasureController.line(last, h, color: UIColor.white.withAlphaComponent(0.8)))
        }
        updateText()
    }

    func updateText() {
        if mode == .polygon {
            var pts = points
            if let h = currentHit, points.count >= 2 { pts.append(h) }
            let a = Geo.polygonArea(isComplete ? points : pts)
            let next = (currentHit != nil && points.last != nil) ? Double(simd_distance(points.last!, currentHit!)) : 0
            let t = "Corners \(points.count) · Area \(Fmt.n(a)) m² · Edge \(Fmt.n(next)) m"
            if t != live { live = t }
        } else {
            if points.count == 2 {
                live = "Distance \(Fmt.n(Double(simd_distance(points[0], points[1])), 3)) m"
            } else if let p = points.first, let h = currentHit {
                live = "Distance \(Fmt.n(Double(simd_distance(p, h)), 3)) m (live)"
            } else {
                live = hasHit ? "Put the cross on the first point and tap Add point" : "Move the phone slowly to find the surface…"
            }
        }
    }

    func addPoint(at p: CGPoint? = nil) {
        if mode == .distance && points.count >= 2 { return }
        // Re-check right now (the 0.1 s live hit may be stale); never fail silently.
        let tp = p ?? CGPoint(x: sceneView.bounds.midX, y: sceneView.bounds.midY)
        var found = hit(at: tp)
        if found == nil, p == nil, let c = currentHit, let n = currentNormal { found = ARHit.PlaneHit(position: c, normal: n) }
        guard let h = found else {
            flash(hintText())
            return
        }
        if points.isEmpty && mode == .polygon {
            planeOrigin = h.position
            planeNormal = simd_normalize(h.normal)
        }
        points.append(h.position)
        haptic.impactOccurred()
        redraw()
    }

    func undo() {
        if !points.isEmpty { points.removeLast() }
        if points.isEmpty { planeOrigin = nil; planeNormal = nil }
        redraw()
    }

    func redraw() {
        root.childNodes.forEach { $0.removeFromParentNode() }
        for (i, p) in points.enumerated() {
            let s = SCNSphere(radius: 0.01)   // fixed ~1 cm radius in world space, never camera-relative
            s.firstMaterial?.diffuse.contents = UIColor.systemOrange
            s.firstMaterial?.lightingModel = .constant
            let n = SCNNode(geometry: s)
            n.simdPosition = p
            root.addChildNode(n)
            if i > 0 { root.addChildNode(MeasureController.line(points[i - 1], p, color: .systemYellow)) }
        }
        if mode == .polygon && points.count >= 3 {
            root.addChildNode(MeasureController.line(points[points.count - 1], points[0], color: .systemYellow))
        }
        updateText()
    }

    // MARK: live measurement labels (UIKit overlay, projected every frame; never takes touches)
    struct TagSpec { var text: String; var world: SIMD3<Float>; var isArea: Bool }

    @objc func refreshTags() {
        var specs: [TagSpec] = []
        let pts = points
        func seg(_ a: SIMD3<Float>, _ b: SIMD3<Float>) {
            specs.append(TagSpec(text: Fmt.n(Double(simd_distance(a, b)), 3) + " m", world: (a + b) / 2, isArea: false))
        }
        if pts.count >= 2 { for i in 1..<pts.count { seg(pts[i - 1], pts[i]) } }
        if mode == .polygon && pts.count >= 3 { seg(pts[pts.count - 1], pts[0]) }
        if let h = currentHit, let last = pts.last, !(mode == .distance && pts.count >= 2) { seg(last, h) }
        if mode == .polygon && pts.count >= 3 {
            let c = pts.reduce(SIMD3<Float>(0, 0, 0), +) / Float(pts.count)
            specs.append(TagSpec(text: "Area " + Fmt.n(Geo.polygonArea(pts)) + " m²", world: c, isArea: true))
        }
        while tags.count < specs.count {
            let t = MeasureTag()
            t.isUserInteractionEnabled = false
            sceneView.addSubview(t)
            tags.append(t)
        }
        let b = sceneView.bounds
        let safe = sceneView.safeAreaInsets
        let topLimit = safe.top + 120          // keep clear of the instruction panel and close button
        let bottomLimit = b.height - safe.bottom - 215   // keep clear of the live readout and Undo / Add point / Use buttons
        let cross = CGRect(x: b.midX - 34, y: b.midY - 34, width: 68, height: 68)
        let pov = sceneView.pointOfView
        for (i, t) in tags.enumerated() {
            guard i < specs.count, let pov = pov else { t.isHidden = true; continue }
            let s = specs[i]
            if pov.simdConvertPosition(s.world, from: nil).z > -0.05 { t.isHidden = true; continue }
            let sp = sceneView.projectPoint(SCNVector3(s.world.x, s.world.y, s.world.z))
            if sp.z < 0 || sp.z > 1 { t.isHidden = true; continue }
            t.set(text: s.text, area: s.isArea)
            let size = t.intrinsicContentSize
            var f = CGRect(x: CGFloat(sp.x) - size.width / 2, y: CGFloat(sp.y) - size.height / 2, width: size.width, height: size.height)
            if f.intersects(cross) { f.origin.y = cross.minY - size.height - 6 }   // never cover the crosshair
            if f.minX < 6 || f.maxX > b.width - 6 || f.midY < topLimit || f.midY > bottomLimit { t.isHidden = true; continue }
            t.frame = f
            t.isHidden = false
        }
    }

    static func line(_ a: SIMD3<Float>, _ b: SIMD3<Float>, color: UIColor) -> SCNNode {
        let v = b - a
        let len = simd_length(v)
        let cyl = SCNCylinder(radius: 0.003, height: CGFloat(max(len, 0.0001)))
        cyl.firstMaterial?.diffuse.contents = color
        cyl.firstMaterial?.lightingModel = .constant
        let n = SCNNode(geometry: cyl)
        n.simdPosition = (a + b) / 2
        let up = SIMD3<Float>(0, 1, 0)
        if len > 0.0001 { n.simdOrientation = simd_quatf(from: up, to: v / len) }
        return n
    }
}

/// White text on a dark rounded background, used for live segment / area labels in the AR view.
final class MeasureTag: UILabel {
    let pad = UIEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)
    override init(frame: CGRect) {
        super.init(frame: frame)
        font = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        textColor = .white
        textAlignment = .center
        layer.cornerRadius = 8
        clipsToBounds = true
        isHidden = true
        set(text: "", area: false)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func set(text t: String, area: Bool) {
        if self.text != t { self.text = t }
        backgroundColor = area ? Brand.uiTeal.withAlphaComponent(0.92) : UIColor.black.withAlphaComponent(0.72)
    }
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: pad)) }
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + pad.left + pad.right, height: s.height + pad.top + pad.bottom)
    }
}
