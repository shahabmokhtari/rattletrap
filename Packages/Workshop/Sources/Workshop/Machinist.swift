import Accelerate
import Foundation

/// The outline of a part. One turn of the cam is one play of the sound, its radius the loudness.
public struct Cam: Sendable, Equatable {
    public static let steps = 256
    /// 0...1 around one turn, starting at the attack.
    public var radius: [Float]
    /// Low, mid and high energy, 0...1 each, cut as grooves into the face.
    public var grooves: [Float]
    /// Punch marks in the face. A second copy of a sound carries one, a third carries two.
    public var marks = 0

    public init(radius: [Float], grooves: [Float]) { self.radius = radius; self.grooves = grooves }
    public static let blank = Cam(radius: .init(repeating: 0, count: steps), grooves: [0, 0, 0])

    /// How far the outline is from a plain circle.
    public var character: Float { zip(radius, radius.dropFirst()).reduce(0) { $0 + abs($1.0 - $1.1) } }

    static func cut(from x: [Float]) -> Cam {
        guard x.count > 8 else { return .blank }
        var env = [Float](repeating: 0, count: steps)
        for i in 0..<steps {
            let a = i * x.count / steps, b = max(a + 1, (i + 1) * x.count / steps)
            var r: Float = 0
            x.withUnsafeBufferPointer { vDSP_rmsqv($0.baseAddress! + a, 1, &r, vDSP_Length(b - a)) }
            env[i] = r
        }
        // A machinist rounds the corners: smooth, but let the attack stay a step.
        var smooth = env
        for i in 0..<steps {
            var s: Float = 0, w: Float = 0
            for k in -5...5 {
                let j = i + k
                guard j >= 0, j < steps else { continue }
                let g = exp(-Float(k * k) / 9); s += env[j] * g; w += g
            }
            smooth[i] = s / w
        }
        let top = max(smooth.max() ?? 1, 1e-6)
        let radius = smooth.map { pow($0 / top, 0.55) }

        var low: Float = 0, mid: Float = 0, high: Float = 0, l1: Float = 0, l2: Float = 0
        for v in x {
            l1 += 0.035 * (v - l1); l2 += 0.35 * (v - l2)
            low += l1 * l1; mid += (l2 - l1) * (l2 - l1); high += (v - l2) * (v - l2)
        }
        let m = max(low, mid, high, 1e-9)
        return Cam(radius: radius, grooves: [low / m, mid / m, high / m].map { $0.squareRoot() })
    }
}

/// A part after machining: tuned, trimmed, levelled and ready to be struck.
public struct Machined: Sendable {
    public var samples: [Float]
    public var cam: Cam
    /// Factor applied to the playback speed to reach the note.
    public var ratio: Double
    public var seconds: Double { Double(samples.count) / Machinist.rate }
}

public enum Machinist {
    public static let rate = 48_000.0

    /// Notes of the scale, A minor pentatonic, chosen because any order of them sounds intended.
    static let toneNotes: [Double] = [57, 60, 62, 64, 67, 69, 72, 74, 76, 79].map(frequency)
    static let bassNotes: [Double] = [33, 36, 38, 40, 43].map(frequency)
    static func frequency(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }

    public static func note(forKey key: Int) -> Double? {
        switch Family.of(key: key) {
        case .tones: toneNotes[key]
        case .bass: bassNotes[key - Family.bass.keyRange.lowerBound]
        default: nil
        }
    }

    /// `copy` counts the keys to the left that hold the same sound. Copies step up in pitch, so none of them is a mere repeat.
    public static func machine(_ part: Part, forKey key: Int, copy: Int = 0) -> Machined? {
        let f = part.features
        guard let (raw, rawRate) = AudioIO.mono(part.path, seconds: min(8, f.onset + f.hit + 0.6)) else { return nil }
        let family = Family.of(key: key)
        let start = min(raw.count - 1, max(0, Int(f.onset * rawRate) - Int(rawRate * 0.0005)))
        let stop = min(raw.count, start + max(48, Int((f.hit + 0.004) * rawRate)))
        var x = Array(raw[start..<stop])
        // Some recordings sit beside zero. On a loud bass note that would push the speaker, not play it.
        let offset = x.reduce(0, +) / Float(max(x.count, 1))
        for i in x.indices { x[i] -= offset }

        var ratio = 1.0
        if let note = note(forKey: key), f.pitch > 0 {
            ratio = note / Double(f.pitch)
            // A bass note may come from two octaves up; a tone should stay recognisable.
            if family == .tones { while ratio > 2.2 { ratio /= 2 }; while ratio < 0.42 { ratio *= 2 } }
        } else if family == .thuds {
            // Anything can become a drum if it is dropped far enough.
            let centre = f.clarity > 0.85 && f.pitch > 0 ? Double(f.pitch) : Double(f.brightness) * 0.45
            let target = [52.0, 62, 74, 92, 118][key - family.keyRange.lowerBound]
            ratio = min(1.15, max(0.22, target / max(centre, 20)))
        } else if family == .ticks, f.brightness < 4200 {
            ratio = min(2.6, Double(5200 / max(f.brightness, 600)))
        }
        if copy > 0, family == .ticks || family == .snaps { ratio *= pow(2, Double(copy) / 6) }
        x = AudioIO.resample(x, ratio: ratio * rawRate / rate)

        switch family {
        case .thuds: highpass(&x, 28); lowpass(&x, 2600 + 900 * Float(key - family.keyRange.lowerBound)); fade(&x, seconds: 0.45, tail: 0.18)
        case .bass: highpass(&x, 28); lowpass(&x, 1100); fade(&x, seconds: 0.7, tail: 0.25)
        case .ticks: highpass(&x, 1800); fade(&x, seconds: 0.22, tail: 0.08)
        case .snaps: highpass(&x, 140); fade(&x, seconds: 0.5, tail: 0.16)
        case .tones: highpass(&x, 90); fade(&x, seconds: 1.8, tail: 0.5)
        }
        level(&x, for: family)
        guard x.contains(where: { abs($0) > 1e-4 }), x.allSatisfy(\.isFinite) else { return nil }
        var cam = Cam.cut(from: x)
        // As loud as the first, so as large as the first: size already means loudness.
        cam.marks = copy
        return Machined(samples: x, cam: cam, ratio: ratio)
    }

    /// The most of a sound that is played in the catalogue.
    static let longest = 10.0

    /// How long `original` will play, without reading the file.
    public static func originalSeconds(_ part: Part) -> Double {
        // The measured length leaves out the silence at both ends. The length of a long file does not.
        max(0.01, part.length.map { min(longest, $0) - part.features.onset } ?? part.features.duration)
    }

    /// The whole sound as its app would play it, for listening in the catalogue.
    public static func original(_ part: Part) -> Machined? {
        guard let (raw, rawRate) = AudioIO.mono(part.path, seconds: longest) else { return nil }
        let start = min(raw.count - 1, max(0, Int(part.features.onset * rawRate)))
        var x = AudioIO.resample(Array(raw[start...].prefix(max(64, Int(originalSeconds(part) * rawRate)))), ratio: rawRate / rate)
        fade(&x, seconds: longest, tail: 0.05)
        level(&x, for: .tones)
        return Machined(samples: x, cam: Cam.cut(from: x), ratio: 1)
    }

    static func lowpass(_ x: inout [Float], _ hz: Float) {
        let a = 1 - exp(-2 * Float.pi * hz / Float(rate))
        for _ in 0..<2 { var y: Float = 0; for i in x.indices { y += a * (x[i] - y); x[i] = y } }
    }

    static func highpass(_ x: inout [Float], _ hz: Float) {
        let a = 1 - exp(-2 * Float.pi * hz / Float(rate))
        var y: Float = 0
        for i in x.indices { y += a * (x[i] - y); x[i] -= y }
    }

    static func fade(_ x: inout [Float], seconds: Double, tail: Double) {
        let n = min(x.count, Int(seconds * rate))
        x.removeLast(x.count - n)
        let attack = min(24, n / 4), t = min(n / 2, Int(tail * rate))
        for i in 0..<attack { x[i] *= Float(i) / Float(attack) }
        for i in 0..<t {
            let k = Float(i) / Float(t)
            x[n - 1 - i] *= k * k * (3 - 2 * k)
        }
    }

    /// Match the loudest 60 ms to a level per family, then keep peaks inside the headroom.
    static func level(_ x: inout [Float], for family: Family) {
        let w = min(x.count, Int(rate * 0.06))
        guard w > 8 else { return }
        var best: Float = 0
        x.withUnsafeBufferPointer { b in
            var i = 0
            while i + w <= x.count { var r: Float = 0; vDSP_rmsqv(b.baseAddress! + i, 1, &r, vDSP_Length(w)); best = max(best, r); i += w / 2 }
        }
        let target: Float = switch family {
        case .tones: 0.13
        case .ticks: 0.055
        case .snaps: 0.15
        case .thuds: 0.30
        case .bass: 0.20
        }
        var g = target / max(best, 1e-5)
        var peak: Float = 0
        vDSP_maxmgv(x, 1, &peak, vDSP_Length(x.count))
        let ceiling: Float = family == .ticks ? 0.5 : 0.92
        if peak * g > ceiling { g = ceiling / peak }
        vDSP_vsmul(x, 1, &g, &x, 1, vDSP_Length(x.count))
    }
}
