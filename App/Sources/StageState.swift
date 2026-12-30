import AppKit
import Workshop

/// Everything that moves. Written by the bench, read by the renderer once per frame, never observed by SwiftUI.
@MainActor final class StageState {
    enum Arrival { case none, settle, firstDrop, swap }

    struct PartState {
        var slice = 0
        var hasCam = false
        var seconds = 0.3
        var struckAt = -100.0
        var strength: Float = 0
        /// Angle left over from an interrupted turn, eased away.
        var carried: Float = 0
        var landsAt = -100.0
        /// The part being lifted out while the new one lands.
        var oldSlice: Int?
        var oldMarks = 0
        var leavesAt = -100.0
        var kept = false
        /// Lifted off its spindle while a replacement is being chosen.
        var looseAt: Double?
        var leftLoose = false
    }

    struct Bake: Sendable { var slice: Int; var field: [Float] }

    private(set) var parts = [PartState](repeating: .init(), count: keyCount)
    private(set) var cams = [Cam](repeating: .blank, count: keyCount)
    private(set) var pegs: [[Peg?]] = .init(repeating: .init(repeating: nil, count: Groove.steps), count: 5)
    private(set) var pegSince = [[Double]](repeating: .init(repeating: -100, count: Groove.steps), count: 5)
    private(set) var stepAt = [Double](repeating: -100, count: Groove.steps)
    private(set) var pegStruckAt = [[Double]](repeating: .init(repeating: -100, count: Groove.steps), count: 5)
    var pendingBakes: [Bake] = []
    var playhead = -1
    private(set) var muted = [Bool](repeating: false, count: 5)
    var hover: BenchLayout.Target?
    /// A sound is waiting for a key, so every well is a target.
    var isPlacing = false { didSet { busy(until: now + 0.1); invalidate() } }
    /// The hole being edited from the keyboard.
    var cursor: (lane: Int, step: Int)?
    /// Asks the view for another frame.
    var invalidate: () -> Void = {}
    private(set) var busyUntil = 0.0

    static let dropTime = 0.42
    var now: Double { AudioEngine.now }

    func setCam(_ m: Machined, key: Int) {
        // Two slices per key: the one on show and the one arriving.
        let slice = parts[key].slice == key ? key + keyCount : key
        parts[key].oldSlice = parts[key].hasCam ? parts[key].slice : nil
        parts[key].oldMarks = cams[key].marks
        parts[key].slice = slice
        parts[key].hasCam = true
        parts[key].leftLoose = parts[key].looseAt != nil
        parts[key].looseAt = nil
        parts[key].seconds = m.seconds
        cams[key] = m.cam
        // Stay hidden until the field is ready; `arrive` sets the real landing time.
        parts[key].landsAt = .infinity
        parts[key].leavesAt = now
    }

    /// The answer to a request for new sounds comes at once, before they have been found.
    func loosen(_ keys: [Int]) {
        guard !Comfort.isCalm else { return }
        for k in keys where parts[k].hasCam { parts[k].looseAt = now + Double((k * 7) % 10) * 0.006 }
        busy(until: now + 4); invalidate()
    }
    func tighten(_ keys: [Int]? = nil) { for k in keys ?? Array(parts.indices) { parts[k].looseAt = nil }; invalidate() }

    func clear(key: Int) { parts[key] = PartState(); invalidate() }

    func arrive(_ keys: [Int], style: Arrival, field: [Float]? = nil) {
        guard !keys.isEmpty else { return }
        if let field { pendingBakes.append(Bake(slice: parts[keys[0]].slice, field: field)) }
        else { pendingBakes += Self.bake(keys.map { (parts[$0].slice, cams[$0]) }) }
        let start = now + 0.02, calm = Comfort.isCalm
        for (i, k) in keys.enumerated() {
            let wait: Double = switch style {
            case .firstDrop: 0.10 + Double(k % 10) * 0.055 + Double(k / 10) * 0.07
            case .swap: Double((k * 7) % 10) * 0.016 + (keys.count > 3 ? Double(k / 10) * 0.03 : 0)
            case .settle: Double(i) * 0.006
            case .none: 0
            }
            parts[k].leavesAt = start + (calm ? 0 : wait)
            parts[k].landsAt = start + (calm ? 0 : wait + Self.dropTime)
            parts[k].struckAt = -100
            busy(until: parts[k].landsAt + 0.6)
        }
        invalidate()
    }

    private nonisolated static func bake(_ jobs: [(Int, Cam)]) -> [Bake] {
        nonisolated(unsafe) var out = [Bake?](repeating: nil, count: jobs.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: jobs.count) { i in
            let b = Bake(slice: jobs[i].0, field: CamBaker.bake(jobs[i].1))
            lock.withLock { out[i] = b }
        }
        return out.compactMap { $0 }
    }

    /// When a part touches its spindle.
    func landing(_ key: Int) -> Double { parts[key].landsAt }

    func sync(_ s: Bench.State) {
        for k in 0..<keyCount { parts[k].kept = s.kit.kept.contains(k) }
        for f in Family.allCases {
            muted[f.rawValue] = s.groove.isMuted(f)
            for i in 0..<Groove.steps where pegs[f.rawValue][i] != s.groove[f, i] {
                if pegs[f.rawValue][i]?.key != s.groove[f, i]?.key { pegSince[f.rawValue][i] = now }
                pegs[f.rawValue][i] = s.groove[f, i]
            }
        }
        busy(until: now + 0.4)
        invalidate()
    }

    /// The peg goes in again, even where the same one was already, so that every hit played is seen to be written.
    func drive(_ row: Family, _ step: Int) { pegSince[row.rawValue][step] = now }

    func strike(_ key: Int, velocity: Float, at time: Double, seconds: Double) {
        let p = parts[key]
        parts[key].carried = angle(p, at: time).truncatingRemainder(dividingBy: 2 * .pi)
        parts[key].struckAt = time
        parts[key].seconds = max(seconds, 0.05)
        parts[key].strength = velocity
        busy(until: time + max(seconds, 1.1))
        invalidate()
    }

    func step(_ s: Int, at time: Double) {
        playhead = s; stepAt[s] = time
        for l in 0..<5 where pegs[l][s] != nil { pegStruckAt[l][s] = time }
        busy(until: time + 0.5)
        invalidate()
    }

    /// One turn per play. A blow that interrupts a turn starts from wherever the part had got to.
    func angle(_ p: PartState, at t: Double) -> Float {
        let dt = t - p.struckAt
        guard dt >= 0 else { return p.carried }
        // Very short sounds would only flicker, so the hand is allowed to follow.
        let turn = Float(min(1, dt / max(p.seconds, 0.16)))
        let eased = turn < 1 ? turn : 1
        var left = p.carried
        if left > .pi { left -= 2 * .pi }
        return eased * 2 * .pi + left * exp(-Float(dt) * 14)
    }

    func busy(until t: Double) { if t.isFinite { busyUntil = max(busyUntil, t) } }
    var isStill: Bool { now > busyUntil && pendingBakes.isEmpty }
}
