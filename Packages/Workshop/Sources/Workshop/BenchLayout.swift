import CoreGraphics

/// Where everything on the machine sits, for any window size. Origin top left, in points.
public struct BenchLayout: Equatable, Sendable {
    public static let header: CGFloat = 126
    public static let footer: CGFloat = 70
    public static let margin: CGFloat = 40
    static let stagger: [CGFloat] = [0, 0.5, 0.75, 1.25]
    static let columns: CGFloat = 11.25

    public let size: CGSize
    public let pitch: CGFloat
    public let left: CGFloat
    public let bedTop: CGFloat
    public let railTop: CGFloat
    public let laneHeight: CGFloat
    /// How much larger than usual the lettering is.
    public let enlarge: CGFloat
    public var width: CGFloat { pitch * Self.columns }
    public var right: CGFloat { left + width }
    public var wellRadius: CGFloat { pitch * 0.455 }
    public var holeRadius: CGFloat { min(laneHeight * 0.44, stepWidth * 0.42) }
    private let railLeft: CGFloat
    private let stepWidth: CGFloat
    private let groupGap: CGFloat

    public init(size: CGSize) {
        self.size = size
        let w = max(size.width - 2 * Self.margin, 200), H = max(size.height, 346), chrome = Self.header + Self.footer
        // Header and footer grow with the lettering, which grows with the wells, up to half as large again.
        var tall = (H - chrome) / 5.85
        if tall > 100 { tall = min(H / (5.85 + chrome / 100), 150) }
        if H > 1.5 * chrome + 150 * 5.85 { tall = (H - 1.5 * chrome) / 5.85 }
        pitch = min(w / Self.columns, tall, 210)
        enlarge = min(1.5, max(1, pitch / 100))
        let header = Self.header * enlarge, h = H - header - Self.footer * enlarge
        laneHeight = pitch * 0.285
        let content = pitch * 5.75
        left = ((size.width - pitch * Self.columns) / 2).rounded()
        bedTop = (header + max(0, (h - content) / 2)).rounded()
        railTop = bedTop + pitch * 4.32
        railLeft = left + max(pitch * 0.78, 52)
        groupGap = pitch * 0.06
        stepWidth = (left + pitch * Self.columns - railLeft - 9 * groupGap) / CGFloat(Groove.steps)
    }

    public func well(_ key: Int) -> CGPoint {
        let row = key / 10, col = CGFloat(key % 10)
        return CGPoint(x: left + (col + 0.5 + Self.stagger[row]) * pitch, y: bedTop + (CGFloat(row) + 0.5) * pitch)
    }

    public func hole(_ lane: Int, _ step: Int) -> CGPoint {
        CGPoint(x: railLeft + (CGFloat(step) + 0.5) * stepWidth + CGFloat(step / 4 + step / 16 * 2) * groupGap,   // the second bar stands a little apart
                y: railTop + (CGFloat(lane) + 0.5) * laneHeight)
    }

    public enum Target: Equatable, Sendable { case well(Int), hole(lane: Int, step: Int), lane(Int) }

    public func hit(_ p: CGPoint) -> Target? {
        for k in 0..<keyCount {
            let c = well(k)
            if hypot(p.x - c.x, p.y - c.y) <= wellRadius { return .well(k) }
        }
        let lane = Int(((p.y - railTop) / laneHeight).rounded(.down))
        guard (0..<Family.allCases.count).contains(lane) else { return nil }
        if p.x > left - 8, p.x < railLeft - stepWidth * 0.2 { return .lane(lane) }
        let nearest = (0..<Groove.steps).min { abs(hole(lane, $0).x - p.x) < abs(hole(lane, $1).x - p.x) }!
        return abs(hole(lane, nearest).x - p.x) <= stepWidth * 0.62 ? .hole(lane: lane, step: nearest) : nil
    }
}
