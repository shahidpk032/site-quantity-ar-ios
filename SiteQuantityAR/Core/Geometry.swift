import Foundation
import simd

enum Geo {
    static func d3(_ v: SIMD3<Float>) -> SIMD3<Double> { SIMD3<Double>(Double(v.x), Double(v.y), Double(v.z)) }

    /// Area of a (near-)planar 3D polygon in any orientation (Newell's method), m².
    static func polygonArea(_ p: [SIMD3<Float>]) -> Double {
        guard p.count >= 3 else { return 0 }
        var n = SIMD3<Double>(0, 0, 0)
        for i in 0..<p.count {
            n += simd_cross(d3(p[i]), d3(p[(i + 1) % p.count]))
        }
        return simd_length(n) / 2
    }

    static func perimeter(_ p: [SIMD3<Float>], closed: Bool) -> Double {
        guard p.count >= 2 else { return 0 }
        var s = 0.0
        for i in 1..<p.count { s += Double(simd_distance(p[i - 1], p[i])) }
        if closed && p.count >= 3 { s += Double(simd_distance(p[p.count - 1], p[0])) }
        return s
    }

    /// Shoelace area of a 2D polygon.
    static func area2D(_ p: [SIMD2<Float>]) -> Double {
        guard p.count >= 3 else { return 0 }
        var s = 0.0
        for i in 0..<p.count {
            let a = p[i], b = p[(i + 1) % p.count]
            s += Double(a.x) * Double(b.y) - Double(b.x) * Double(a.y)
        }
        return abs(s) / 2
    }

    static func inside(_ pt: SIMD2<Float>, _ poly: [SIMD2<Float>]) -> Bool {
        var c = false
        var j = poly.count - 1
        for i in 0..<poly.count {
            let a = poly[i], b = poly[j]
            if (a.y > pt.y) != (b.y > pt.y) {
                let x = (b.x - a.x) * (pt.y - a.y) / (b.y - a.y) + a.x
                if pt.x < x { c.toggle() }
            }
            j = i
        }
        return c
    }
}
