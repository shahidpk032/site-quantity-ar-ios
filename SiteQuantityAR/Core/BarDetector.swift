import UIKit

/// Simple, deterministic on-device bar counting (no network, no ML model).
///  • Bundle end-faces: adaptive threshold (local mean, integral image) + 1 erosion + connected components,
///    filtered by size (around the median blob), aspect ratio and fill ratio. Each blob = one bar end.
///  • Rebar mat from above: the user draws a line across the bars; the intensity profile along the line is
///    detrended and its peaks are counted (one peak per bar crossing).
/// The result is ALWAYS only a starting point: the user adds/removes markers and confirms the count.
enum BarDetector {
    struct Gray {
        let w: Int
        let h: Int
        var px: [UInt8]
    }

    static func gray(_ image: UIImage, maxSide: Int = 640) -> Gray? {
        guard let cg = image.cgImage else { return nil }
        let s = min(1.0, Double(maxSide) / Double(max(cg.width, cg.height)))
        let w = max(1, Int(Double(cg.width) * s)), h = max(1, Int(Double(cg.height) * s))
        var px = [UInt8](repeating: 0, count: w * h)
        let ok: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? Gray(w: w, h: h, px: px) : nil
    }

    /// Returns normalised (0…1) centre points. sensitivity 0…1 (higher = more detections).
    static func detectEndFaces(_ image: UIImage, sensitivity: Double, darkBars: Bool) -> [CGPoint] {
        guard let g = gray(image) else { return [] }
        let w = g.w, h = g.h, W = w + 1
        var integ = [Int](repeating: 0, count: W * (h + 1))
        for y in 0..<h {
            var row = 0
            for x in 0..<w {
                row += Int(g.px[y * w + x])
                integ[(y + 1) * W + x + 1] = integ[y * W + x + 1] + row
            }
        }
        let rad = max(4, min(w, h) / 14)
        let off = 4 + Int((1 - sensitivity) * 26)
        var mask = [Bool](repeating: false, count: w * h)
        for y in 0..<h {
            let y0 = max(0, y - rad), y1 = min(h - 1, y + rad)
            for x in 0..<w {
                let x0 = max(0, x - rad), x1 = min(w - 1, x + rad)
                let area = (x1 - x0 + 1) * (y1 - y0 + 1)
                let sum = integ[(y1 + 1) * W + x1 + 1] - integ[y0 * W + x1 + 1] - integ[(y1 + 1) * W + x0] + integ[y0 * W + x0]
                let mean = sum / area
                let v = Int(g.px[y * w + x])
                mask[y * w + x] = darkBars ? (v < mean - off) : (v > mean + off)
            }
        }
        // one 3×3 erosion to separate touching faces
        var er = [Bool](repeating: false, count: w * h)
        if w > 2 && h > 2 {
            for y in 1..<(h - 1) {
                for x in 1..<(w - 1) {
                    let i = y * w + x
                    er[i] = mask[i] && mask[i - 1] && mask[i + 1] && mask[i - w] && mask[i + w]
                }
            }
        }
        struct Blob { var area = 0; var sx = 0; var sy = 0; var minX = Int.max; var maxX = 0; var minY = Int.max; var maxY = 0 }
        var seen = [Bool](repeating: false, count: w * h)
        var blobs: [Blob] = []
        var stack: [Int] = []
        for start in 0..<(w * h) where er[start] && !seen[start] {
            var b = Blob()
            stack.append(start)
            seen[start] = true
            while let i = stack.popLast() {
                let x = i % w, y = i / w
                b.area += 1; b.sx += x; b.sy += y
                b.minX = min(b.minX, x); b.maxX = max(b.maxX, x); b.minY = min(b.minY, y); b.maxY = max(b.maxY, y)
                if x > 0, er[i - 1], !seen[i - 1] { seen[i - 1] = true; stack.append(i - 1) }
                if x < w - 1, er[i + 1], !seen[i + 1] { seen[i + 1] = true; stack.append(i + 1) }
                if y > 0, er[i - w], !seen[i - w] { seen[i - w] = true; stack.append(i - w) }
                if y < h - 1, er[i + w], !seen[i + w] { seen[i + w] = true; stack.append(i + w) }
            }
            blobs.append(b)
            if blobs.count > 6000 { break }
        }
        let minArea = max(6, (w * h) / 40000)
        let shaped = blobs.filter { b in
            let bw = b.maxX - b.minX + 1, bh = b.maxY - b.minY + 1
            let ar = Double(bw) / Double(bh)
            let fill = Double(b.area) / Double(bw * bh)
            return b.area >= minArea && ar > 0.4 && ar < 2.5 && fill > 0.45
        }
        guard !shaped.isEmpty else { return [] }
        let sorted = shaped.map { $0.area }.sorted()
        let med = Double(sorted[sorted.count / 2])
        let kept = shaped.filter { Double($0.area) > 0.3 * med && Double($0.area) < 3.5 * med }
        return kept.prefix(1500).map { b in
            CGPoint(x: (Double(b.sx) / Double(b.area) + 0.5) / Double(w), y: (Double(b.sy) / Double(b.area) + 0.5) / Double(h))
        }
    }

    /// Count bars crossed by the line a→b (normalised points). Returns normalised marker positions.
    static func countAlongLine(_ image: UIImage, from a: CGPoint, to b: CGPoint, sensitivity: Double, darkBars: Bool) -> [CGPoint] {
        guard let g = gray(image, maxSide: 900) else { return [] }
        let w = Double(g.w), h = Double(g.h)
        let ax = a.x * w, ay = a.y * h, bx = b.x * w, by = b.y * h
        let len = hypot(bx - ax, by - ay)
        guard len > 10 else { return [] }
        let n = Int(len)
        let ux = (bx - ax) / len, uy = (by - ay) / len
        let px = -uy, py = ux
        var prof = [Double](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i)
            var s = 0.0, c = 0.0
            for k in -2...2 {
                let x = Int(ax + ux * t + px * Double(k)), y = Int(ay + uy * t + py * Double(k))
                if x >= 0 && y >= 0 && x < g.w && y < g.h { s += Double(g.px[y * g.w + x]); c += 1 }
            }
            let v = c > 0 ? s / c : 0
            prof[i] = darkBars ? 255 - v : v
        }
        func smooth(_ v: [Double], _ r: Int) -> [Double] {
            var out = v
            for i in 0..<v.count {
                let lo = max(0, i - r), hi = min(v.count - 1, i + r)
                var s = 0.0
                for j in lo...hi { s += v[j] }
                out[i] = s / Double(hi - lo + 1)
            }
            return out
        }
        let sm = smooth(prof, 1)
        let base = smooth(prof, max(6, n / 14))
        let d = zip(sm, base).map { $0 - $1 }
        let mean = d.reduce(0, +) / Double(n)
        let std = sqrt(d.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(n))
        let thr = std * (0.25 + (1 - sensitivity) * 1.1)
        var peaks: [Int] = []
        if n > 2 {
            for i in 1..<(n - 1) where d[i] > thr && d[i] >= d[i - 1] && d[i] > d[i + 1] {
                if let last = peaks.last, i - last < 3 {
                    if d[i] > d[last] { peaks[peaks.count - 1] = i }
                } else {
                    peaks.append(i)
                }
            }
        }
        if peaks.count >= 3 {
            let gaps = zip(peaks.dropFirst(), peaks).map { $0 - $1 }.sorted()
            let medGap = Double(gaps[gaps.count / 2])
            var merged: [Int] = []
            for p in peaks {
                if let last = merged.last, Double(p - last) < 0.5 * medGap {
                    if d[p] > d[last] { merged[merged.count - 1] = p }
                } else {
                    merged.append(p)
                }
            }
            peaks = merged
        }
        return peaks.map { i in
            CGPoint(x: (ax + ux * Double(i)) / w, y: (ay + uy * Double(i)) / h)
        }
    }
}
