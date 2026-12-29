import Foundation

public struct Peg: Codable, Sendable, Equatable {
    public var key: Int
    public var velocity: Float
    public init(key: Int, velocity: Float) { self.key = key; self.velocity = velocity }
}

/// Two bars of sixteen steps, one lane per family. A hole holds one peg.
public struct Groove: Codable, Sendable, Equatable {
    public static let steps = 32
    public var name: String
    public var tempo: Double
    /// 0 is straight, 1 is a full triplet swing.
    public var swing: Double
    public private(set) var lanes: [[Peg?]]
    /// One bit for each muted row. Missing when every row plays, so older files read as before.
    public private(set) var mutes: Int?
    public func isMuted(_ family: Family) -> Bool { (mutes ?? 0) & (1 << family.rawValue) != 0 }
    public mutating func mute(_ family: Family, _ on: Bool) {
        let bit = 1 << family.rawValue, new = on ? (mutes ?? 0) | bit : (mutes ?? 0) & ~bit
        mutes = new == 0 ? nil : new
    }
    public mutating func keepMutes(of other: Groove) { mutes = other.mutes }

    public init(name: String = "Blank", tempo: Double = 100, swing: Double = 0.2) {
        self.name = name; self.tempo = tempo; self.swing = swing
        lanes = .init(repeating: .init(repeating: nil, count: Groove.steps), count: Family.allCases.count)
    }

    public subscript(family: Family, step: Int) -> Peg? {
        get { lanes[family.rawValue][step] }
        set { lanes[family.rawValue][step] = newValue }
    }

    public var isEmpty: Bool { lanes.allSatisfy { $0.allSatisfy { $0 == nil } } }
    /// Whether playing it makes any sound at all.
    public var isAudible: Bool { Family.allCases.contains { f in !isMuted(f) && lanes[f.rawValue].contains { $0 != nil } } }

    /// Rejects anything a damaged or hand-edited file could contain.
    public var isValid: Bool {
        lanes.count == Family.allCases.count && tempo.isFinite && Groove.tempoRange.contains(tempo)
            && swing.isFinite && (0...1).contains(swing) && (0..<(1 << Family.allCases.count)).contains(mutes ?? 0)
            && lanes.allSatisfy { $0.count == Groove.steps && $0.allSatisfy { $0 == nil || ((0..<keyCount).contains($0!.key) && $0!.velocity.isFinite && (0...1).contains($0!.velocity)) } }
            && zip(Family.allCases, lanes).allSatisfy { f, l in l.allSatisfy { $0 == nil || f.keyRange.contains($0!.key) } }
    }

    public static let tempoRange = 60.0...180.0

    /// Seconds from the start of the loop to a step, swing included.
    public func time(of step: Int) -> Double {
        let s = 60 / tempo / 4
        return Double(step) * s + (step % 2 == 1 ? s * swing / 3 : 0)
    }
    public var length: Double { 60 / tempo / 4 * Double(Groove.steps) }

    /// The hole a hit played by hand belongs in. Late hits near the end wrap to the first hole.
    public func step(nearest time: Double) -> Int {
        let t = time.truncatingRemainder(dividingBy: length)
        var best = 0, gap = Double.infinity
        for i in 0..<Groove.steps {
            let d = abs(t - self.time(of: i)), w = min(d, length - d)
            if w < gap { gap = w; best = i }
        }
        return best
    }

    private struct Style {
        var name: String, tempo: ClosedRange<Double>, swing: ClosedRange<Double>
        /// Chance of a hit for each sixteenth, 0...9.
        var thud: String, snap: String, tick: String, bass: String
        var tones: Float
    }

    private static let styles: [Style] = [
        Style(name: "Hand crank", tempo: 84...94, swing: 0.45...0.7,
              thud: "9000003090500020", snap: "0000900100009003", tick: "9292929392929395", bass: "9002003050300200", tones: 0.36),
        Style(name: "Drop forge", tempo: 120...127, swing: 0...0.12,
              thud: "9000900090009001", snap: "0000900000009002", tick: "2090209120902093", bass: "0090009100900293", tones: 0.42),
        Style(name: "Loose belt", tempo: 96...108, swing: 0.25...0.5,
              thud: "9002001090200000", snap: "0000910000109010", tick: "9391939193919396", bass: "9000301090030020", tones: 0.40),
        Style(name: "Slow press", tempo: 70...78, swing: 0.1...0.35,
              thud: "9000000200900010", snap: "0000000090000002", tick: "9494959494959499", bass: "9000003000900000", tones: 0.30),
        Style(name: "Cross-threaded", tempo: 132...144, swing: 0...0.15,
              thud: "9000001000900000", snap: "0000902001209000", tick: "9191939191919391", bass: "9000000300900300", tones: 0.34),
        Style(name: "Conveyor", tempo: 106...114, swing: 0.05...0.2,
              thud: "9001009000901000", snap: "0009000900090090", tick: "9393939393939393", bass: "9009009000900900", tones: 0.46),
    ]

    public static let styleNames = styles.map(\.name)

    /// A new groove, in the given style or any.
    public static func generate(seed: UInt64, style: String? = nil) -> Groove {
        var r = SeededRNG(seed)
        let any = styles[Int(r.next() % UInt64(styles.count))], s = styles.first { $0.name == style } ?? any
        var g = Groove(name: s.name,
                       tempo: (s.tempo.lowerBound + Double(r.unit()) * (s.tempo.upperBound - s.tempo.lowerBound)).rounded(),
                       swing: s.swing.lowerBound + Double(r.unit()) * (s.swing.upperBound - s.swing.lowerBound))
        func odds(_ t: String, _ i: Int) -> Float { Float(t.utf8[t.utf8.index(t.utf8.startIndex, offsetBy: i % 16)] - 48) / 9 }

        // One lead voice and one guest per lane: a groove is repetition with a surprise in it.
        func pair(_ f: Family) -> (Int, Int) {
            let a = Int(r.next() % UInt64(f.keyRange.count)), b = (a + 1 + Int(r.next() % UInt64(f.keyRange.count - 1))) % f.keyRange.count
            return (f.keyRange.lowerBound + a, f.keyRange.lowerBound + b)
        }
        let thud = Family.thuds.keyRange.lowerBound + Int(r.next() % 2)
        let (snap, snap2) = pair(.snaps), (tick, tick2) = pair(.ticks)
        for bar in 0..<2 {
            for i in 0..<16 {
                let n = bar * 16 + i, strong: Float = i % 4 == 0 ? 1 : 0.8
                if r.chance(odds(s.thud, i)) { g[.thuds, n] = Peg(key: thud, velocity: 0.8 + 0.2 * strong) }
                let so = odds(s.snap, i)
                if r.chance(so) { g[.snaps, n] = Peg(key: so > 0.9 ? snap : snap2, velocity: so > 0.9 ? 0.95 : 0.4) }
                if r.chance(odds(s.tick, i)) { g[.ticks, n] = Peg(key: i == 14 ? tick2 : tick, velocity: i % 4 == 2 ? 0.95 : 0.45 + 0.25 * r.unit()) }
            }
        }
        // Bass: root on the one, answers on the fifth and seventh, second bar repeats with one change.
        let base = Family.bass.keyRange.lowerBound
        let walk = [0, 0, 3, 4, 2, 1]
        for i in 0..<16 where r.chance(odds(s.bass, i)) {
            let k = i == 0 ? 0 : walk[Int(r.next() % 6)]
            for bar in 0..<2 {
                let moved = bar == 1 && i > 7 ? walk[Int(r.next() % 6)] : k
                g[.bass, bar * 16 + i] = Peg(key: base + moved, velocity: i == 0 ? 1 : 0.8)
            }
        }
        // Tones: a short phrase that steps through neighbours, stated twice, the ending changed.
        var at = 3 + Int(r.next() % 4)
        var phrase: [(Int, Int, Float)] = []
        for i in 0..<16 where r.chance(i % 4 == 2 || i % 8 == 3 ? s.tones * 1.6 : s.tones * 0.75) {
            phrase.append((i, at, 0.55 + 0.4 * r.unit()))
            at = min(9, max(0, at + [-2, -1, -1, 1, 1, 2, 3][Int(r.next() % 7)]))
        }
        if phrase.isEmpty { phrase = [(2, 4, 0.8), (6, 6, 0.7), (11, 5, 0.6)] }
        for bar in 0..<2 {
            for (j, p) in phrase.enumerated() {
                let last = bar == 1 && j >= phrase.count - 2
                g[.tones, bar * 16 + p.0] = Peg(key: last ? min(9, max(0, p.1 + (r.chance(0.5) ? 1 : -2))) : p.1, velocity: p.2)
            }
        }
        return g
    }
}
