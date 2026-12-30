import Foundation
import Observation
import Workshop

/// Everything found on this Mac, remembered between launches.
@MainActor @Observable final class Library {
    enum Phase: Equatable { case empty, looking, ready }

    struct Shelf: Identifiable, Equatable {
        var source: Source
        var parts: [Part]
        var id: String { source.id }
    }

    private(set) var phase = Phase.empty
    /// The last name to go by while looking.
    private(set) var passing: Part?
    /// Told about each sound shown in passing.
    @ObservationIgnored var onPass: ((Part) -> Void)?
    private(set) var parts: [Part] = []
    /// Grows with every change to the shelves, so that a search knows when to start over.
    @ObservationIgnored private(set) var edition = 0
    private(set) var shelves: [Shelf] = []
    private(set) var newcomers: [Part] = []
    /// Unique sounds.
    private(set) var count = 0
    private(set) var verdicts: [String: Hearing.Verdict] = [:]
    /// Whether some sounds have not been listened to yet, so a search by likeness may still grow.
    private(set) var isListening = false
    private(set) var unheard = 0
    @ObservationIgnored private var listening: Task<Void, Never>?
    private let store: URL?

    private struct Snapshot: Codable {
        static let current = 6
        var version = current
        var parts: [Part]
        var verdicts: [String: Hearing.Verdict]
        /// Working out two thousand titles takes a second, so it is done once.
        var titles: [String: String]
        var rules: Int? = Title.rules
    }

    init(store: URL?) { self.store = store }

    /// Reads the previous search. Returns false when there is none worth using.
    func restore() async -> Bool {
        guard let store else { return false }
        let s = await Task.detached { () -> Snapshot? in
            guard let d = try? Data(contentsOf: store), let s = try? JSONDecoder().decode(Snapshot.self, from: d),
                  s.version == Snapshot.current, !s.parts.isEmpty else { return nil }
            if s.rules == Title.rules { Title.learn(s.titles) } else { for p in s.parts { _ = p.title } }
            return s
        }.value
        guard let s else { return false }
        verdicts = s.verdicts
        adopt(s.parts)
        phase = .ready
        return true
    }

    /// Looks through the whole Mac. Sounds already known are not analysed again.
    func look(roots: [String]) async {
        let first = parts.isEmpty
        let known = Dictionary(parts.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        if first { phase = .looking }
        let awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Looking for the sounds on this Mac")
        defer { ProcessInfo.processInfo.endActivity(awake) }
        let stream = AsyncStream<[Part]> { out in
            let work = Task.detached(priority: first ? .userInitiated : .utility) {
                await withTaskGroup(of: Void.self) { group in
                    var queue = roots.makeIterator()
                    func next() {
                        guard let root = queue.next() else { return }
                        group.addTask {
                            var batch: [Part] = []
                            for f in Prospector.list(root) {
                                if Task.isCancelled { return }
                                if let p = known[f.path], p.bytes == f.bytes { batch.append(p); continue }
                                guard let a = Analyzer.analyze(path: f.path) else { continue }
                                batch.append(Part(path: f.path, bytes: f.bytes, source: Prospector.source(of: f.path), features: a))
                                _ = batch.last?.title
                                if batch.count >= 24 { out.yield(batch); batch = [] }
                            }
                            if !batch.isEmpty { out.yield(batch) }
                        }
                    }
                    // The first time somebody is waiting. After that the bench is already playing, and this only looks for new apps.
                    for _ in 0..<(first ? max(4, ProcessInfo.processInfo.activeProcessorCount - 2) : 4) { next() }
                    while await group.next() != nil { next() }
                }
                out.finish()
            }
            out.onTermination = { _ in work.cancel() }
        }
        var found: [Part] = [], unique = Distinct(), lastShow = ContinuousClock.now
        for await batch in stream {
            found += batch
            guard first else { continue }
            for p in batch { _ = unique.insert(p) }
            if ContinuousClock.now - lastShow > .milliseconds(70) {
                lastShow = .now; count = unique.count
                if let p = batch.first(where: { $0.title.count > 3 && $0.title.count < 26 }) { passing = p; onPass?(p) }
            }
        }
        guard !Task.isCancelled else { return }
        if !first {
            var before = Distinct()
            for p in parts { _ = before.insert(p) }
            // In the order of the shelves, so that of several copies the same one is offered as is listened to.
            newcomers = Self.unique(found.filter { !before.has($0) }.sorted { $0.path < $1.path })
        }
        // Apps that were dropped in from somewhere else are still welcome, as long as they exist.
        let seen = Set(found.map(\.path)), rest = parts.filter { !seen.contains($0.path) }
        found += await Task.detached {
            rest.compactMap { p -> Part? in
                guard let size = try? FileManager.default.attributesOfItem(atPath: p.path)[.size] as? Int else { return nil }
                return size == p.bytes ? p : Analyzer.analyze(path: p.path).map { Part(path: p.path, bytes: size, source: p.source, features: $0) }
            }
        }.value
        // An update may put another recording under the same name. What was heard before says nothing about it.
        for p in found { if let old = known[p.path], old.bytes != p.bytes { verdicts[p.path] = nil } }
        if !found.isEmpty || first { adopt(found) }
        passing = nil
        phase = .ready
        save()
    }

    /// Adds the contents of one dropped app or folder. Returns its shelf, or nil if nothing in it makes a sound.
    func strip(_ url: URL) async -> Shelf? {
        let path = url.resolvingSymlinksInPath().path
        // Whoever drops something again may have put more into it. A shelf can hold sounds from other places too, and those stay.
        let inside = parts.filter { $0.path.hasPrefix(path + "/") }
        let shelf = shelves.first { $0.source.path == path } ?? inside.first { $0.source.path == path }.flatMap { p in shelves.first { $0.source == p.source } }
        let before = inside.filter { $0.source == shelf?.source }
        let known = Dictionary(inside.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        let source = shelf?.source ?? Source(name: url.deletingPathExtension().lastPathComponent, path: path, isApp: url.pathExtension == "app")
        let found = await Task.detached(priority: .userInitiated) { () -> [Part] in
            let files = Prospector.list(path)
            return await withTaskGroup(of: [Part].self) { group in
                let slice = max(1, files.count / 24 + 1)
                for start in stride(from: 0, to: files.count, by: slice) {
                    group.addTask {
                        files[start..<min(files.count, start + slice)].compactMap { f in
                            if var p = known[f.path], p.bytes == f.bytes { p.source = source; return p }
                            return Analyzer.analyze(path: f.path).map { let p = Part(path: f.path, bytes: f.bytes, source: source, features: $0); _ = p.title; return p }
                        }
                    }
                }
                return await group.reduce(into: []) { $0 += $1 }
            }
        }.value
        guard !found.isEmpty else { return nil }
        let sorted = found.sorted { $0.path < $1.path }
        if sorted == before.sorted(by: { $0.path < $1.path }), sorted.allSatisfy({ known[$0.path]?.bytes == $0.bytes }) { return shelf }
        for p in sorted where known[p.path].map({ $0.bytes != p.bytes }) == true { verdicts[p.path] = nil }
        adopt(parts.filter { $0.source != source || !$0.path.hasPrefix(path + "/") } + sorted)
        save()
        return shelves.first { $0.source == source }
    }

    /// Reads one loose sound file.
    func read(_ url: URL) async -> Part? {
        let path = url.resolvingSymlinksInPath().path
        let bytes = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
        // It may have been edited since the search.
        if let p = parts.first(where: { $0.path == path }), p.bytes == bytes { return p }
        return await Task.detached(priority: .userInitiated) {
            guard Prospector.extensions.contains(url.pathExtension.lowercased()), let a = Analyzer.analyze(path: path) else { return nil }
            return Part(path: path, bytes: bytes, source: Prospector.source(of: path), features: a)
        }.value
    }

    /// Sounds a kit may be built from: one app's, or everybody's, without recorded speech.
    func pool(_ scope: Source?) -> [Part] {
        let base = scope.map { s in shelves.first { $0.source == s }?.parts ?? [] } ?? Self.unique(parts)
        let quiet = base.filter { !talks($0) }
        // An app that only talks still deserves to be played.
        return quiet.isEmpty ? base : quiet
    }

    /// The same, but only those that have been listened to, so that nobody has to wait for it. There must be enough of them
    /// to give every row other sounds than it has.
    func handy(_ scope: Source?) -> [Part] {
        let all = pool(scope), heard = all.filter { verdicts[$0.path] != nil }
        guard heard.count >= keyCount * 2, heard.count < all.count else { return all }
        return Family.allCases.allSatisfy { f in
            func suited(_ some: [Part]) -> Int { some.count { KitBuilder.suits($0, f) } }
            let n = suited(heard), plenty = f.keyRange.count * 4
            return n >= plenty || n == suited(all)
        } ? heard : all
    }

    /// Whether this is known to be somebody talking.
    func talks(_ p: Part) -> Bool { (verdicts[p.path]?.speech ?? 0) >= 0.6 }

    /// Listens to sounds that were chosen from a pool, and says whether to choose again because one of them talks.
    func mustChooseAgain(_ chosen: [Part], scope: Source?) async -> Bool {
        await hear(chosen)
        // Where everybody talks there is nothing else to choose.
        return chosen.contains(where: talks) && pool(scope).first.map(talks) == false
    }

    /// There is another recording at this path now.
    func forgetVerdict(_ path: String) { verdicts[path] = nil }

    /// An app was renamed or moved since the last search, and took all its sounds along.
    func follow(_ old: Source, to new: Source) {
        guard old != new, parts.contains(where: { $0.source == old }) else { return }
        var by = Dictionary(parts.filter { $0.source != old }.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        for var p in parts where p.source == old && p.path.hasPrefix(old.path) {
            let was = p.path
            p.path = new.path + was.dropFirst(old.path.count); p.source = new
            guard by[p.path] == nil else { continue }
            by[p.path] = p; verdicts[p.path] = verdicts[was]
        }
        adopt(Array(by.values))
    }

    func forgetNewcomers(_ some: [Part]) { let paths = Set(some.map(\.path)); newcomers.removeAll { paths.contains($0.path) } }

    /// Classifies these sounds now, so that no voice ends up on the bench.
    func hear(_ some: [Part]) async {
        let todo = some.filter { verdicts[$0.path] == nil }
        guard !todo.isEmpty else { return }
        for (path, v) in await Self.classify(todo, width: 3, priority: .userInitiated) { verdicts[path] = v }
    }

    /// What to listen to first: something for every row, because few sounds suit some of them, and a bit of every app.
    private static func next(_ n: Int, of left: [Part]) -> [Part] {
        let left = left.shuffled()
        guard left.count > n else { return left }
        var out: [Part] = [], seen = Set<String>()
        for f in Family.allCases {
            out += left.lazy.filter { KitBuilder.suits($0, f) && !seen.contains($0.path) }.prefix(n * f.keyRange.count / keyCount)
            seen = Set(out.map(\.path))
        }
        return out + left.lazy.filter { !seen.contains($0.path) }.prefix(n - out.count)
    }

    /// Classifies the rest without getting in anybody's way.
    func hearEverythingQuietly() {
        listening?.cancel()
        isListening = true
        listening = Task { [weak self] in
            // Without this macOS all but stops it as soon as another app is in front.
            let awake = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Listening to the sounds on this Mac")
            defer { ProcessInfo.processInfo.endActivity(awake) }
            var batches = 0
            while !Task.isCancelled {
                guard let self else { return }
                // Everything the catalogue shows. Two apps can share a sound, and it is looked for in both.
                let left = self.shelves.flatMap(\.parts).filter { self.verdicts[$0.path] == nil }, todo = Self.next(48, of: left)
                self.unheard = left.count
                if todo.isEmpty { break }
                let v = await Self.classify(todo, width: 1, priority: .utility)   // one at a time and behind everything else, but not at the lowest priority: a busy Mac never gets round to that
                if Task.isCancelled { return }
                self.verdicts.merge(v) { $1 }
                batches += 1
                if batches % 8 == 0 { self.save() }   // so that quitting early does not start it over
            }
            self?.isListening = false
            self?.save()
        }
    }

    private nonisolated static func classify(_ parts: [Part], width: Int, priority: TaskPriority) async -> [String: Hearing.Verdict] {
        await Task.detached(priority: priority) {
            await withTaskGroup(of: [(String, Hearing.Verdict)].self) { group in
                for lane in 0..<min(width, parts.count) {
                    group.addTask {
                        let mine = stride(from: lane, to: parts.count, by: width).map { parts[$0] }
                        return zip(mine, Hearing.listen(to: mine)).map { ($0.path, $1 ?? .init(resembles: [], speech: 0)) }
                    }
                }
                return await group.reduce(into: [:]) { all, some in for (k, v) in some { all[k] = v } }
            }
        }.value
    }

    /// Forgets sounds whose files have gone, with everything else that went with them.
    func forgetMissing(like gone: [Part]) {
        let sources = Set(gone.map(\.source)), paths = Set(gone.map(\.path))
        let left = parts.filter { !paths.contains($0.path) && (!sources.contains($0.source) || FileManager.default.fileExists(atPath: $0.path)) }
        newcomers.removeAll { p in !left.contains { $0.path == p.path } }
        adopt(left)
        save()
    }

    private func adopt(_ found: [Part]) {
        parts = found.sorted { $0.path < $1.path }
        edition += 1
        count = Self.unique(parts).count
        shelves = Dictionary(grouping: parts, by: \.source)
            .map { Shelf(source: $0.key, parts: Self.unique($0.value).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) }
            .sorted { $0.parts.count != $1.parts.count ? $0.parts.count > $1.parts.count : $0.source.name < $1.source.name }
    }

    /// Apps ship the same recording in several formats, and share theirs with each other. One name and one length is one sound.
    /// Formats differ by a few hundredths of a second in how they end.
    private struct Distinct {
        private var lengths: [String: [Double]] = [:]
        private(set) var count = 0
        func has(_ p: Part) -> Bool { lengths[p.name]?.contains { abs($0 - p.seconds) < 0.05 } == true }
        mutating func insert(_ p: Part) -> Bool {
            guard !has(p) else { return false }
            lengths[p.name, default: []].append(p.seconds); count += 1
            return true
        }
    }
    private nonisolated static func unique(_ parts: [Part]) -> [Part] {
        var seen = Distinct()
        return parts.filter { seen.insert($0) }
    }

    private func save() {
        guard let store else { return }
        let parts = parts, verdicts = verdicts
        Task.detached(priority: .utility) {
            let s = Snapshot(parts: parts, verdicts: verdicts, titles: Dictionary(parts.map { ($0.name, $0.title) }, uniquingKeysWith: { a, _ in a }))
            try? FileManager.default.createDirectory(at: store.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let d = try? JSONEncoder().encode(s) { try? d.write(to: store, options: .atomic) }
        }
    }
}
