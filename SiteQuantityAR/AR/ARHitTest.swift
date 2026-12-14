import ARKit
import UIKit

/// Shared, forgiving "where is the surface under this screen point?" logic for every AR screen.
/// Tries, in order: estimated plane (uses LiDAR depth / mesh where available), existing infinite planes,
/// existing plane geometry, then raw feature points. Returns nil only if ARKit really has nothing.
enum ARHit {
    static func interfaceOrientation() -> UIInterfaceOrientation {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.interfaceOrientation ?? .portrait
    }

    static func raycast(session: ARSession, viewSize: CGSize, point: CGPoint,
                        query: (ARRaycastQuery.Target) -> ARRaycastQuery?) -> SIMD3<Float>? {
        let targets: [ARRaycastQuery.Target] = [.estimatedPlane, .existingPlaneInfinite, .existingPlaneGeometry]
        for t in targets {
            if let q = query(t), let r = session.raycast(q).first {
                let c = r.worldTransform.columns.3
                return SIMD3<Float>(c.x, c.y, c.z)
            }
        }
        // Last resort: nearest feature point along the ray.
        guard viewSize.width > 0, viewSize.height > 0, let frame = session.currentFrame else { return nil }
        let toImage = frame.displayTransform(for: interfaceOrientation(), viewportSize: viewSize).inverted()
        let norm = CGPoint(x: point.x / viewSize.width, y: point.y / viewSize.height).applying(toImage)
        if let r = frame.hitTest(norm, types: [.featurePoint]).first {
            let c = r.worldTransform.columns.3
            return SIMD3<Float>(c.x, c.y, c.z)
        }
        return nil
    }

    /// Human-readable reason why nothing can be hit right now.
    static func reason(_ frame: ARFrame?) -> String {
        guard let frame = frame else { return "Camera is starting… move the phone slowly." }
        switch frame.camera.trackingState {
        case .notAvailable:
            return "AR tracking is not available yet. Move the phone slowly."
        case .limited(let why):
            switch why {
            case .initializing: return "Starting AR… move the phone slowly."
            case .excessiveMotion: return "Moving too fast. Move the phone slowly."
            case .insufficientFeatures: return "Not enough detail or light. Need more light and point at a textured surface."
            case .relocalizing: return "Recovering tracking. Move the phone slowly."
            @unknown default: return "Move the phone slowly and point at a surface."
            }
        case .normal:
            if let l = frame.lightEstimate, l.ambientIntensity < 250 { return "Too dark. Need more light." }
            return "Point at a surface and move the phone slowly."
        }
    }

    static func addCoaching(to view: UIView, session: ARSession) {
        let co = ARCoachingOverlayView()
        co.session = session
        co.goal = .tracking
        co.activatesAutomatically = true
        co.frame = view.bounds
        co.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(co)
    }
}
