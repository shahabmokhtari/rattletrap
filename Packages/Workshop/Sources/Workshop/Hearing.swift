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

    private var best: [String: Double] = [:]

    public func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let c = result as? SNClassificationResult else { return }
        for k in c.classifications.prefix(12) { best[k.identifier] = max(best[k.identifier] ?? 0, k.confidence) }
    }

    private static let vague: Set<String> = ["music", "silence", "speech", "sound_effect", "noise"]

    public static func listen(to part: Part) -> Verdict? {
        guard var (raw, rate) = AudioIO.mono(part.path, seconds: 3) else { return nil }
        // Apple's analyser does not refuse very high sample rates, it brings the app down.
        if rate > 96_000 { raw = AudioIO.resample(raw, ratio: rate / 48_000); rate = 48_000 }
        // The model wants about a second; short sounds sit in silence.
        let x = raw + [Float](repeating: 0, count: max(0, Int(rate * 1.1) - raw.count))
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(x.count)),
              let request = try? SNClassifySoundRequest(classifierIdentifier: .version1) else { return nil }
        buffer.frameLength = AVAudioFrameCount(x.count)
        let gain = 0.7 / max(part.features.peak, 0.001)
        for i in x.indices { buffer.floatChannelData![0][i] = x[i] * gain }
        let stream = SNAudioStreamAnalyzer(format: format), ear = Hearing()
        guard (try? stream.add(request, withObserver: ear)) != nil else { return nil }
        stream.analyze(buffer, atAudioFramePosition: 0)
        stream.completeAnalysis()
        let words = ear.best.filter { $0.value > 0.25 && !vague.contains($0.key) }.sorted { $0.value > $1.value }
            .prefix(3).map { $0.key.replacingOccurrences(of: "_", with: " ") }
        let speech = ["speech", "singing", "whispering", "shout"].compactMap { ear.best[$0] }.max() ?? 0
        return Verdict(resembles: Array(words), speech: Float(speech))
    }
}
