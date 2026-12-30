import AVFoundation
import SoundAnalysis

/// Apple's on-device sound classifier, used to keep speech off the bench and to say what a part resembles.
public final class Hearing: NSObject, SNResultsObserving, @unchecked Sendable {
    public struct Verdict: Codable, Sendable, Equatable {
        /// Plain words such as "camera" or "bell", most likely first.
        public var resembles: [String]
        public var speech: Float
        public init(resembles: [String], speech: Float) { self.resembles = resembles; self.speech = speech }
    }

    /// Where each sound lies in the stream, in frames, and how sure the classifier was of each guess: at its best, and added up.
    private var slots: [(range: Range<Int64>, best: [String: Double], sum: [String: Double])] = []

    public func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let c = result as? SNClassificationResult else { return }
        let from = Int64((c.timeRange.start.seconds * Self.rate).rounded()), to = Int64((c.timeRange.end.seconds * Self.rate).rounded())
        // A window that reaches into the next sound says nothing about either.
        guard let i = slots.lastIndex(where: { $0.range.lowerBound <= from }), to <= slots[i].range.upperBound else { return }
        for k in c.classifications.prefix(12) {
            slots[i].best[k.identifier] = max(slots[i].best[k.identifier] ?? 0, k.confidence)
            slots[i].sum[k.identifier, default: 0] += k.confidence
        }
    }

    private static let rate = 48_000.0
    private static let vague: Set<String> = ["music", "silence", "speech", "sound_effect", "noise"]

    public static func listen(to part: Part) -> Verdict? { listen(to: [part])[0] }

    /// Listens to many sounds, laid end to end. Getting the classifier ready takes far longer than listening to a sound, so it is done once.
    public static func listen(to parts: [Part]) -> [Verdict?] {
        let none = [Verdict?](repeating: nil, count: parts.count)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let request = try? SNClassifySoundRequest(classifierIdentifier: .version1) else { return none }
        // It listens a second at a time, every half second. Left alone it waits for three seconds, and has nothing at all to say
        // about anything shorter.
        request.windowDuration = CMTime(seconds: 1, preferredTimescale: 48_000)
        request.overlapFactor = 0.5
        let stream = SNAudioStreamAnalyzer(format: format), ear = Hearing()
        guard (try? stream.add(request, withObserver: ear)) != nil else { return none }
        let half = Int(rate / 2)
        var at: Int64 = 0, slot = [Int?](repeating: nil, count: parts.count)
        for (n, part) in parts.enumerated() {
            guard let (read, was) = AudioIO.mono(part.path, seconds: 3), !read.isEmpty else { continue }
            let x = was == rate ? read : AudioIO.resample(read, ratio: was / rate)
            // Every sound begins with a window. Short ones sit in silence.
            let frames = max(2, (x.count + half - 1) / half) * half
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else { continue }
            buffer.frameLength = AVAudioFrameCount(frames)
            let gain = 0.7 / max(part.features.peak, 0.001), out = buffer.floatChannelData![0]
            for i in 0..<frames { out[i] = i < x.count ? x[i] * gain : 0 }
            slot[n] = ear.slots.count
            ear.slots.append((at..<at + Int64(frames), [:], [:]))
            stream.analyze(buffer, atAudioFramePosition: at)
            at += Int64(frames)
        }
        stream.completeAnalysis()
        return slot.map { $0.map { verdict(best: ear.slots[$0].best, sum: ear.slots[$0].sum) } }
    }

    private static func verdict(best: [String: Double], sum: [String: Double]) -> Verdict {
        // What holds for the whole sound comes before what one second of it might be.
        let words = sum.filter { best[$0.key]! > 0.25 && !vague.contains($0.key) }.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(3).map { $0.key.replacingOccurrences(of: "_", with: " ") }
        // One second of talking is talking.
        let speech = ["speech", "singing", "whispering", "shout"].compactMap { best[$0] }.max() ?? 0
        return Verdict(resembles: Array(words), speech: Float(speech))
    }
}
