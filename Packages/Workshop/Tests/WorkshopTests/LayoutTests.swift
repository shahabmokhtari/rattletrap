import CoreGraphics
import Testing
@testable import Workshop

@Suite struct LayoutTests {
    @Test(arguments: [CGSize(width: 820, height: 560), CGSize(width: 1180, height: 800), CGSize(width: 2560, height: 1300), CGSize(width: 900, height: 1600)])
    func everythingFitsAndCanBeHit(size: CGSize) {
        let l = BenchLayout(size: size), frame = CGRect(origin: .zero, size: size)
        for k in 0..<keyCount {
            let c = l.well(k)
            #expect(frame.contains(CGRect(x: c.x - l.wellRadius, y: c.y - l.wellRadius, width: l.wellRadius * 2, height: l.wellRadius * 2)))
            #expect(l.hit(c) == .well(k))
        }
        for lane in 0..<5 { for s in 0..<32 {
            let c = l.hole(lane, s)
            #expect(frame.contains(c)); #expect(l.hit(c) == .hole(lane: lane, step: s))
        } }
        #expect(l.hole(4, 0).y + l.holeRadius <= size.height - BenchLayout.footer + 6)
        #expect(l.hit(CGPoint(x: 5, y: 5)) == nil)
    }
}
