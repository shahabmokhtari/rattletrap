import Foundation
import Workshop
import simd

/// Turns a cam outline into an exact signed distance field, so its edge, chamfer and shadow stay clean at any size.
enum CamBaker {
    static let side = 160
    static let core: Float = 0.33, reach: Float = 0.59

    /// Row-major, `side` squared, covering -1...1 in both axes. Negative inside.
    nonisolated static func bake(_ cam: Cam) -> [Float] {
        let n = Cam.steps
        var pts: [SIMD2<Float>] = []
        pts.reserveCapacity(n + 1)
        for i in 0..<n {
            let a = Float(i) / Float(n - 1) * 2 * .pi, r = (core + reach * cam.radius[i]) * cam.size
            pts.append(SIMD2(sin(a) * r, -cos(a) * r))
        }
        // The straight face from the end of the sound back up to its attack.
        pts.append(pts[0])
        var out = [Float](repeating: 0, count: side * side)
        for y in 0..<side {
            for x in 0..<side {
                let p = SIMD2((Float(x) + 0.5) / Float(side) * 2 - 1, (Float(y) + 0.5) / Float(side) * 2 - 1)
                var best = Float.infinity
                for i in 0..<n {
                    let a = pts[i], ab = pts[i + 1] - a, ap = p - a
                    let t = min(1, max(0, dot(ap, ab) / max(length_squared(ab), 1e-9)))
                    best = min(best, length_squared(ap - ab * t))
                }
                var angle = atan2(p.x, -p.y); if angle < 0 { angle += 2 * .pi }
                let f = angle / (2 * .pi) * Float(n - 1), k = min(n - 2, Int(f))
                let edge = (core + reach * (cam.radius[k] + (cam.radius[k + 1] - cam.radius[k]) * (f - Float(k)))) * cam.size
                out[y * side + x] = (length(p) < edge ? -1 : 1) * best.squareRoot()
            }
        }
        return out
    }
}
