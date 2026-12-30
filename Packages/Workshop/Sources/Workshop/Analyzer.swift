import AVFoundation
import Accelerate

public enum AudioIO {
    /// When the last thing louder than `floor` ends, looking from the end of the file back to `from`. Nil if there is nothing after that.
    static func lastSound(_ path: String, after from: Double, floor: Float) -> Double? {
        guard let f = try? AVAudioFile(forReading: URL(fileURLWithPath: path)) else { return nil }
        let rate = f.processingFormat.sampleRate, start = AVAudioFramePosition(from * rate), block = AVAudioFramePosition(rate)
        guard let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(block)) else { return nil }
        var end = f.length
        while end > start {
            let at = max(start, end - block)
            f.framePosition = at
            guard (try? f.read(into: b, frameCount: AVAudioFrameCount(end - at))) != nil, let d = b.floatChannelData else { return nil }
            for i in stride(from: Int(b.frameLength) - 1, through: 0, by: -1) where (0..<Int(b.format.channelCount)).contains(where: { abs(d[$0][i]) > floor }) {
                return Double(at + AVAudioFramePosition(i) + 1) / rate
            }
            end = at
        }
        return nil
    }

    /// Decodes to mono. Returns nil for anything unreadable, empty or silent.
    public static func mono(_ path: String, seconds: Double) -> (samples: [Float], rate: Double)? {
        guard let f = try? AVAudioFile(forReading: URL(fileURLWithPath: path)) else { return nil }
        let rate = f.processingFormat.sampleRate
        guard rate >= 4000, f.length > 32 else { return nil }
        let n = AVAudioFrameCount(min(Double(f.length), rate * seconds))
        guard let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: n),
              (try? f.read(into: b, frameCount: n)) != nil,
              let d = b.floatChannelData, b.frameLength > 32 else { return nil }
        let channels = Int(b.format.channelCount), count = Int(b.frameLength)
        var out = [Float](repeating: 0, count: count)
        for c in 0..<channels { vDSP_vadd(out, 1, d[c], 1, &out, 1, vDSP_Length(count)) }
        if channels > 1 {
            var k = 1 / Float(channels)
            vDSP_vsmul(out, 1, &k, &out, 1, vDSP_Length(count))
        }
        return (out, rate)
    }

    /// Band-limited enough for percussion: 4-point Hermite, with a one-pole guard when shrinking.
    public static func resample(_ x: [Float], ratio: Double) -> [Float] {
        guard x.count > 4, abs(ratio - 1) > 1e-6 else { return x }
        var src = x
        if ratio > 1.05 {
            let a = Float(1 - exp(-2.0 * Double.pi * min(0.45, 0.45 / ratio)))
            for _ in 0..<2 {
                var y: Float = 0
                for i in src.indices { y += a * (src[i] - y); src[i] = y }
            }
        }
        let n = Int(Double(x.count - 1) / ratio)
        var out = [Float](repeating: 0, count: max(n, 1))
        src.withUnsafeBufferPointer { s in
            for i in 0..<out.count {
                let p = Double(i) * ratio, k = Int(p), t = Float(p - Double(k))
                let a = s[max(k - 1, 0)], b = s[k], c = s[min(k + 1, s.count - 1)], d = s[min(k + 2, s.count - 1)]
                let c1 = 0.5 * (c - a), c2 = a - 2.5 * b + 2 * c - 0.5 * d, c3 = 0.5 * (d - a) + 1.5 * (b - c)
                out[i] = ((c3 * t + c2) * t + c1) * t + b
            }
        }
        return out
    }
}

public enum Analyzer {
    static let readSeconds = 6.0
    private static let fftLog2: vDSP_Length = 11
    nonisolated(unsafe) private static let fft = vDSP_create_fftsetup(fftLog2, FFTRadix(kFFTRadix2))!

    public static func analyze(path: String) -> Features? {
        guard let (x, rate) = AudioIO.mono(path, seconds: readSeconds) else { return nil }
        return analyze(x, rate: rate)
    }

    public static func analyze(_ raw: [Float], rate: Double) -> Features? {
        var peak: Float = 0
        vDSP_maxmgv(raw, 1, &peak, vDSP_Length(raw.count))
        guard peak > 0.001, peak.isFinite else { return nil }
        let floor = peak * 0.02
        guard let start = raw.firstIndex(where: { abs($0) > floor }),
              let end = raw.lastIndex(where: { abs($0) > floor }), end - start > 24 else { return nil }
        let x = Array(raw[start...end])

        let env = envelope(x, rate: rate)
        let hit = firstHit(env)
        let hitSamples = min(x.count, max(64, Int(hit * rate)))

        let N = 1 << Int(fftLog2), half = N / 2
        var power = [Float](repeating: 0, count: half)
        var re = [Float](repeating: 0, count: N), im = re
        var window = [Float](repeating: 0, count: N)
        vDSP_hann_window(&window, vDSP_Length(N), Int32(vDSP_HANN_DENORM))
        let limit = min(hitSamples, Int(rate * 0.4))
        var pos = 0
        repeat {
            for i in 0..<N { re[i] = pos + i < x.count ? x[pos + i] : 0; im[i] = 0 }
            // The first frame keeps its attack: a window would erase the click that defines it.
            if pos > 0 { vDSP_vmul(re, 1, window, 1, &re, 1, vDSP_Length(N)) }
            re.withUnsafeMutableBufferPointer { r in
                im.withUnsafeMutableBufferPointer { q in
                    var z = DSPSplitComplex(realp: r.baseAddress!, imagp: q.baseAddress!)
                    vDSP_fft_zip(fft, &z, 1, fftLog2, FFTDirection(FFT_FORWARD))
                }
            }
            for i in 0..<half { power[i] += re[i] * re[i] + im[i] * im[i] }
            pos += half
        } while pos < limit

        let hz = Float(rate) / Float(N)
        var total: Float = 1e-12, centre: Float = 0, low: Float = 0, logs: Float = 0
        for i in 1..<half {
            let f = Float(i) * hz
            total += power[i]; centre += power[i] * f
            if f < 200 { low += power[i] }
            logs += log(power[i] + 1e-12)
        }
        let flat = exp(logs / Float(half - 1)) / (total / Float(half - 1))
        let (pitch, clarity) = pitch(x, rate: rate, hit: hitSamples)

        let loudest = env.values.indices.max { env.values[$0] < env.values[$1] } ?? 0
        let gone = env.values[loudest...].firstIndex { $0 < env.values[loudest] * 0.1 } ?? env.values.count
        return Features(duration: Double(x.count) / rate, hit: hit, onset: Double(start) / rate, peak: peak,
                        brightness: centre / total, weight: low / total, noisiness: min(1, flat),
                        pitch: pitch, clarity: clarity, decay: Float(Double(gone - loudest) * env.step))
    }

    /// RMS every 5 ms.
    static func envelope(_ x: [Float], rate: Double) -> (values: [Float], step: Double) {
        let hop = max(16, Int(rate * 0.005))
        var out: [Float] = []
        out.reserveCapacity(x.count / hop + 1)
        x.withUnsafeBufferPointer { b in
            var i = 0
            while i < x.count {
                var r: Float = 0
                vDSP_rmsqv(b.baseAddress! + i, 1, &r, vDSP_Length(min(hop, x.count - i)))
                out.append(r); i += hop
            }
        }
        return (out, Double(hop) / rate)
    }

    /// Where the second note starts, so that one note of a ringtone can be used on its own.
    static func firstHit(_ env: (values: [Float], step: Double)) -> Double {
        let v = env.values
        guard let top = v.max(), top > 0 else { return 0 }
        let guardSteps = Int(0.07 / env.step)
        var valley = Float.infinity
        for i in v.indices where i > guardSteps {
            valley = min(valley, v[i])
            if v[i] > top * 0.22, v[i] > valley * 2.2 { return Double(max(1, i - 2)) * env.step }
        }
        return Double(v.count) * env.step
    }

    /// Normalised autocorrelation. Takes the shortest strong lag, so octaves stay put.
    static func pitch(_ x: [Float], rate: Double, hit: Int) -> (Float, Float) {
        let start = min(hit / 4, Int(rate * 0.025))
        let W = min(Int(rate * 0.06), (hit - start) / 2)
        guard W > Int(rate * 0.004) else { return (0, 0) }
        let minLag = max(2, Int(rate / 2400)), maxLag = min(W, Int(rate / 50))
        guard maxLag > minLag + 2 else { return (0, 0) }
        var r = [Float](repeating: 0, count: maxLag + 1)
        x.withUnsafeBufferPointer { b in
            let p = b.baseAddress! + start
            var e0: Float = 0
            vDSP_svesq(p, 1, &e0, vDSP_Length(W))
            for lag in 1...maxLag {
                var c: Float = 0, e: Float = 0
                vDSP_dotpr(p, 1, p + lag, 1, &c, vDSP_Length(W))
                vDSP_svesq(p + lag, 1, &e, vDSP_Length(W))
                r[lag] = c / ((e0 * e).squareRoot() + 1e-9)
            }
        }
        // Skip the slope that every signal has around lag zero.
        var i = 1
        while i < maxLag, r[i] > 0 { i += 1 }
        i = max(i, minLag)
        guard i < maxLag else { return (0, 0) }
        guard let best = r[i...maxLag].max(), best > 0.3 else { return (0, max(0, r[i...maxLag].max() ?? 0)) }
        var lag = i
        while lag < maxLag, !(r[lag] >= best * 0.94 && r[lag] >= r[lag - 1] && r[lag] >= r[lag + 1]) { lag += 1 }
        guard lag > 1, lag < maxLag else { return (0, 0) }
        let a = r[lag - 1], b = r[lag], c = r[lag + 1]
        let bend = a - 2 * b + c
        let shift = abs(bend) > 1e-9 ? 0.5 * (a - c) / bend : 0
        return (Float(rate) / (Float(lag) + shift), min(1, b))
    }
}
