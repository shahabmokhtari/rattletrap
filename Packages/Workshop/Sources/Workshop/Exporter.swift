import AVFoundation

public enum Exporter {
    /// Writes 24-bit WAV or AAC, chosen by the extension.
    public static func write(left: [Float], right: [Float], to url: URL) throws {
        let aac = ["m4a", "mp4"].contains(url.pathExtension.lowercased())
        var settings: [String: Any] = [AVSampleRateKey: Machinist.rate, AVNumberOfChannelsKey: 2]
        if aac {
            settings[AVFormatIDKey] = kAudioFormatMPEG4AAC
            settings[AVEncoderBitRateKey] = 256_000
        } else {
            settings[AVFormatIDKey] = kAudioFormatLinearPCM
            settings[AVLinearPCMBitDepthKey] = 24
            settings[AVLinearPCMIsFloatKey] = false
        }
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let count = AVAudioFrameCount(left.count)
        guard let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: count), let d = b.floatChannelData else {
            throw CocoaError(.fileWriteUnknown)
        }
        b.frameLength = count
        left.withUnsafeBufferPointer { d[0].update(from: $0.baseAddress!, count: left.count) }
        right.withUnsafeBufferPointer { d[1].update(from: $0.baseAddress!, count: right.count) }
        try file.write(from: b)
    }
}
