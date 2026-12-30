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
    @ObservationIgnored private var listening: Task<Void, Never>?
    private let store: URL?

    private struct Snapshot: Codable {
        static let current = 5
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
        var found: [Part] = [], unique = Set<String>(), lastShow = ContinuousClock.now
        for await batch in stream {
            found += batch
            guard first else { continue }
            for p in batch { unique.insert(Self.identity(p)) }
            if ContinuousClock.now - lastShow > .milliseconds(70) {
                lastShow = .now; count = unique.count
                if let p = batch.first(where: { $0.title.count > 3 && $0.title.count < 26 }) { passing = p; onPass?(p) }
            }
        }
        guard !Task.isCancelled else { return }
        if !first {
            let before = Set(parts.map(Self.identity))
            newcomers = Self.unique(found.filter { !before.contains(Self.identity($0)) })
        }
        // Apps that were dropped in from somewhere else are still welcome, as long as they exist.
        let seen = Set(found.map(\.path)), rest = parts.filter { !seen.contains($0.path) }
        found += await Task.detached { rest.filter { FileManager.default.fileExists(atPath: $0.path) } }.value
        if !found.isEmpty || first { adopt(found) }
        passing = nil
        phase = .ready
        save()
    }

    /// Adds the contents of one dropped app or folder. Returns its shelf, or nil if nothing in it makes a sound.
    func strip(_ url: URL) async -> Shelf? {
        let path = url.resolvingSymlinksInPath().path
        if let s = shelves.first(where: { $0.source.path == path }) { return s }
        let source = Source(name: url.deletingPathExtension().lastPathComponent, path: path, isApp: url.pathExtension == "app")
        let found = await Task.detached(priority: .userInitiated) { () -> [Part] in
            let files = Prospector.list(path)
            return await withTaskGroup(of: [Part].self) { group in
                let slice = max(1, files.count / 24 + 1)
                for start in stride(from: 0, to: files.count, by: slice) {
                    group.addTask {
                        files[start..<min(files.count, start + slice)].compactMap { f in
                            Analyzer.analyze(path: f.path).map { let p = Part(path: f.path, bytes: f.bytes, source: source, features: $0); _ = p.title; return p }
                        }
                    }
                }
                return await group.reduce(into: []) { $0 += $1 }
            }
        }.value
        guard !found.isEmpty else { return nil }
        let sorted = found.sorted { $0.path < $1.path }
        adopt(parts.filter { $0.source != source } + sorted)
        save()
        return shelves.first { $0.source == source }
    }

    /// Reads one loose sound file.
    func read(_ url: URL) async -> Part? {
        let path = url.resolvingSymlinksInPath().path
        if let p = parts.first(where: { $0.path == path }) { return p }
        return await Task.detached(priority: .userInitiated) {
            guard Prospector.extensions.contains(url.pathExtension.lowercased()), let a = Analyzer.analyze(path: path) else { return nil }
            let bytes = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
            return Part(path: path, bytes: bytes, source: Prospector.source(of: path), features: a)
        }.value
    }

    /// Sounds a kit may be built from: one app's, or everybody's, without recorded speech.
    func pool(_ scope: Source?) -> [Part] {
        let base = scope.map { s in shelves.first { $0.source == s }?.parts ?? [] } ?? Self.unique(parts)
        let quiet = base.filter { (verdicts[$0.path]?.speech ?? 0) < 0.6 }
        // An app that only talks still deserves to be played.
        return quiet.isEmpty ? base : quiet
    }

    func forgetNewcomers(_ some: [Part]) { let paths = Set(some.map(\.path)); newcomers.removeAll { paths.contains($0.path) } }

    /// Classifies these sounds now, so that no voice ends up on the bench.
    func hear(_ some: [Part]) async {
        let todo = some.filter { verdicts[$0.path] == nil }
        guard !todo.isEmpty else { return }
        for (path, v) in await Self.classify(todo, width: 6, priority: .userInitiated) { verdicts[path] = v }
    }

    /// Classifies the rest without getting in anybody's way.
    func hearEverythingQuietly() {
        listening?.cancel()
        isListening = true
        listening = Task { [weak self] in
            var batches = 0
            while !Task.isCancelled {
                guard let self else { return }
                let todo = Array(Self.unique(self.parts).lazy.filter { self.verdicts[$0.path] == nil }.prefix(48))
                if todo.isEmpty { break }
                let v = await Self.classify(todo, width: 1, priority: .background)   // efficiency cores only: nobody is waiting for this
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
                for lane in 0..<width {
                    group.addTask {
                        stride(from: lane, to: parts.count, by: width).map {
                            (parts[$0].path, Hearing.listen(to: parts[$0]) ?? .init(resembles: [], speech: 0))
                        }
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
        count = Set(parts.map(Self.identity)).count
        shelves = Dictionary(grouping: parts, by: \.source)
            .map { Shelf(source: $0.key, parts: Self.unique($0.value).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) }
            .sorted { $0.parts.count != $1.parts.count ? $0.parts.count > $1.parts.count : $0.source.name < $1.source.name }
    }

    /// Apps ship the same recording in several formats, and share theirs with each other. One name and one length is one sound.
    private nonisolated static func identity(_ p: Part) -> String { "\(p.name)|\(Int((p.seconds * 20).rounded()))" }
    private nonisolated static func unique(_ parts: [Part]) -> [Part] {
        var seen = Set<String>()
        return parts.filter { seen.insert(identity($0)).inserted }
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
