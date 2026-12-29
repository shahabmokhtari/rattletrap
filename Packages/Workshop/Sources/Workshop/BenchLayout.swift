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
    public var width: CGFloat { pitch * Self.columns }
    public var right: CGFloat { left + width }
    public var wellRadius: CGFloat { pitch * 0.455 }
    public var holeRadius: CGFloat { min(laneHeight * 0.44, stepWidth * 0.42) }
    private let railLeft: CGFloat
    private let stepWidth: CGFloat
    private let groupGap: CGFloat

    public init(size: CGSize) {
        self.size = size
        let w = max(size.width - 2 * Self.margin, 200), h = max(size.height - Self.header - Self.footer, 150)
        pitch = min(w / Self.columns, h / 5.85, 210)
        laneHeight = pitch * 0.285
        let content = pitch * 5.75
        left = ((size.width - pitch * Self.columns) / 2).rounded()
        bedTop = (Self.header + max(0, (h - content) / 2)).rounded()
        railTop = bedTop + pitch * 4.32
        railLeft = left + max(pitch * 0.78, 52)
        groupGap = pitch * 0.06
        stepWidth = (left + pitch * Self.columns - railLeft - 7 * groupGap) / CGFloat(Groove.steps)
    }

    public func well(_ key: Int) -> CGPoint {
        let row = key / 10, col = CGFloat(key % 10)
        return CGPoint(x: left + (col + 0.5 + Self.stagger[row]) * pitch, y: bedTop + (CGFloat(row) + 0.5) * pitch)
    }

    public func hole(_ lane: Int, _ step: Int) -> CGPoint {
        CGPoint(x: railLeft + (CGFloat(step) + 0.5) * stepWidth + CGFloat(step / 4) * groupGap,
                y: railTop + (CGFloat(lane) + 0.5) * laneHeight)
    }

    public enum Target: Equatable, Sendable { case well(Int), hole(lane: Int, step: Int) }

    public func hit(_ p: CGPoint) -> Target? {
        for k in 0..<keyCount {
            let c = well(k)
            if hypot(p.x - c.x, p.y - c.y) <= wellRadius { return .well(k) }
        }
        let lane = Int(((p.y - railTop) / laneHeight).rounded(.down))
        guard (0..<Family.allCases.count).contains(lane) else { return nil }
        let nearest = (0..<Groove.steps).min { abs(hole(lane, $0).x - p.x) < abs(hole(lane, $1).x - p.x) }!
        return abs(hole(lane, nearest).x - p.x) <= stepWidth * 0.62 ? .hole(lane: lane, step: nearest) : nil
    }
}
