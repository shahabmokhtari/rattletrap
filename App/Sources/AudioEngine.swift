import AVFoundation
import CoreAudio
import Workshop

/// Owns the output device and feeds it from the mixer. Sleeps when there is nothing to play.
@MainActor final class AudioEngine {
    let mixer = Mixer()
    private(set) var failure: String?
    var onFailureChange: (() -> Void)?
    /// The output changed and the engine was started again.
    var onRestart: (() -> Void)?
    let engine = AVAudioEngine()
    private var node: AVAudioSourceNode?
    private var observer: (any NSObjectProtocol)?
    private var lastUse = ContinuousClock.now
    /// Seconds between a rendered sample and the moment it is heard.
    private(set) var latency = 0.0
    var volume: Float = 1 { didSet { engine.mainMixerNode.outputVolume = volume } }

    init() {
        let format = AVAudioFormat(standardFormatWithSampleRate: Machinist.rate, channels: 2)!
        let node = Self.source(mixer, format)
        self.node = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.deviceChanged() }
        }
    }

    // Built outside the main actor: this closure runs on the audio thread and must not inherit isolation.
    private nonisolated static func source(_ mixer: Mixer, _ format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, stamp, frames, list in
            let b = UnsafeMutableAudioBufferListPointer(list)
            guard b.count >= 2, let l = b[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = b[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let host = stamp.pointee.mFlags.contains(.hostTimeValid) ? stamp.pointee.mHostTime : mach_absolute_time()
            mixer.render(left: l, right: r, frames: Int(frames), time: AVAudioTime.seconds(forHostTime: host))
            return noErr
        }
    }

    static var now: Double { AVAudioTime.seconds(forHostTime: mach_absolute_time()) }

    /// Makes sure the device is running before a sound is asked for.
    func wake() {
        lastUse = .now
        guard !engine.isRunning else { return }
        shortenBuffer()
        do {
            engine.mainMixerNode.outputVolume = volume
            engine.prepare()
            try engine.start()
            latency = engine.outputNode.presentationLatency
            report(nil)
        } catch {
            report("This Mac has no sound output right now. Connect or choose one in Sound settings.")
        }
    }

    /// Called now and then by the bench. A quiet engine still costs power.
    func sleepIfIdle(playing: Bool) {
        if playing { lastUse = .now; return }
        if engine.isRunning, ContinuousClock.now - lastUse > .seconds(12) { engine.pause() }
    }

    var isRunning: Bool { engine.isRunning }

    private func deviceChanged() {
        guard !engine.isRunning else { return }
        let recent = ContinuousClock.now - lastUse < .seconds(12)
        if recent { wake(); onRestart?() }
    }

    private func report(_ text: String?) {
        guard text != failure else { return }
        failure = text; onFailureChange?()
    }

    /// 256 frames is about 5 ms: a key feels like a key.
    private func shortenBuffer() {
        var device = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var where_ = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &where_, 0, nil, &size, &device) == noErr, device != 0 else { return }
        var frames: UInt32 = 256
        where_.mSelector = kAudioDevicePropertyBufferFrameSize
        AudioObjectSetPropertyData(device, &where_, 0, nil, UInt32(MemoryLayout<UInt32>.size), &frames)
    }
}
