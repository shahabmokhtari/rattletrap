import Foundation

/// What a sound is good for. Each family owns one stretch of the keyboard and one lane of the rail.
public enum Family: Int, Codable, CaseIterable, Sendable {
    case tones, ticks, snaps, thuds, bass

    public var keyRange: Range<Int> {
        switch self {
        case .tones: 0..<10
        case .ticks: 10..<20
        case .snaps: 20..<30
        case .thuds: 30..<35
        case .bass: 35..<40
        }
    }

    public static func of(key: Int) -> Family {
        allCases.first { $0.keyRange.contains(key) } ?? .tones
    }

    public var name: String {
        switch self {
        case .tones: "Tones"
        case .ticks: "Ticks"
        case .snaps: "Snaps"
        case .thuds: "Thuds"
        case .bass: "Bass"
        }
    }

    public var singular: String {
        switch self {
        case .tones: "tone"
        case .ticks: "tick"
        case .snaps: "snap"
        case .thuds: "thud"
        case .bass: "bass note"
        }
    }
}

public let keyCount = 40

/// What the analyser measured. Enough to sort a sound, tune it, and find its nearest relative
/// on another Mac without ever copying the audio.
public struct Features: Codable, Sendable, Equatable {
    /// Seconds of audible sound, silence trimmed, capped at the length the analyser reads.
    public var duration: Double
    /// Seconds until the next distinct onset: the length of the first hit on its own.
    public var hit: Double
    /// Seconds of silence before the first audible sample.
    public var onset: Double
    public var peak: Float
    /// Spectral centre of gravity in Hz.
    public var brightness: Float
    /// Share of energy below 200 Hz.
    public var weight: Float
    /// 0 for a pure tone, 1 for white noise.
    public var noisiness: Float
    /// Fundamental in Hz, 0 when none was found.
    public var pitch: Float
    /// How periodic the sound is, 0...1.
    public var clarity: Float
    /// Seconds from the loudest moment until it has fallen by 20 dB.
    public var decay: Float

    public init(duration: Double, hit: Double, onset: Double, peak: Float, brightness: Float,
                weight: Float, noisiness: Float, pitch: Float, clarity: Float, decay: Float) {
        self.duration = duration; self.hit = hit; self.onset = onset; self.peak = peak
        self.brightness = brightness; self.weight = weight; self.noisiness = noisiness
        self.pitch = pitch; self.clarity = clarity; self.decay = decay
    }

    /// How well this sound would serve in a family, 0...1.
    /// The row this sound would suit best.
    public var bestFamily: Family { Family.allCases.max { fitness(for: $0) < fitness(for: $1) } ?? .tones }

    public func fitness(for family: Family) -> Float {
        func ramp(_ x: Float, _ a: Float, _ b: Float) -> Float { min(1, max(0, (x - a) / (b - a))) }
        let short = 1 - ramp(Float(hit), 0.35, 1.2)
        let pitched = ramp(clarity, 0.8, 0.98) * (pitch >= 70 && pitch <= 2400 ? 1 : 0)
        let bright = ramp(log2(max(brightness, 20)), log2(2500), log2(7000))
        let dark = 1 - ramp(log2(max(brightness, 20)), log2(180), log2(1200))
        // A click a few samples long has nothing for the ear to hold on to.
        let body = ramp(Float(hit), 0.012, 0.05)
        switch family {
        case .tones: return pitched * ramp(Float(hit), 0.08, 0.3) * (0.6 + 0.4 * (1 - weight))
        case .bass: return pitched * ramp(Float(hit), 0.1, 0.3) * (1 - ramp(pitch, 300, 900) * 0.7)
        case .thuds: return (0.55 * ramp(weight, 0.05, 0.6) + 0.45 * dark) * (0.4 + 0.6 * short) * body
        case .ticks: return bright * (0.3 + 0.7 * (1 - ramp(Float(hit), 0.12, 0.5))) * ramp(Float(hit), 0.006, 0.025)
        case .snaps:
            let mid = 1 - min(1, abs(log2(max(brightness, 20)) - log2(2200)) / 2.4)
            return mid * (0.35 + 0.65 * (1 - pitched)) * (0.4 + 0.6 * short) * body
        }
    }

    /// The same recording shipped twice, perhaps in another format or at another volume.
    public func isSameSound(as o: Features) -> Bool {
        abs(hit - o.hit) < 0.012 && abs(log2(max(brightness, 20) / max(o.brightness, 20))) < 0.06
            && abs(weight - o.weight) < 0.03 && abs(clarity - o.clarity) < 0.04
    }

    /// Distance in a perceptual-ish space. Used to replace a part that another Mac does not have.
    public func distance(to o: Features) -> Float {
        func lg(_ x: Double) -> Float { Float(log2(max(x, 0.005))) }
        let b = (log2(max(brightness, 20)) - log2(max(o.brightness, 20))) * 1.0
        let h = (lg(hit) - lg(o.hit)) * 0.6
        let w = (weight - o.weight) * 2
        let c = (clarity - o.clarity) * 2
        let d = (lg(Double(decay)) - lg(Double(o.decay))) * 0.4
        let p = clarity > 0.9 && o.clarity > 0.9 ? (log2(max(pitch, 40)) - log2(max(o.pitch, 40))) * 0.6 : 0
        return (b * b + h * h + w * w + c * c + d * d + p * p).squareRoot()
    }
}

/// One sound found on this Mac.
public struct Part: Codable, Sendable, Identifiable, Hashable {
    public var id: String { path }
    public var path: String
    public var bytes: Int
    public var source: Source
    public var features: Features
    /// When the last of it is heard, counted from the start of the file, if that is beyond what the analyser reads.
    public var length: Double?
    /// How long the sound is, for people.
    public var seconds: Double { max(length ?? 0, features.duration) }

    public init(path: String, bytes: Int, source: Source, features: Features) {
        self.path = path; self.bytes = bytes; self.source = source; self.features = features
        // Only part of a long file is read, and that part may end in a rest. Short sounds need no second look.
        let end = features.onset + features.duration
        if end > Analyzer.readSeconds / 2 { length = AudioIO.lastSound(path, after: max(end, Analyzer.readSeconds - 0.1), floor: features.peak * 0.02) }
    }

    public var fileName: String { (path as NSString).lastPathComponent }
    /// The name its developer gave it, untouched apart from the extension.
    public var name: String { (fileName as NSString).deletingPathExtension }
    /// The same, fit for people.
    public var title: String { Title.of(name) }

    public static func == (a: Part, b: Part) -> Bool { a.id == b.id }
    public func hash(into h: inout Hasher) { h.combine(id) }
}

/// The app or system component a sound was buried in.
public struct Source: Codable, Sendable, Identifiable, Hashable {
    /// Parts of the system are spread over several bundles with one name; to a person they are one place.
    public var id: String { !isApp && (path.hasPrefix("/System/") || path.hasPrefix("/Library/")) ? "part of macOS: " + name : path }
    public var name: String
    /// Path of the outermost bundle, used for its icon and for "Reveal in Finder".
    public var path: String
    public var isApp: Bool

    public init(name: String, path: String, isApp: Bool) {
        self.name = name; self.path = path; self.isApp = isApp
    }

    public static func == (a: Source, b: Source) -> Bool { a.id == b.id }
    public func hash(into h: inout Hasher) { h.combine(id) }
}

/// Small, fast, repeatable. The same seed always builds the same machine.
public struct SeededRNG: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    public mutating func unit() -> Float { Float(next() >> 40) / Float(1 << 24) }
    public mutating func chance(_ p: Float) -> Bool { unit() < p }
}
