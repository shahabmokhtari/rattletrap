import AppKit
import Observation
import Workshop

/// The machine as the user knows it: what is on it, whether it runs, and every change they can undo.
@MainActor @Observable final class Bench {
    struct State: Codable, Equatable {
        var kit = Kit()
        var groove = Groove()
        var scope: Source?
    }

    /// What is on disk between launches.
    private struct Saved: Codable {
        var kit: Kit, groove: Groove, scope: Source?
        var practice: Int?
        var strays: [String: [String]]?
    }

    /// Something the machine has to say. It takes over the nameplate until it has been read.
    struct Notice: Equatable {
        var title: String
        var line: String
        var isProblem = false
        var text: String { "\(title). \(line)" }
        static func plain(_ t: String, _ l: String) -> Notice { Notice(title: t, line: l) }
        static func problem(_ t: String, _ l: String) -> Notice { Notice(title: t, line: l, isProblem: true) }
    }

    let library: Library
    let audio = AudioEngine()
    @ObservationIgnored let stage = StageState()
    let undo = UndoManager()

    private(set) var state = State()
    private(set) var isRunning = false { didSet { followPointer() } }
    private(set) var isRecording = false
    /// The key whose part the nameplate describes.
    private(set) var shown: Int? { didSet { engrave() } }
    /// What the nameplate says about a key. A sound that is replaced keeps its name until the new disc has landed.
    struct Plate: Equatable { var key: Int; var part: Part; var ratio: Double?; var copy: Int }
    private(set) var plate: Plate?
    private func engrave(landed: Bool = false) {
        guard let k = shown, let p = kit.parts[k] else { if plate != nil { plate = nil }; return }
        if !landed, let plate, plate.key == k, plate.part != p { return }
        let new = Plate(key: k, part: p, ratio: sound(k)?.ratio, copy: kit.copy(k))
        if new != plate { plate = new }
    }
    private(set) var hasPlayed = false
    private(set) var hasRun = false
    private(set) var notice: Notice?
    private(set) var isStripping: String?
    private(set) var undoVersion = 0
    var isCatalogueOpen = false
    /// Counts requests to search, so that the field can take the caret each time.
    private(set) var searches = 0
    /// A sound picked in the catalogue, waiting for a key.
    var held: Part? {
        didSet {
            stage.isPlacing = held != nil
            // Placed or put back: it has been heard, and would only sound over what comes next.
            if held == nil, oldValue != nil { audio.mixer.quiet(Mixer.auditionKey) }
        }
    }
    /// Whether the user chose what the nameplate shows, or the machine did by playing it.
    private(set) var isShownByHand = false
    @ObservationIgnored private var isTrying = false
    @ObservationIgnored private var triedOut: [Part] = []
    /// Something was just recorded, and may not have been meant.
    private(set) var hasTake = false
    /// How much had been played when the last set of new sounds came in, while going back is still on the mind.
    private var newSetAt: Int?
    /// The key played by the peg under the pointer.
    var pointed: Int? { didSet { followPointer() } }
    /// While the machine stands still the headline speaks of the same key as the pointer, whatever has changed: where it is, what is under it, or the machine.
    private func followPointer() {
        if !isRunning, let k = pointed, shown != k || !isShownByHand { show(k) }
    }
    /// Whether a new peg would go under the pointer, which plays that key.
    var isPointingAtRoom = false
    /// The search field has the keyboard, so letters, space and return are only that.
    var isTyping = false
    /// The row whose name is under the pointer.
    var pointedRow: Family?
    /// How much this person has played, ever. The machine explains itself one line at a time, then stops.
    private(set) var practice = 0
    var hint: String? {
        if isRecording { return "What you play goes into the groove" }
        if hasTake, held == nil, !isCatalogueOpen { return "Command-Z takes back what you recorded" }
        if let n = newSetAt, practice < n + 8, practice < 121 { return "Command-Z brings the last sounds back" }
        return switch practice {
        case 0: "Every disc is one sound"
        case 1...12: "One turn is one play. Wide is loud."
        case 13...70: scope == nil ? "Drop an app here to hear only its sounds" : nil
        case 71...120: "Everything stays the way you leave it"
        case 121...200: "Send a groove, and your friend’s Mac plays it"
        default: nil
        }
    }

    var kit: Kit { state.kit }
    var groove: Groove { state.groove }
    var scope: Source? { state.scope }
    var isReady: Bool { !state.kit.isEmpty }

    @ObservationIgnored private var machined: [String: Machined] = [:]
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastHand = 0.0
    @ObservationIgnored private var isBuilding = false
    @ObservationIgnored private var wantsMore = false
    /// Where dropped sounds that are in no catalogue were. A work order leaves out the way to anything in the home folder,
    /// because it names the person, so this Mac remembers it instead.
    @ObservationIgnored private var strays: [String: [String]] = [:]
    private static func label(_ file: String, _ bytes: Int) -> String { "\(file)|\(bytes)" }
    /// The key last hit in each row by a person. What the groove or the opening flourish plays does not count.
    @ObservationIgnored private var lastByHand = [Int?](repeating: nil, count: 5)
    @ObservationIgnored private var lastSound = 0.0
    /// The last undo step is a take that is still being played, so the next hit joins it.
    @ObservationIgnored private var isTakeOpen = false
    /// Everything asked for gets a number. A request may only change the bench if nothing newer already has.
    @ObservationIgnored private var tickets = 0
    /// The newest request that has had its way. One that cannot fail settles at once; a file settles when it turns out to be good.
    @ObservationIgnored private var settled = 0 {
        didSet { requests.removeAll { $0.ticket < settled } }   // whatever is older will not come any more
    }
    private func ticket() -> Int { tickets += 1; return tickets }
    /// Loose sounds dropped during the first search wait for the bench to be set up.
    @ObservationIgnored private var isOpening = true
    @ObservationIgnored private var waiting: [() -> Void] = []
    /// What had settled when New Sounds was last asked for.
    @ObservationIgnored private var partsRequest = 0
    @ObservationIgnored private var tempoBurst: Double = 0
    /// When the bench last changed and when something was last typed. Command-Z takes back the later one.
    @ObservationIgnored private(set) var changedAt = ContinuousClock.now
    @ObservationIgnored var typedAt = ContinuousClock.now
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private let roots: @Sendable () -> [String]
    @ObservationIgnored private let stateStore: URL?
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    static let supportFolder = URL.applicationSupportDirectory.appending(path: "Percussive Maintenance")

    init(support: URL? = Bench.supportFolder, roots: @escaping @Sendable () -> [String] = { Prospector.roots() }) {
        library = Library(store: support?.appending(path: "parts.json"))
        stateStore = support?.appending(path: "bench.json")
        self.roots = roots
        undo.levelsOfUndo = 200
        // Every change is its own step, however quickly the next one follows.
        undo.groupsByEvent = false
        audio.mixer.set(state.groove)
        audio.onRestart = { [weak self] in self?.keepTime() }
        audio.onFailureChange = { [weak self] in
            guard let self else { return }
            if let f = self.audio.failure { self.say(.problem("No way to make a sound", f), for: nil) } else if self.notice?.isProblem == true { self.notice = nil }
        }
    }

    // MARK: Opening

    /// `ready` is called as soon as there is something to play, which can be long before the whole Mac has been searched again.
    func open(ready: () -> Void = {}) async {
        defer { isOpening = false; let w = waiting; waiting = []; w.forEach { $0() } }
        let remembered = await library.restore(), last = await renewed(await followed(loadState().flatMap { $0.kit.isEmpty ? nil : $0 }))
        if remembered {
            if let old = last {
                await put(old, style: .settle)
            } else {
                await firstKit()
            }
            ready()
            // Whatever was installed since last time joins in quietly.
            let roots = roots
            await library.look(roots: await Task.detached { roots() }.value)
            if library.parts.isEmpty { noSounds(); return }
            // A big new app can wait: the rest of it is listened to in the background.
            await library.hear(Array(library.newcomers.prefix(24)))
            if let last { await replaceMissing(from: last.kit) }
        } else {
            let roots = roots
            library.onPass = { [weak self] in self?.tryOut($0) }
            await library.look(roots: await Task.detached { roots() }.value)
            library.onPass = nil; triedOut = []
            if library.parts.isEmpty { noSounds(); ready(); return }
            // An app dropped during the search is already on the bench, and stays. A bench from last time outlives a lost library.
            if !isReady {
                if let last { await put(last, style: .firstDrop); await replaceMissing(from: last.kit) } else { await firstKit() }
            }
            await replaceMissing(from: kit)
            ready()
        }
        library.hearEverythingQuietly()
    }

    /// While the Mac is being searched, each sound that turns up is tried in a well it would suit.
    private func tryOut(_ part: Part) {
        // Many apps share a sound. Nobody has been told about copies yet, so each is shown once.
        guard !isTrying, !Comfort.isCalm, !triedOut.contains(where: { $0.name == part.name || $0.features.isSameSound(as: part.features) }) else { return }
        triedOut.append(part)
        let family = part.features.bestFamily
        let empty = (0..<keyCount).filter { !stage.parts[$0].hasCam }
        let key = empty.filter { family.keyRange.contains($0) }.randomElement() ?? empty.randomElement() ?? family.keyRange.randomElement()!
        isTrying = true
        Task {
            let made = await Task.detached(priority: .userInitiated) { Machinist.machine(part, forKey: key).map { ($0, CamBaker.bake($0.cam)) } }.value
            isTrying = false
            guard let (m, field) = made, library.phase == .looking else { return }
            stage.setCam(m, key: key)
            stage.arrive([key], style: .none, field: field)
        }
    }

    private func noSounds() { say(.problem("Nothing here makes a sound", "Drop an app on the bench to look inside it."), for: nil) }

    private func firstKit() async {
        let kit = await buildKit(scope: nil, seed: .random(in: 0 ... .max), keeping: nil)
        // An app dropped in the meantime was asked for; this was not.
        guard !isReady else { return }
        await put(State(kit: kit, groove: .generate(seed: .random(in: 0 ... .max)), scope: nil), style: .firstDrop)
    }

    /// Builds a kit and throws out any part that turns out to be somebody talking.
    private func buildKit(scope: Source?, seed: UInt64, keeping old: Kit?) async -> Kit {
        var kit = KitBuilder.build(from: library.handy(scope), seed: seed, keeping: old)
        func chosen() -> [Part] { (0..<keyCount).compactMap { kit.kept.contains($0) ? nil : kit.parts[$0] } }
        // Each round finds at least one voice nobody knew, so there is an end to it.
        while await library.mustChooseAgain(chosen(), scope: scope) {
            let pool = library.handy(scope)
            // With few sounds left everything has to be dealt out again. With many, only the voices make way.
            guard pool.count >= keyCount * 2 else { kit = KitBuilder.build(from: pool, seed: seed, keeping: old); continue }
            for k in 0..<keyCount where !kit.kept.contains(k) {
                guard let p = kit.parts[k], library.talks(p) else { continue }
                kit.parts[k] = KitBuilder.nearest(to: p.features, family: .of(key: k), in: pool, avoiding: Set((kit.parts + (old?.parts ?? [])).compactMap { $0?.path }))
            }
        }
        return kit
    }

    /// A bench whose sounds have moved along with their apps.
    private func followed(_ old: State?) async -> State? {
        guard var next = old else { return nil }
        let parts = next.kit.parts.compactMap { $0 }, roots = roots
        let moved = await Task.detached(priority: .userInitiated) { Prospector.moved(parts, roots: roots) }.value
        guard !moved.isEmpty else { return old }
        if let from = parts.first(where: { $0.source == next.scope && moved[$0.path] != nil }) { next.scope = moved[from.path]!.source }
        for (k, p) in next.kit.parts.enumerated() {
            guard let p, let now = moved[p.path] else { continue }
            library.follow(p.source, to: now.source)
            next.kit.follow(now, on: k)
        }
        return next
    }

    /// An app that was updated may have other recordings under the names it had. They are measured again before they are cut.
    private func renewed(_ old: State?) async -> State? {
        guard var next = old else { return nil }
        for (k, p) in next.kit.parts.enumerated() {
            guard let p, let bytes = try? FileManager.default.attributesOfItem(atPath: p.path)[.size] as? Int, bytes != p.bytes,
                  var now = await library.read(URL(fileURLWithPath: p.path)) else { continue }
            now.path = p.path; now.source = p.source
            library.forgetVerdict(p.path)
            // A work order that has it from now on names it by its new size.
            if strays[Self.label(p.fileName, p.bytes)]?.contains(p.path) == true { strays[Self.label(now.fileName, now.bytes), default: []].append(p.path) }
            next.kit.parts[k] = now
        }
        return next
    }

    /// Parts whose app has been deleted make way for their nearest relatives.
    private func replaceMissing(from last: Kit) async {
        while true {
            let gone = (0..<keyCount).filter { k in kit.parts[k] == nil && last.parts[k] != nil }
            let here = scope.map { s in library.shelves.contains { $0.source == s } } ?? true
            guard !gone.isEmpty || !here else { return }
            // While one app is played its stand-ins come from that app, even if that makes a second copy.
            let mine = here && scope != nil ? library.pool(scope) : [], pool = mine.isEmpty ? library.pool(nil) : mine
            let was = state
            var next = state, used = Set(kit.parts.compactMap { $0?.path })
            if !here { next.scope = nil }
            for k in gone {
                next.kit.put(KitBuilder.nearest(to: last.parts[k]!.features, family: .of(key: k), in: pool, avoiding: used), on: k)
                if let p = next.kit.parts[k] { used.insert(p.path) }
            }
            // Something may have been changed by hand while these were listened to.
            guard await !library.mustChooseAgain(gone.compactMap { next.kit.parts[$0] }, scope: mine.isEmpty ? nil : scope), state == was else { continue }
            await put(next, style: .swap)
            return
        }
    }

    // MARK: Playing

    func strike(_ key: Int, velocity: Float = 1, isPlayed: Bool = true) {
        guard kit.parts.indices.contains(key), kit.parts[key] != nil else { return }
        audio.wake()
        audio.mixer.strike(key, velocity: velocity, record: isPlayed && isRecording && isRunning)
        lastHand = AudioEngine.now
        lastByHand[Family.of(key: key).rawValue] = key
        shown = key; isShownByHand = true; pointed = nil
        engrave(landed: sound(key) != nil)
        // A sound that is only being shown may come late, and must not wipe what has been said since.
        if isPlayed, notice?.isProblem == false { say(nil, for: nil) }
        if !hasPlayed { hasPlayed = true }
        practice += 1
        keepTime()
    }

    func toggleRunning() { isRunning ? stop() : start() }

    func start() {
        guard isReady, !isRunning else { return }
        audio.wake()
        guard audio.failure == nil else { return }
        audio.mixer.start()
        isRunning = true; hasRun = true; practice += 6
        keepTime()
    }

    func stop() {
        guard isRunning else { return }
        audio.mixer.stop()
        isRunning = false; isShownByHand = true
        if isRecording { toggleRecording() }
        stage.playhead = -1
        stage.invalidate()
    }

    func hush() {
        stop()
        audio.mixer.hush()
    }

    func toggleRecording() {
        guard isReady else { return }
        isRecording.toggle()
        hasTake = !isRecording && isTakeOpen
        isTakeOpen = false
        if isRecording { start() }
    }

    func show(_ key: Int?) {
        guard let key, kit.parts[key] != nil else { return }
        lastHand = AudioEngine.now
        shown = key; isShownByHand = true
    }

    func audition(_ part: Part) {
        let mixer = audio.mixer, wanted = held
        Task {
            guard let m = await Task.detached(operation: { Machinist.original(part) }).value else {
                say(.problem(part.title, "\(part.fileName) could not be read."), for: 5); return
            }
            guard held == wanted else { return }   // placed or put back before it was read
            audio.wake()
            mixer.load(m.samples, key: Mixer.auditionKey)
            mixer.strike(Mixer.auditionKey)
            lastSound = AudioEngine.now + m.seconds
            keepTime()
        }
    }

    // MARK: Changing the machine

    func newParts() {
        guard isReady else { return }
        pointed = nil   // the last thing done has the word, not a pointer at rest
        partsRequest = settled
        if let r = partsAsked { end(r) }
        partsAsked = begin("New Sounds")
        // Somebody hammering Return gets one more set when this one is in, not a queue of them.
        guard !isBuilding else { wantsMore = true; return }
        isBuilding = true
        #if HARNESS
        let asked = AudioEngine.now
        #endif
        stage.loosen((0..<keyCount).filter { !kit.kept.contains($0) })
        Task {
            repeat {
                wantsMore = false; isDiscarded = false
                let scope = scope
                let current = self.kit
                var kit = await buildKit(scope: scope, seed: .random(in: 0 ... .max), keeping: current)
                // With a handful of sounds the same arrangement can come up twice.
                for _ in 0..<6 where kit.parts == current.parts { kit = await buildKit(scope: scope, seed: .random(in: 0 ... .max), keeping: current) }
                if isDiscarded { continue }   // on to the next one, if there is one
                // An undo, a work order or another app asked for in the meantime wins.
                guard partsRequest == settled else { break }
                // So does whatever was kept.
                guard self.scope == scope, self.kit.keptParts == current.keptParts else { if self.scope == scope { wantsMore = true }; continue }
                guard !kit.isEmpty else {
                    say(.problem("Nothing to choose from", "\(scope?.name ?? "This Mac") has no sounds any more. Drop an app here to look inside it."), for: 6); break
                }
                if kit.parts == current.parts { sayThatIsAll(); break }
                var next = state; next.kit = kit
                let old = commit(next)
                registerUndo(from: old, named: "New Sounds")
                newSetAt = practice
                await fit(next, over: old, style: .swap)
                #if HARNESS
                Harness.log("new sounds after \(Int((AudioEngine.now - asked) * 1000)) ms")
                #endif
            } while wantsMore
            isBuilding = false; isDiscarded = false
            if let r = partsAsked { end(r); partsAsked = nil }
            stage.tighten()
        }
    }

    /// A request that cannot change anything gets an answer, not silence.
    private func sayThatIsAll() {
        if kit.kept.count == keyCount { say(.plain("Every sound is kept", "Release some with Option and their key to make room for new ones."), for: 5); return }
        let n = library.pool(scope).count
        say(.plain("That is all of them", "\(scope.map { "\($0.name) has" } ?? "There is") \(n == 1 ? "only one sound" : "only \(n) sounds"), and \(n == 1 ? "it is" : "they are") on the bench. Drop another app for more."), for: 5)
    }

    func newGroove(style: String? = nil) {
        guard isReady else { return }
        var next = state
        repeat { next.groove = .generate(seed: .random(in: 0 ... .max), style: style) } while style == nil && next.groove.name == groove.name
        next.groove.keepMutes(of: groove)   // whoever muted the ticks is not asking for them back
        change(to: next, named: "New Groove", style: .none)
    }

    func clearGroove() {
        guard !groove.isEmpty else { return }
        var next = state
        next.groove = Groove(name: "Blank", tempo: groove.tempo, swing: groove.swing)
        next.groove.keepMutes(of: groove)
        change(to: next, named: "Clear Groove", style: .none)
    }

    func swap(_ key: Int) {
        guard isReady, !swapping.contains(key) else { return }
        guard let p = another(for: key) else { sayThatIsAll(); return }
        if library.verdicts[p.path] != nil { mount(p, on: key, named: "Swap Sound", keep: false); return }
        // In the first minutes it may be a voice, so it is listened to first. That takes a moment, and the disc rises at once.
        swapping.insert(key)
        let r = begin("Swap Sound")
        stage.loosen([key])
        let was = kit.parts[key], asked = settled, scope = scope
        Task {
            var p: Part? = p
            while let q = p, await library.mustChooseAgain([q], scope: scope) { p = another(for: key) }
            swapping.remove(key); end(r)
            guard let p, kit.parts[key] == was, settled == asked, self.scope == scope else { stage.tighten([key]); return }
            mount(p, on: key, named: "Swap Sound", keep: false)
        }
    }
    private func another(for key: Int) -> Part? { KitBuilder.swap(key, in: kit, pool: library.handy(scope), seed: .random(in: 0 ... .max)) }
    @ObservationIgnored private var swapping: Set<Int> = []
    /// Everything that was asked for and has not come yet.
    @ObservationIgnored private var requests: [Request] = []
    private struct Request { var id: Int, ticket: Int, name: String, at = ContinuousClock.now }
    @ObservationIgnored private var lastRequest = 0
    @ObservationIgnored private var partsAsked: Int?
    private func begin(_ name: String, ticket: Int? = nil) -> Int {
        lastRequest += 1
        requests.append(Request(id: lastRequest, ticket: ticket ?? settled, name: name))
        return lastRequest
    }
    /// It has come, or it never will. Returns false when it was taken back.
    @discardableResult private func end(_ id: Int) -> Bool {
        let was = requests.count
        requests.removeAll { $0.id == id }
        return requests.count < was
    }
    /// The set that is being made was taken back.
    @ObservationIgnored private var isDiscarded = false
    /// What Command-Z would stop from coming.
    var pending: String? { requests.last { $0.at > changedAt }?.name }
    var lastChange: ContinuousClock.Instant { max(changedAt, requests.last?.at ?? changedAt) }
    /// Newcomers that are on the bench already, so that the next ones do not push them off again.
    @ObservationIgnored private var tried: Set<String> = []

    /// What a key does, however it is pressed: it takes the sound that is held, or it plays its own.
    func press(_ key: Int) {
        guard let part = held else { return strike(key) }
        held = nil; mount(part, on: key)
    }

    func mount(_ part: Part, on key: Int, named: String = "Place Sound", keep: Bool = true) {
        var next = state
        // Whoever puts a sound somewhere by hand wants it there.
        if keep { next.kit.kept.insert(key) }
        next.kit.put(part, on: key)
        if notice?.isProblem == false { say(nil, for: nil) }
        change(to: next, named: named, style: .swap) { [weak self] in self?.strike(key, isPlayed: false) }   // to be heard, not recorded
    }

    func toggleKept(_ key: Int) {
        guard kit.parts[key] != nil else { return }
        var next = state
        let keep = !next.kit.kept.contains(key)
        if keep { next.kit.kept.insert(key); next.kit.settle(key) } else { next.kit.kept.remove(key) }
        change(to: next, named: keep ? "Keep Sound" : "Release Sound", style: .none)
        shown = key; isShownByHand = true; pointed = nil; lastHand = AudioEngine.now
    }

    func toggleMute(_ row: Family) {
        guard isReady else { return }
        var next = state
        let on = !groove.isMuted(row)
        next.groove.mute(row, on)
        change(to: next, named: "\(on ? "Mute" : "Unmute") \(row.name)", style: .none)
    }

    func setPeg(_ peg: Peg?, lane: Int, step: Int) {
        guard let family = Family(rawValue: lane) else { return }
        // The same peg typed once more changes nothing, but is heard like any other.
        guard groove[family, step] != peg else { if let peg, !isRunning { strikeQuietly(peg.key) }; return }
        var next = state
        next.groove[family, step] = peg
        change(to: next, named: peg == nil ? "Remove Peg" : "Add Peg", style: .none)
        if let peg, !isRunning { strikeQuietly(peg.key) }
    }

    /// The part a new peg in this lane plays: the last one struck there, or the one the groove already uses.
    func partForLane(_ lane: Int) -> Int {
        let family = Family(rawValue: lane)!
        if let k = lastByHand[lane] { return k }
        // The first of the keys used most. Whoever asks twice has to hear the same.
        var uses = [Int: Int]()
        for s in 0..<Groove.steps { if let k = groove[family, s]?.key { uses[k, default: 0] += 1 } }
        let most = uses.values.max() ?? 0
        return family.keyRange.first { uses[$0] == most } ?? family.keyRange.lowerBound
    }

    /// A key typed into the grid counts as chosen, whether or not it could be heard.
    func choose(_ key: Int) { lastByHand[Family.of(key: key).rawValue] = key }

    private func strikeQuietly(_ key: Int) {
        audio.wake(); audio.mixer.strike(key, velocity: 0.8); shown = key; isShownByHand = true; pointed = nil; lastHand = AudioEngine.now; keepTime()
    }

    func setTempo(_ t: Double) { feel("Change Tempo") { $0.tempo = min(Groove.tempoRange.upperBound, max(Groove.tempoRange.lowerBound, t.rounded())) } }
    func setSwing(_ s: Double) { feel("Change Swing") { $0.swing = min(1, max(0, (s * 100).rounded() / 100)) } }

    /// A drag or a run of key presses is one change, not forty.
    private func feel(_ name: String, _ edit: (inout Groove) -> Void) {
        var next = state; edit(&next.groove)
        guard next != state else { return }
        let now = AudioEngine.now
        if now - tempoBurst < 1, undo.undoActionName == name { apply(next, style: .none) } else { change(to: next, named: name, style: .none) }
        tempoBurst = now
    }

    func use(only source: Source?, ticket given: Int? = nil) {
        if let source, source != scope, library.pool(source).isEmpty {
            say(.plain("Nothing else from \(source.name)", "Drop its app or folder here to play everything in it."), for: 6); return
        }
        let mine = given ?? ticket()
        settled = mine
        guard source != scope else { return }
        held = nil
        let name = source.map { "Use Only \($0.name)" } ?? "Use Everything"
        let r = begin(name)
        stage.loosen((0..<keyCount).filter { !kit.kept.contains($0) })
        Task {
            defer { end(r) }
            var kit: Kit, base: Kit
            repeat {
                base = self.kit
                kit = await buildKit(scope: source, seed: .random(in: 0 ... .max), keeping: base)
                guard mine == settled, !kit.isEmpty else { stage.tighten(); return }
            } while self.kit.keptParts != base.keptParts   // something was kept or released in the meantime
            var next = state; next.kit = kit; next.scope = source
            practice = max(practice, 71)   // no need to be told about dropping apps
            change(to: next, named: name, style: .firstDrop) { self.stage.tighten() }
        }
    }

    /// Sounds from newly installed apps, as soon as it is clear that they are not somebody talking.
    var newcomers: [Part] {
        guard !library.newcomers.isEmpty else { return [] }
        let here = Set(kit.parts.compactMap { $0?.path })   // New Sounds may have brought some already
        return library.newcomers.filter { library.verdicts[$0.path] != nil && !library.talks($0) && !here.contains($0.path) }
    }

    /// As many of them as are tried at a time, and as there is room for.
    var offer: [Part] { Array(newcomers.prefix(min(12, max(1, keyCount - kit.kept.count)))) }

    /// Puts sounds from newly installed apps on the keys they suit best.
    func tryNewcomers() {
        let fresh = offer
        guard !fresh.isEmpty else { return }
        var next = state, free = Set(0..<keyCount).subtracting(kit.kept)
        guard !free.isEmpty else { sayThatIsAll(); return }
        let others = free.filter { k in !tried.contains(kit.parts[k]?.path ?? "") }
        if others.count >= fresh.count { free = others }
        for p in fresh {
            guard let key = free.max(by: { a, b in
                let x = p.features.fitness(for: .of(key: a)), y = p.features.fitness(for: .of(key: b))
                return x != y ? x < y : a > b
            }) else { break }
            next.kit.put(p, on: key); free.remove(key); tried.insert(p.path)
        }
        library.forgetNewcomers(fresh)
        settled = ticket()
        change(to: next, named: "Try New Sounds", style: .firstDrop)
    }

    /// Opens the catalogue with the caret in its search field, also when it is open already.
    func findASound() {
        isCatalogueOpen = true
        searches += 1
    }

    // MARK: Files

    func take(_ urls: [URL], at key: Int?) {
        guard let url = urls.first else { return }
        if url.pathExtension.lowercased() == "workorder" { openWorkOrder(url, alone: urls.count == 1); return }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return }
        if isDir.boolValue {
            strip(url)
            if urls.count > 1 { say(.plain("One at a time", "Only \(url.deletingPathExtension().lastPathComponent) was opened."), for: 6) }
            return
        }
        if isOpening, !isReady { waiting.append { [weak self] in self?.take(urls, at: key) }; return }
        // Dropped sounds only join what is there, so nothing but an undo stops them.
        let r = begin("Place Sound", ticket: .max)
        Task {
            var read: [Part] = []
            var unread = 0
            let room = max(1, keyCount - kit.kept.count + (key.map { kit.kept.contains($0) ? 1 : 0 } ?? 0))
            for u in urls where read.count < room { if let p = await library.read(u) { read.append(p) } else { unread += 1 } }
            guard end(r) else { return }
            guard let first = read.first else {
                say(.problem(url.lastPathComponent, "This is not a sound this Mac can read."), for: 6); return
            }
            var next = state, placed: [Int] = [], free = Set(0..<keyCount).subtracting(kit.kept)
            for p in read {
                let best = free.sorted().max { p.features.fitness(for: .of(key: $0)) < p.features.fitness(for: .of(key: $1)) }
                guard let k = placed.isEmpty ? key ?? best : best else { break }
                next.kit.kept.insert(k); next.kit.put(p, on: k); free.remove(k); placed.append(k)
                if !library.parts.contains(where: { $0.path == p.path }) {
                    let label = Self.label(p.fileName, p.bytes)
                    if strays[label]?.contains(p.path) != true { strays[label, default: []].append(p.path) }
                }
            }
            guard let k = placed.first else {
                say(.plain("Every sound is kept", "Drop \(first.title) on the key it should replace."), for: 6); return
            }
            let missed = urls.count - placed.count
            change(to: next, named: placed.count == 1 ? "Place Sound" : "Place Sounds", style: .swap) { [self] in
                strike(k, isPlayed: false)
                if missed > 0 { say(.plain("\(placed.count) of \(urls.count) placed", unread == missed ? "\(missed == 1 ? "The other is not a sound" : "The rest are not sounds") this Mac can read." : unread > 0 ? "\(unread) could not be read, and there was no free key for the others." : "There was no free key for the rest."), for: 6) }
            }
        }
    }

    func strip(_ url: URL) {
        let name = url.deletingPathExtension().lastPathComponent
        isStripping = name
        let mine = ticket()
        let r = isReady ? begin("Use Only \(name)", ticket: mine) : 0
        Task {
            let shelf = await library.strip(url)
            end(r)
            if isStripping == name { isStripping = nil }
            if shelf != nil, library.phase == .ready { library.hearEverythingQuietly() }
            // Something else was asked for while this was being opened up.
            guard mine > settled else {
                if shelf != nil { say(.plain(name, "Its sounds are in the catalogue."), for: 5) }
                return
            }
            guard let shelf else { say(.plain(name, "Nothing inside makes a sound."), for: 6); return }
            if scope == shelf.source { settled = mine; newParts() } else { use(only: shelf.source, ticket: mine) }
        }
    }

    func openWorkOrder(_ url: URL, alone: Bool = true, ticket given: Int? = nil) {
        let mine = given ?? ticket()
        // Until the search is over there is nothing to rebuild it from.
        if isOpening, !isReady || library.phase != .ready { waiting.append { [weak self] in self?.openWorkOrder(url, alone: alone, ticket: mine) }; return }
        let request = isReady ? begin("Open Work Order", ticket: mine) : 0
        Task {
            defer { end(request) }
            do {
                let data = try await Task.detached { try Data(contentsOf: url) }.value
                let order = try WorkOrder.decode(data)
                // A sound dropped from a folder is in no catalogue, but it may still be where it was.
                let known = Set((library.parts + kit.parts.compactMap { $0 }).map(\.path))
                var found = kit.parts.compactMap { $0 }
                for spec in order.parts.compactMap({ $0 }) where !known.contains(spec.path) {
                    for path in spec.path.hasPrefix("/") ? [spec.path] : strays[Self.label(spec.file, spec.bytes)] ?? [] where !found.contains(where: { $0.path == path }) {
                        if let p = await library.read(URL(fileURLWithPath: path)), p.bytes == spec.bytes { found.append(p) }
                    }
                }
                var r: (kit: Kit, matched: Int, replaced: Int, guessed: [Int])
                repeat {
                    r = try order.rebuild(from: library.pool(nil) + library.parts + found, standIns: library.pool(nil))
                } while await library.mustChooseAgain(r.guessed.compactMap { r.kit.parts[$0] }, scope: nil)
                let source = order.scope.flatMap { name in library.shelves.first { $0.source.name == name }?.source }
                // Only a file that turned out to be good may push anything else aside.
                guard mine > settled else {
                    // It had to wait for the search, so its owner may be wondering.
                    if given != nil { say(.plain(url.deletingPathExtension().lastPathComponent, "Something else was asked for since. Open it again to play it."), for: 6) }
                    return
                }
                settled = mine
                change(to: State(kit: r.kit, groove: order.groove, scope: r.replaced == 0 ? source : nil), named: "Open Work Order", style: .firstDrop)
                NSDocumentController.shared.noteNewRecentDocumentURL(url)
                let name = url.deletingPathExtension().lastPathComponent
                let sounds = r.replaced == 0 ? "All of its sounds were on this Mac."
                    : "\(r.matched) of its sounds were on this Mac. \(r.replaced) were replaced by the nearest thing."
                say(.plain(name, alone ? sounds : "Only this one was opened. " + sounds), for: 8)
            } catch let e as WorkOrder.Failure {
                say(.problem(url.lastPathComponent, [e.errorDescription, e.recoverySuggestion].compactMap { $0 }.joined(separator: " ")), for: 9)
            } catch {
                say(.problem(url.lastPathComponent, "It could not be opened. \(error.localizedDescription)"), for: 9)
            }
        }
    }

    func workOrder() -> WorkOrder { WorkOrder(groove: groove, kit: kit, scope: scope?.name) }

    func save(to url: URL) {
        do {
            try workOrder().encoded().write(to: url, options: .atomic)
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            say(.plain("Saved \(url.deletingPathExtension().lastPathComponent)", "A work order holds no audio, so it can go to anyone."), for: 6)
        } catch { say(.problem("Not saved", error.localizedDescription), for: 9) }
    }

    func export(to url: URL, loops: Int) {
        let groove = groove
        let sounds = Dictionary(uniqueKeysWithValues: (0..<keyCount).compactMap { k in sound(k).map { (k, $0.samples) } })
        say(.plain("Exporting", url.lastPathComponent), for: nil)
        Task {
            do {
                try await Task.detached {
                    let (l, r) = Mixer.export(groove: groove, sounds: sounds, loops: loops)
                    try Exporter.write(left: l, right: r, to: url)
                }.value
                say(.plain("Exported", "\(url.lastPathComponent) is in \(url.deletingLastPathComponent().lastPathComponent)."), for: 6)
            } catch { say(.problem("Not exported", "\(url.lastPathComponent) could not be written to \(url.deletingLastPathComponent().lastPathComponent). Try another folder."), for: 9) }
        }
    }

    func say(_ n: Notice?, for seconds: Double?) {
        noticeTask?.cancel()
        notice = n
        if let n { AccessibilityNotification.Announcement(n.text).post() }
        guard let seconds, n != nil else { return }
        noticeTask = Task { try? await Task.sleep(for: .seconds(seconds)); if !Task.isCancelled { notice = nil } }
    }

    // MARK: State

    private func change(to next: State, named name: String, style: StageState.Arrival, then: (() -> Void)? = nil) {
        registerUndo(from: state, named: name)
        apply(next, style: style, then: then)
    }

    private func registerUndo(from old: State, named name: String) {
        isTakeOpen = false; hasTake = false; newSetAt = nil; changedAt = .now
        // Before the first sound there is nothing to go back to.
        guard !old.kit.isEmpty else { return }
        let isNew = !undo.isUndoing && !undo.isRedoing
        if isNew { undo.beginUndoGrouping() }
        undo.registerUndo(withTarget: self) { b in
            let now = b.state
            b.registerUndo(from: now, named: name)
            b.apply(old, style: old.kit.parts == now.kit.parts ? .none : .swap)
        }
        undo.setActionName(name)
        if isNew { undo.endUndoGrouping() }
        undoVersion += 1
    }
    func performUndo() {
        // What was asked for last may still be on its way. Then that is what is taken back, not the change before it.
        if pending != nil { requests = []; isDiscarded = isBuilding; wantsMore = false; settled = ticket(); return }
        guard undo.canUndo, undo.groupingLevel == 0 else { return }
        settled = ticket(); tempoBurst = 0; undo.undo(); undoVersion += 1
    }
    func performRedo() { guard undo.canRedo, undo.groupingLevel == 0 else { return }; settled = ticket(); tempoBurst = 0; undo.redo(); undoVersion += 1 }

    private func apply(_ next: State, style: StageState.Arrival, then: (() -> Void)? = nil) {
        let old = commit(next)
        Task { await fit(next, over: old, style: style); then?() }
    }

    private func put(_ next: State, style: StageState.Arrival) async {
        let old = commit(next)
        await fit(next, over: old, style: style)
    }

    /// The model and the groove change at once, so quick successive edits build on each other.
    private func commit(_ next: State) -> State {
        let old = state
        state = next
        // Discs that have to be cut first rise at once, so that a slow Mac still answers.
        stage.loosen((0..<keyCount).filter { let tag = Self.tag($0, next.kit); return tag != Self.tag($0, old.kit) && machined[tag] == nil })
        if next.groove != old.groove { sendGroove(next.groove, old: old.groove) }
        stage.sync(next)
        if !audio.isRunning { audio.mixer.pump() }
        rememberSoon()
        return old
    }

    /// Machines the parts that are new, loads them and moves the stage.
    private func fit(_ next: State, over old: State, style: StageState.Arrival) async {
        let changed = (0..<keyCount).filter { Self.tag($0, next.kit) != Self.tag($0, old.kit) }
        if !changed.isEmpty {
            let made = await Self.machine(changed.filter { machined[Self.tag($0, next.kit)] == nil }, of: next.kit)
            for (tag, m) in made { machined[tag] = m }
            var landed: [Int] = [], dead: [Int] = []
            // A later change may have overtaken this one while the parts were being cut.
            for k in changed where Self.tag(k, state.kit) == Self.tag(k, next.kit) {
                let tag = Self.tag(k, next.kit)
                var m = machined[tag]
                if m == nil, next.kit.parts[k] != nil {
                    // The cache was trimmed while this change waited its turn.
                    m = await Self.machine([k], of: next.kit).first?.1
                    guard Self.tag(k, state.kit) == tag else { continue }
                    machined[tag] = m
                }
                audio.mixer.load(m?.samples, key: k)
                if let m { stage.setCam(m, key: k); landed.append(k) } else { stage.clear(key: k); if next.kit.parts[k] != nil { dead.append(k) } }
            }
            stage.arrive(landed, style: style)
            if !dead.isEmpty {
                // Files that have gone leave their keys, which renumbers any copies to their right.
                let lost = dead.filter { state.kit.parts[$0] == next.kit.parts[$0] }, parts = lost.compactMap { state.kit.parts[$0] }
                let wasKept = lost.contains(where: state.kit.kept.contains)
                for k in lost { state.kit.parts[k] = nil; state.kit.kept.remove(k); state.kit.settled?[k] = nil }
                await fit(state, over: next, style: .none)
                library.forgetMissing(like: parts)
                // On opening, only what somebody had chosen to keep is worth a word.
                if !isOpening || wasKept, let one = parts.first {
                    say(.problem(parts.count == 1 ? "\(one.title) has gone" : "\(parts.count) sounds have gone", "The file is not on this Mac any more. The nearest sound took its place."), for: 6)
                }
                await replaceMissing(from: next.kit)
            }
            if style == .firstDrop { ring(landed) }
            if let k = shown, landed.contains(k), stage.landing(k).isFinite, stage.landing(k) > AudioEngine.now {
                Task { if await Self.pause(until: stage.landing(k)) { engrave(landed: true) } }
            }
            trimCache()
        }
        stage.sync(state)
        if !audio.isRunning { audio.mixer.pump() }
        if let s = shown, state.kit.parts[s] == nil { shown = nil } else if changed.isEmpty || shown.map({ stage.landing($0) <= AudioEngine.now }) == true { engrave(landed: true) }
        rememberSoon()
    }

    /// Waits for a moment on the audio clock. A disc that is off its spindle lands at infinity, which nobody can wait for.
    static func pause(until time: Double) async -> Bool {
        guard time.isFinite else { return false }
        let wait = time - AudioEngine.now
        if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
        return true
    }

    /// The tones sound as they land, low to high.
    private func ring(_ keys: [Int]) {
        let tones = keys.filter { Family.of(key: $0) == .tones }
        guard !isRunning, !tones.isEmpty else { return }
        audio.wake(); keepTime()
        Task {
            for k in tones {
                // Somebody may have asked for other sounds since, and this one is off its spindle.
                guard await Self.pause(until: stage.landing(k) - audio.latency) else { continue }
                guard !isRunning else { return }
                audio.mixer.strike(k, velocity: 0.42)
            }
        }
    }

    private func sendGroove(_ g: Groove, old: Groove) {
        for f in Family.allCases { for s in 0..<Groove.steps where g[f, s] != old[f, s] { audio.mixer.set(g[f, s], family: f, step: s) } }
        if g.mutes != old.mutes { audio.mixer.setMutes(g.mutes) }
        if g.tempo != old.tempo { audio.mixer.setTempo(g.tempo) }
        if g.swing != old.swing { audio.mixer.setSwing(g.swing) }
    }

    struct Example { var cam: Cam; var family: Family; var name: String }
    /// The tone most like the sound the text describes: it starts loud and dies away evenly, all the way round.
    var example: Example? {
        // Right after launch nothing may have been cut yet. Help never shows a blank, so one is cut on the spot.
        var cams = Dictionary(uniqueKeysWithValues: Family.tones.keyRange.compactMap { k in sound(k).map { (k, $0.cam) } })
        if cams.isEmpty, let k = Family.tones.keyRange.first(where: { kit.parts[$0] != nil }), let m = Machinist.machine(kit.parts[k]!, forKey: k) { cams[k] = m.cam }
        func likeness(_ k: Int) -> Float {
            let r = cams[k]!.radius, n = Float(max(1, r.count - 1))
            var off: Float = 0
            for (i, x) in r.enumerated() { off += abs(x - (0.95 - 0.8 * Float(i) / n)) }
            return -off / (n + 1) - ((kit.parts[k]?.title.count ?? 0) > 18 ? 1 : 0)
        }
        guard let key = cams.keys.max(by: { (likeness($0), $1) < (likeness($1), $0) }), let p = kit.parts[key] else { return nil }
        var cam = cams[key]!; cam.marks = 0
        return Example(cam: cam, family: .of(key: key), name: p.title)
    }

    func sound(_ key: Int) -> Machined? { machined[Self.tag(key, kit)] }

    private nonisolated static func tag(_ key: Int, _ kit: Kit) -> String { kit.parts[key].map { "\(key)|\(kit.copy(key))|\($0.bytes)|\($0.features.weight)|\($0.features.brightness)|\($0.path)" } ?? "" }
    private nonisolated static func machine(_ keys: [Int], of kit: Kit) async -> [(String, Machined)] {
        await withTaskGroup(of: (String, Machined)?.self) { group in
            for k in keys { guard let p = kit.parts[k] else { continue }; group.addTask { Machinist.machine(p, forKey: k, copy: kit.copy(k)).map { (tag(k, kit), $0) } } }
            return await group.reduce(into: []) { if let r = $1 { $0.append(r) } }
        }
    }
    private func trimCache() {
        guard machined.count > 200 else { return }
        let live = Set((0..<keyCount).map { Self.tag($0, kit) })
        machined = machined.filter { live.contains($0.key) }
    }

    // MARK: Time

    /// Collects what the audio thread reports. Runs only while something may be sounding.
    private func keepTime() {
        lastSound = max(lastSound, AudioEngine.now)
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = 0.004
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let latency = audio.latency
        audio.mixer.drain { e in
            switch e.kind {
            case .stepped: if isRunning { stage.step(e.step, at: e.time + latency) }
            case .stopped: stage.playhead = -1
            case .struck:
                guard e.key < keyCount else { return }
                stage.strike(e.key, velocity: e.velocity, at: e.byHand ? AudioEngine.now : e.time + latency, seconds: sound(e.key)?.seconds ?? 0.3)
                lastSound = max(lastSound, e.time + (sound(e.key)?.seconds ?? 0))
                if e.recorded { recorded(e) }
                // While the machine plays by itself, the nameplate names one part per beat.
                if !e.byHand, e.step % 4 == 0, AudioEngine.now - lastHand > 6, Family.of(key: e.key) != .ticks, Family.of(key: e.key) != .thuds {
                    let key = e.key   // named when it is heard, not when it is scheduled
                    DispatchQueue.main.asyncAfter(deadline: .now() + max(0, e.time + latency - AudioEngine.now)) { [weak self] in
                        guard let self, isRunning, AudioEngine.now - lastHand > 6 else { return }
                        shown = key; isShownByHand = false
                    }
                }
            }
        }
        audio.sleepIfIdle(playing: isRunning || AudioEngine.now < lastSound + 1)
        if !audio.isRunning { audio.mixer.pump(); timer?.invalidate(); timer = nil }
    }

    private func recorded(_ e: Mixer.Event) {
        // One take is one step, unless something else was changed in the middle of it.
        if !isTakeOpen { registerUndo(from: state, named: "Recording"); isTakeOpen = true }
        state.groove[.of(key: e.key), e.step] = Peg(key: e.key, velocity: e.velocity)
        // A row being recorded has to be heard.
        if groove.isMuted(.of(key: e.key)) { state.groove.mute(.of(key: e.key), false); audio.mixer.setMutes(groove.mutes) }
        stage.drive(.of(key: e.key), e.step)
        stage.sync(state)
        rememberSoon()
    }

    // MARK: Memory

    private func rememberSoon() {
        guard let stateStore else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled, let self else { return }
            self.remember(at: stateStore)
        }
    }
    func rememberNow() { if let stateStore, isReady { remember(at: stateStore) } }
    private func remember(at url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(Saved(kit: kit, groove: groove, scope: scope, practice: practice, strays: strays)) { try? d.write(to: url, options: .atomic) }
    }
    private func loadState() -> State? {
        guard let stateStore, let d = try? Data(contentsOf: stateStore), let s = try? JSONDecoder().decode(Saved.self, from: d),
              s.groove.isValid, s.kit.parts.count == keyCount else { return nil }
        practice = max(0, s.practice ?? 0)
        strays = s.strays ?? [:]
        return State(kit: s.kit, groove: s.groove, scope: s.scope)
    }
}
