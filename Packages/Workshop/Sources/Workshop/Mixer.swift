import Foundation

/// The whole machine: voices, sequencer, room and output stage. `render` runs on the audio thread and
/// also produces exports, so what you save is what you heard.
///
/// Threading: every public method except `render` belongs to one control thread; `render` belongs to
/// one audio thread. They only meet in two lock-free rings.
public final class Mixer: @unchecked Sendable {
    public struct Event: Sendable {
        public enum Kind: UInt8, Sendable { case struck, stepped, stopped }
        public var kind: Kind
        public var key = 0
        public var velocity: Float = 0
        /// Step of the loop, or -1 when the machine is not running.
        public var step = -1
        /// The hit was written into the loop.
        public var recorded = false
        public var byHand = false
        /// Host time in seconds at which it leaves the speakers.
        public var time = 0.0
    }

    /// Extra slot used to audition a sound from the catalogue.
    public static let auditionKey = keyCount
    static let slotCount = keyCount + 1

    private enum Op: UInt8 { case load, strike, cell, start, stop, tempo, swing, hush, quiet, mutes }
    private struct Command: BitwiseCopyable {
        var op: Op
        var a = 0, b = 0
        var x: Float = 0
        var flag = false
        var ptr: UnsafeMutablePointer<Float>?
    }
    private struct Notice: BitwiseCopyable {
        var isFree = false
        var ptr: UnsafeMutablePointer<Float>?
        var kind: UInt8 = 0
        var key = 0, step = -1
        var velocity: Float = 0
        var recorded = false, byHand = false
        var time = 0.0
    }
    private struct Slot { var ptr: UnsafeMutablePointer<Float>?; var count = 0 }
    private struct Voice {
        var ptr: UnsafeMutablePointer<Float>?
        var count = 0, pos = 0, key = -1
        var left: Float = 0, right: Float = 0, send: Float = 0
        var fade: Float = 1, fading = false, ducks = false
    }
    private struct Cell { var key: Int32 = -1; var velocity: Float = 0 }

    private let commands = Ring<Command>(capacityPowerOfTwo: 8192, filler: Command(op: .hush))
    private let notices = Ring<Notice>(capacityPowerOfTwo: 8192, filler: Notice())
    private let rate: Double

    // Audio thread state.
    private let slots: UnsafeMutablePointer<Slot>
    private let voices: UnsafeMutablePointer<Voice>
    private static let voiceCount = 56
    private let cells: UnsafeMutablePointer<Cell>
    private let skip: UnsafeMutablePointer<Int>
    private let retired: UnsafeMutablePointer<UnsafeMutablePointer<Float>?>
    private static let retiredCount = 512
    private var running = false
    private var phase = 0.0
    private var next = 0
    private var tempo = 100.0
    private var mutes = 0
    private var swing = 0.0
    private var duck: Float = 0
    private let room: Room

    public init(rate: Double = Machinist.rate) {
        self.rate = rate
        slots = .allocate(capacity: Mixer.slotCount); slots.initialize(repeating: Slot(), count: Mixer.slotCount)
        voices = .allocate(capacity: Mixer.voiceCount); voices.initialize(repeating: Voice(), count: Mixer.voiceCount)
        let n = Family.allCases.count
        cells = .allocate(capacity: n * Groove.steps); cells.initialize(repeating: Cell(), count: n * Groove.steps)
        skip = .allocate(capacity: n); skip.initialize(repeating: -1, count: n)
        retired = .allocate(capacity: Mixer.retiredCount); retired.initialize(repeating: nil, count: Mixer.retiredCount)
        room = Room(rate: rate)
    }

    deinit {
        // Both threads are finished with us, so whatever is still in flight is ours to free.
        while let c = commands.pop() { if c.op == .load { c.ptr?.deallocate() } }
        while let n = notices.pop() { if n.isFree { n.ptr?.deallocate() } }
        for i in 0..<Mixer.slotCount { slots[i].ptr?.deallocate() }
        for i in 0..<Mixer.retiredCount { retired[i]?.deallocate() }
        slots.deallocate(); voices.deallocate(); cells.deallocate(); skip.deallocate(); retired.deallocate()
    }

    // MARK: Control thread

    /// Puts a sound under a key. The old one rings out before its memory is released.
    public func load(_ samples: [Float]?, key: Int) {
        guard (0..<Mixer.slotCount).contains(key) else { return }
        guard let samples, !samples.isEmpty else { send(Command(op: .load, a: key)); return }
        let p = UnsafeMutablePointer<Float>.allocate(capacity: samples.count)
        samples.withUnsafeBufferPointer { p.initialize(from: $0.baseAddress!, count: samples.count) }
        if !send(Command(op: .load, a: key, b: samples.count, ptr: p)) { p.deallocate() }
    }

    public func strike(_ key: Int, velocity: Float = 1, record: Bool = false) {
        guard (0..<Mixer.slotCount).contains(key) else { return }
        send(Command(op: .strike, a: key, x: min(1, max(0, velocity)), flag: record))
    }

    public func set(_ groove: Groove) {
        send(Command(op: .tempo, x: Float(groove.tempo)))
        send(Command(op: .swing, x: Float(groove.swing)))
        setMutes(groove.mutes)
        for f in Family.allCases { for s in 0..<Groove.steps { set(groove[f, s], family: f, step: s) } }
    }
    public func set(_ peg: Peg?, family: Family, step: Int) {
        guard (0..<Groove.steps).contains(step) else { return }
        send(Command(op: .cell, a: family.rawValue * Groove.steps + step, b: peg?.key ?? -1, x: peg?.velocity ?? 0))
    }
    public func start() { send(Command(op: .start)) }
    public func stop() { send(Command(op: .stop)) }
    /// Fades every ringing sound.
    public func hush() { send(Command(op: .hush)) }
    /// Ends what one key is sounding, without a click.
    public func quiet(_ key: Int) { send(Command(op: .quiet, a: key)) }

    @discardableResult private func send(_ c: Command) -> Bool { commands.push(c) }

    public func setTempo(_ t: Double) { send(Command(op: .tempo, x: Float(t))) }
    public func setMutes(_ m: Int?) { send(Command(op: .mutes, a: m ?? 0)) }
    public func setSwing(_ s: Double) { send(Command(op: .swing, x: Float(s))) }

    /// Applies waiting commands while no audio thread is running, so the ring cannot fill up in silence.
    /// Only call this when the engine is stopped.
    public func pump() {
        while let c = commands.pop() { if c.op != .strike { apply(c, time: 0) } }
        collect()
        drain { _ in }
    }

    /// Collects what happened since the last call and frees memory the audio thread has finished with.
    public func drain(_ body: (Event) -> Void) {
        while let n = notices.pop() {
            if n.isFree { n.ptr?.deallocate(); continue }
            guard let kind = Event.Kind(rawValue: n.kind) else { continue }
            body(Event(kind: kind, key: n.key, velocity: n.velocity, step: n.step, recorded: n.recorded, byHand: n.byHand, time: n.time))
        }
    }

    // MARK: Audio thread

    /// Adds nothing, allocates nothing: overwrites `frames` samples in both channels.
    /// - Parameter time: host time in seconds of the first frame.
    public func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int, time: Double) {
        while let c = commands.pop() { apply(c, time: time) }
        for i in 0..<frames { left[i] = 0; right[i] = 0 }
        let perFrame = tempo / 60 * 4 / rate
        var done = 0
        while done < frames {
            var n = frames - done
            if running {
                var wait = Int(((onset(next) - phase) / perFrame).rounded(.up))
                if wait <= 0 {
                    fire(next, time: time + Double(done) / rate)
                    next += 1
                    if next == Groove.steps { next = 0; phase -= Double(Groove.steps) }
                    wait = Int(((onset(next) - phase) / perFrame).rounded(.up))
                    if wait <= 0 { continue }
                }
                n = min(n, wait)
                phase += Double(n) * perFrame
            }
            mix(left + done, right + done, n)
            done += n
        }
        collect()
    }

    private func onset(_ step: Int) -> Double { Double(step) + (step % 2 == 1 ? swing / 3 : 0) }

    private func apply(_ c: Command, time: Double) {
        switch c.op {
        case .load:
            if let old = slots[c.a].ptr { retire(old) }
            slots[c.a] = Slot(ptr: c.ptr, count: c.b)
        case .strike:
            var step = -1, wrote = false
            if running {
                // Which hole is closest to this instant? Late hits belong to the one just passed.
                let p = phase < 0 ? phase + Double(Groove.steps) : phase
                var gap = Double.infinity
                for s in 0...Groove.steps {
                    let d = abs((s == Groove.steps ? Double(s) : onset(s)) - p)
                    if d < gap { gap = d; step = s % Groove.steps }
                }
                if c.flag, c.a < keyCount {
                    let lane = Mixer.lane(c.a)
                    cells[lane * Groove.steps + step] = Cell(key: Int32(c.a), velocity: c.x)
                    // Played early: the hand already made this sound, so the machine must not repeat it.
                    if step == next { skip[lane] = step }
                    wrote = true
                }
            }
            sound(c.a, c.x)
            _ = notices.push(Notice(kind: Event.Kind.struck.rawValue, key: c.a, step: step, velocity: c.x, recorded: wrote, byHand: true, time: time))
        case .cell: cells[c.a] = Cell(key: Int32(c.b), velocity: c.x)
        case .start:
            running = true; phase = 0; next = 0
            for l in 0..<Family.allCases.count { skip[l] = -1 }
        case .stop:
            running = false
            _ = notices.push(Notice(kind: Event.Kind.stopped.rawValue, time: time))
        case .tempo: tempo = Double(c.x)
        case .swing: swing = Double(c.x)
        case .mutes: mutes = c.a
        case .hush:
            for v in 0..<Mixer.voiceCount where voices[v].ptr != nil { voices[v].fading = true }
        case .quiet:
            for v in 0..<Mixer.voiceCount where voices[v].ptr != nil && voices[v].key == c.a { voices[v].fading = true }
        }
    }

    private static func lane(_ key: Int) -> Int { key < 30 ? key / 10 : (key < 35 ? 3 : 4) }

    private func fire(_ step: Int, time: Double) {
        _ = notices.push(Notice(kind: Event.Kind.stepped.rawValue, step: step, time: time))
        for lane in 0..<Family.allCases.count {
            let cell = cells[lane * Groove.steps + step]
            if skip[lane] == step { skip[lane] = -1; continue }
            guard cell.key >= 0, mutes & (1 << lane) == 0 else { continue }
            sound(Int(cell.key), cell.velocity)
            _ = notices.push(Notice(kind: Event.Kind.struck.rawValue, key: Int(cell.key), step: step, velocity: cell.velocity, time: time))
        }
    }

    private func sound(_ key: Int, _ velocity: Float) {
        let slot = slots[key]
        guard let ptr = slot.ptr, slot.count > 0 else { return }
        var free = -1, oldest = 0, most = -1
        let lane = key < keyCount ? Mixer.lane(key) : 0
        for v in 0..<Mixer.voiceCount {
            if voices[v].ptr == nil { if free < 0 { free = v }; continue }
            // One bell can ring once; bass notes also cut each other off, as on a single string.
            if voices[v].key == key || (lane == 4 && voices[v].key >= 35 && voices[v].key < keyCount) { voices[v].fading = true }
            if voices[v].pos > most { most = voices[v].pos; oldest = v }
        }
        let column = Float(key % 10) / 9 * 2 - 1
        let pan: Float, send: Float
        switch key == Mixer.auditionKey ? 9 : lane {
        case 0: pan = column * 0.55; send = 0.26
        case 1: pan = -column * 0.5; send = 0.07
        case 2: pan = column * 0.25; send = 0.14
        case 3: pan = 0; send = 0.02
        case 4: pan = 0; send = 0.02
        default: pan = 0; send = 0.04
        }
        let angle = (pan + 1) * Float.pi / 4, gain = velocity * velocity * 0.35 + velocity * 0.65
        voices[free >= 0 ? free : oldest] = Voice(ptr: ptr, count: slot.count, pos: 0, key: key,
                                                  left: cos(angle) * gain * 1.41, right: sin(angle) * gain * 1.41,
                                                  send: send, fade: 1, fading: false, ducks: lane == 0 || lane == 4)
        if lane == 3, key < keyCount { duck = max(duck, 0.38 * velocity) }
    }

    private func mix(_ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, _ n: Int) {
        let recover = Float(exp(-1 / (0.09 * rate))), release = Float(1 / (0.006 * rate))
        for i in 0..<n {
            var l: Float = 0, r: Float = 0, s: Float = 0
            let open = 1 - duck
            duck *= recover
            for v in 0..<Mixer.voiceCount {
                guard let p = voices[v].ptr else { continue }
                var x = p[voices[v].pos] * voices[v].fade
                if voices[v].ducks { x *= open }
                l += x * voices[v].left; r += x * voices[v].right; s += x * voices[v].send
                voices[v].pos += 1
                if voices[v].fading { voices[v].fade -= release }
                if voices[v].pos >= voices[v].count || voices[v].fade <= 0 { voices[v].ptr = nil }
            }
            let (a, b) = room.process(s)
            left[i] = Mixer.soften(l + a); right[i] = Mixer.soften(r + b)
        }
    }

    /// Clean below -4 dB, rounded above, never past full scale.
    @inline(__always) private static func soften(_ x: Float) -> Float {
        let a = abs(x)
        guard a > 0.62 else { return x }
        let y = 0.62 + 0.36 * tanh((a - 0.62) / 0.36)
        return x < 0 ? -y : y
    }

    private func retire(_ p: UnsafeMutablePointer<Float>) {
        for i in 0..<Mixer.retiredCount where retired[i] == nil { retired[i] = p; return }
        // Five hundred sounds replaced while all still ring cannot happen with 56 voices.
        for v in 0..<Mixer.voiceCount where voices[v].ptr == p { voices[v].ptr = nil }
        _ = notices.push(Notice(isFree: true, ptr: p))
    }

    private func collect() {
        for i in 0..<Mixer.retiredCount {
            guard let p = retired[i] else { continue }
            var busy = false
            for v in 0..<Mixer.voiceCount where voices[v].ptr == p { busy = true; break }
            if !busy, notices.push(Notice(isFree: true, ptr: p)) { retired[i] = nil }
        }
    }

    // MARK: Export

    /// Plays the loop offline and lets the last sounds ring out.
    public static func export(groove: Groove, sounds: [Int: [Float]], loops: Int) -> (left: [Float], right: [Float]) {
        let m = Mixer()
        for (k, s) in sounds { m.load(s, key: k) }
        m.set(groove)
        m.start()
        let body = Int((groove.length * Double(max(1, loops)) * Machinist.rate).rounded()), tail = Int(Machinist.rate * 1.8)
        var l = [Float](repeating: 0, count: body + tail), r = l
        l.withUnsafeMutableBufferPointer { lp in
            r.withUnsafeMutableBufferPointer { rp in
                var i = 0
                while i < body + tail {
                    // Stop just short of the next downbeat, or the tail would open a new loop.
                    if i == body - 1 { m.stop() }
                    let limit = i < body - 1 ? body - 1 : body + tail
                    let n = min(512, limit - i)
                    m.render(left: lp.baseAddress! + i, right: rp.baseAddress! + i, frames: n, time: Double(i) / Machinist.rate)
                    m.drain { _ in }
                    i += n
                }
            }
        }
        return (l, r)
    }
}

/// A small workshop: eight delay lines, soft walls.
final class Room {
    private let buffer: UnsafeMutablePointer<Float>
    private let offsets: [Int], lengths: [Int]
    private let index: UnsafeMutablePointer<Int>
    private let damp: UnsafeMutablePointer<Float>
    private let gains: UnsafeMutablePointer<Float>
    private let off: UnsafeMutablePointer<Int>, len: UnsafeMutablePointer<Int>
    private var idle = 0

    init(rate: Double) {
        lengths = [1031, 1327, 1523, 1871, 2053, 2311, 2539, 2903].map { Int(Double($0) * rate / 48_000) }
        var o: [Int] = [], sum = 0
        for l in lengths { o.append(sum); sum += l }
        offsets = o
        buffer = .allocate(capacity: sum); buffer.initialize(repeating: 0, count: sum)
        index = .allocate(capacity: 8); index.initialize(repeating: 0, count: 8)
        damp = .allocate(capacity: 8); damp.initialize(repeating: 0, count: 8)
        gains = .allocate(capacity: 8); off = .allocate(capacity: 8); len = .allocate(capacity: 8)
        for i in 0..<8 {
            // Falls 60 dB in 0.9 s whatever the length of the line.
            (gains + i).initialize(to: Float(pow(10, -3 * Double(lengths[i]) / rate / 0.9)))
            (off + i).initialize(to: offsets[i]); (len + i).initialize(to: lengths[i])
        }
    }
    deinit { buffer.deallocate(); index.deallocate(); damp.deallocate(); gains.deallocate(); off.deallocate(); len.deallocate() }

    @inline(__always) func process(_ x: Float) -> (Float, Float) {
        if x == 0 { idle += 1; if idle > 96_000 { return (0, 0) } } else { idle = 0 }
        var sum: Float = 0, l: Float = 0, r: Float = 0
        for i in 0..<8 {
            let y = buffer[off[i] + index[i]]
            damp[i] += 0.42 * (y - damp[i])
            sum += damp[i]
            if i & 1 == 0 { l += damp[i] } else { r += damp[i] }
        }
        for i in 0..<8 {
            var w = x + (damp[i] - sum * 0.25) * gains[i]
            if abs(w) < 1e-15 { w = 0 }
            buffer[off[i] + index[i]] = w
            index[i] += 1
            if index[i] == len[i] { index[i] = 0 }
        }
        return (l * 0.5, r * 0.5)
    }
}
